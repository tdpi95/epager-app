// One protocol session on a BoardLink: Capabilities first, compatibility gate, request/response
// matching by (characteristic, req_id), events, reassembly per characteristic (protocol.md §2-4).
import 'dart:async';
import 'dart:typed_data';

import '../ble/board_link.dart';
import '../protocol/protocol.dart';

/// The board answered with a status other than OK (or an ERROR message).
class BoardStatusException implements Exception {
  const BoardStatusException(this.status, this.messageName);

  final int status;
  final String messageName;

  /// Registry name; unknown codes are a generic failure (protocol.md §9).
  String get statusName => statusNames[status] ?? 'UNKNOWN_STATUS($status)';

  @override
  String toString() => 'BoardStatusException($messageName: $statusName)';
}

/// The session refuses writes because the board's contract major differs (protocol.md §4).
class ReadOnlySessionException implements Exception {
  const ReadOnlySessionException(this.messageName);

  final String messageName;

  @override
  String toString() => 'ReadOnlySessionException: $messageName not allowed on this board';
}

/// Something the board sent that is not an answer to a pending request: an ERROR with req_id 0,
/// a message that failed to decode, or a reassembly error. Shown in debug output only.
class SessionProblem {
  const SessionProblem(this.char, this.status, [this.detail]);

  final BoardChar char;
  final int status;
  final String? detail;

  @override
  String toString() => 'SessionProblem(${char.name}: ${statusNames[status] ?? status} $detail)';
}

/// What the app knows about the board from its Capabilities read value.
class BoardIdentity {
  const BoardIdentity({required this.compatibility, this.capabilities});

  /// Reads the Capabilities value. The header's `ver` is the board's contract major (§2.2). A board
  /// with another major is decoded best-effort with this app's tables (for its name and version only).
  factory BoardIdentity.parse(List<int> value, {String appContractVersion = contractVersion}) {
    if (value.length < headerLength) {
      return const BoardIdentity(
        compatibility: Compatibility(CompatibilityStatus.unknown, boardVersion: '?'),
      );
    }
    final boardMajor = value[0];
    if (boardMajor == protoMajor) {
      final caps = _tryParse(value);
      if (caps == null) {
        return BoardIdentity(
          compatibility: Compatibility(CompatibilityStatus.unknown, boardVersion: '$boardMajor.?'),
        );
      }
      return BoardIdentity(
        compatibility: checkCompatibility(caps.contractVersion, appVersion: appContractVersion),
        capabilities: caps,
      );
    }
    final caps = _tryParse([protoMajor, ...value.skip(1)]);
    return BoardIdentity(
      compatibility: Compatibility(
        boardMajor < protoMajor
            ? CompatibilityStatus.updateFirmware
            : CompatibilityStatus.updateApp,
        boardVersion: caps?.contractVersion ?? '$boardMajor.?',
      ),
      capabilities: caps,
    );
  }

  static Capabilities? _tryParse(List<int> value) {
    try {
      return Capabilities.parse(value);
    } on FormatException {
      return null;
    }
  }

  final Compatibility compatibility;

  /// Null when the value could not be decoded at all.
  final Capabilities? capabilities;
}

typedef _PendingKey = (BoardChar, int);

class BoardSession {
  BoardSession._(this.link, this.identity, this.requestTimeout) {
    for (final char in BoardChar.values) {
      if (char != BoardChar.capabilities && char != BoardChar.batteryLevel) {
        _reassemblers[char] = Reassembler(char.maxMessage);
      }
    }
    _sub = link.notifications.listen(_onNotification);
    link.closed.then((_) => _onClosed());
  }

  /// Reads Capabilities (always first, protocol.md §4) and starts listening.
  static Future<BoardSession> open(
    BoardLink link, {
    Duration requestTimeout = const Duration(seconds: 5),
    String appContractVersion = contractVersion,
  }) async {
    final value = await link.read(BoardChar.capabilities).timeout(requestTimeout);
    final identity = BoardIdentity.parse(value, appContractVersion: appContractVersion);
    return BoardSession._(link, identity, requestTimeout);
  }

  final BoardLink link;
  final BoardIdentity identity;
  final Duration requestTimeout;

  final Map<BoardChar, Reassembler> _reassemblers = {};
  final Map<_PendingKey, Completer<Message>> _pending = {};
  final Map<BoardChar, Future<void>> _writeChains = {};
  final _events = StreamController<Message>.broadcast();
  final _battery = StreamController<int>.broadcast();
  final _problems = StreamController<SessionProblem>.broadcast();
  late final StreamSubscription<LinkNotification> _sub;
  int _nextReqId = 1;

  Compatibility get compatibility => identity.compatibility;
  Capabilities? get capabilities => identity.capabilities;

  /// False when the board's contract major differs: only `XFER_*` firmware updates may be written.
  bool get canConfigure => compatibility.canConfigure;

  /// Events (`CONFIG_CHANGED`, `APP_SEEN`, `XFER_ACK`, `DEVICE_STATUS`, and any event type added
  /// later), in arrival order.
  Stream<Message> get events => _events.stream;

  /// Battery Level notifications (0-100).
  Stream<int> get batteryLevel => _battery.stream;

  Stream<SessionProblem> get problems => _problems.stream;

  Future<void> get closed => link.closed;
  bool get isClosed => link.isClosed;

  Future<void> close() => link.close();

  /// Sends a request and waits for its response (type | 0x80, same req_id, same characteristic).
  /// Returns the response even when its status is not OK; an ERROR answer throws
  /// [BoardStatusException]. [char] defaults to the request's registry channel (`any` → Config).
  Future<Message> request(int type, [Map<String, Object>? fields, BoardChar? char]) async {
    final spec = messageSpecs[type];
    if (spec == null || spec.kind != MessageKind.request) {
      throw ArgumentError.value(type, 'type', 'not a request');
    }
    if (!canConfigure && !_isFirmwareTransfer(spec, fields)) {
      throw ReadOnlySessionException(spec.name);
    }
    final target = char ?? _charFor(spec.channel);
    final reqId = _takeReqId(target);
    final bytes = encodeMessage(Message(type, reqId: reqId, fields: fields));
    final key = (target, reqId);
    final completer = Completer<Message>();
    // The link can close while the write is still in flight, before anything awaits the answer;
    // the write's own error is the one the caller gets.
    completer.future.ignore();
    _pending[key] = completer;
    try {
      await _writeSegments(target, bytes);
      return await completer.future.timeout(requestTimeout);
    } finally {
      _pending.remove(key);
    }
  }

  /// Like [request], but a status other than OK throws [BoardStatusException].
  Future<Message> requestOk(int type, [Map<String, Object>? fields, BoardChar? char]) async {
    final rsp = await request(type, fields, char);
    final status = rsp.status ?? StatusCode.ok;
    if (status != StatusCode.ok) throw BoardStatusException(status, rsp.name);
    return rsp;
  }

  /// Writes one message without waiting for an answer (`XFER_CHUNK`, answered by `XFER_ACK`).
  Future<void> send(int type, Map<String, Object> fields, {bool withoutResponse = true}) async {
    final spec = messageSpecs[type]!;
    if (!canConfigure && !_isFirmwareTransfer(spec, fields)) {
      throw ReadOnlySessionException(spec.name);
    }
    final target = _charFor(spec.channel);
    final bytes = encodeMessage(Message(type, reqId: _takeReqId(target), fields: fields));
    await _writeSegments(target, bytes, withoutResponse: withoutResponse);
  }

  /// Reads DEVICE_STATUS (Status read value: a plain message, no segment header).
  Future<DeviceStatus> readStatus() async {
    final value = await link.read(BoardChar.status).timeout(requestTimeout);
    final result = decodeMessage(value);
    if (result is Decoded && result.message.type == MsgType.deviceStatus) {
      return DeviceStatus.fromMessage(result.message);
    }
    throw FormatException('invalid Status value: $result');
  }

  /// Battery Level read (1 byte, 0-100), null when empty or out of range.
  Future<int?> readBattery() async {
    final value = await link.read(BoardChar.batteryLevel).timeout(requestTimeout);
    return value.length == 1 && value[0] <= 100 ? value[0] : null;
  }

  // protocol.md §4: an incompatible board still takes XFER_* firmware updates. Only XFER_BEGIN
  // names the kind; the other XFER_* messages act on the session it started.
  static bool _isFirmwareTransfer(MessageSpec spec, Map<String, Object>? fields) =>
      spec.name.startsWith('XFER_') &&
      (spec.id != MsgType.xferBegin || fields?['kind'] == TransferKind.firmware);

  static BoardChar _charFor(Channel channel) => switch (channel) {
    Channel.any || Channel.config => BoardChar.config,
    Channel.notification => BoardChar.notification,
    Channel.transfer => BoardChar.transfer,
    Channel.status => BoardChar.status,
    Channel.capabilities => BoardChar.capabilities,
  };

  int _takeReqId(BoardChar char) {
    // u16, never 0 (0 is for events), not in use on this characteristic.
    for (var i = 0; i < 0xFFFF; i++) {
      final id = _nextReqId;
      _nextReqId = _nextReqId == 0xFFFF ? 1 : _nextReqId + 1;
      if (!_pending.containsKey((char, id))) return id;
    }
    throw StateError('no free req_id');
  }

  /// Segments of one message are written back to back; messages on a characteristic never interleave.
  Future<void> _writeSegments(BoardChar char, Uint8List bytes, {bool withoutResponse = false}) {
    final previous = _writeChains[char] ?? Future.value();
    final next = previous.catchError((Object _) {}).then((_) async {
      for (final segment in splitMessage(bytes, maxSegmentForMtu(link.mtu))) {
        await link.write(char, segment, withoutResponse: withoutResponse);
      }
    });
    _writeChains[char] = next;
    return next;
  }

  void _onNotification(LinkNotification n) {
    if (n.char == BoardChar.batteryLevel) {
      if (n.value.length == 1 && n.value[0] <= 100) _battery.add(n.value[0]);
      return;
    }
    final reassembler = _reassemblers[n.char];
    if (reassembler == null) return;
    for (final event in reassembler.add(n.value)) {
      switch (event) {
        case ReassembledMessage(:final bytes):
          _onMessage(n.char, bytes);
        case ReassemblyError(:final status):
          _problems.add(SessionProblem(n.char, status, 'reassembly'));
      }
    }
  }

  void _onMessage(BoardChar char, Uint8List bytes) {
    final result = decodeMessage(bytes);
    switch (result) {
      case Decoded(:final message):
        final kind = message.spec!.kind;
        if (kind == MessageKind.event) {
          _events.add(message);
          return;
        }
        final pending = message.reqId == 0 ? null : _pending[(char, message.reqId)];
        if (kind == MessageKind.error) {
          if (pending != null && !pending.isCompleted) {
            final type = message.fields['msg_type'] as int?;
            pending.completeError(
              BoardStatusException(message.status!, messageSpecs[type]?.name ?? 'ERROR'),
            );
          } else {
            _problems.add(SessionProblem(char, message.status!, 'ERROR'));
          }
          return;
        }
        if (kind == MessageKind.response && pending != null && !pending.isCompleted) {
          pending.complete(message);
        }
      case DecodeFailure(:final status, :final reqId):
        final pending = reqId == null || reqId == 0 ? null : _pending[(char, reqId)];
        if (pending != null && !pending.isCompleted) {
          pending.completeError(FormatException('undecodable response: ${statusNames[status]}'));
        } else {
          _problems.add(SessionProblem(char, status, 'decode'));
        }
    }
  }

  void _onClosed() {
    _sub.cancel();
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(const LinkClosedException());
    }
    _events.close();
    _battery.close();
    _problems.close();
  }
}
