// A small in-memory board for widget and controller tests: answers config, time and apps requests
// with this app's codec. Not a reference implementation; the integration tests run against the real
// fake board (test/support/fake_board.dart).
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/demo/demo_connectivity.dart';
import 'package:epager_app/protocol/protocol.dart';

/// Capabilities read value. [ver] other than [protoMajor] patches the header after encoding.
Uint8List capabilitiesValue({
  int variant = Variant.paper,
  String contract = contractVersion,
  int? ver,
  int features =
      Features.ancs |
      Features.androidNotifications |
      Features.assets |
      Features.ota |
      Features.battery |
      Features.rtc |
      Features.buttons |
      Features.climate,
  int displayType = DisplayType.epaperBw,
  int width = 200,
  int height = 200,
  String name = 'ePager-TEST',
  String firmwareVersion = '0.1.0',

  /// Non-null: the board shows clock faces (a `clock_face` asset_support entry) and lists these
  /// built-in faces (`builtin_face`, omitted when empty).
  List<String>? builtinFaces,
}) {
  final bytes = encodeMessage(
    Message(
      MsgType.capabilities,
      fields: {
        'contract_version': contract,
        'device_name': name,
        'board_id': 'test_board',
        'variant': variant,
        'firmware_version': firmwareVersion,
        'display': {
          'type': displayType,
          'width': width,
          'height': height,
          'color_depth': displayType == DisplayType.epaperBw ? 1 : 16,
          'refresh_class': displayType == DisplayType.epaperBw
              ? RefreshClass.epaper
              : RefreshClass.lcd,
        },
        'features': features,
        'transports': Transports.ble,
        'asset_support': [
          {
            'asset_type': AssetType.appIcon,
            'format': AssetFormat.mono1,
            'max_size': 88,
            'width': 24,
            'height': 24,
          },
          if (builtinFaces != null)
            {
              'asset_type': AssetType.clockFace,
              'format': AssetFormat.clockFaceV1,
              'max_size': 65536,
            },
        ],
        'max_mtu': 517,
        'config_revision': 1,
        if (builtinFaces != null && builtinFaces.isNotEmpty) 'builtin_face': builtinFaces,
      },
    ),
  );
  if (ver != null) bytes[0] = ver;
  return bytes;
}

/// Default values of the keys a board of [variantName] at contract [contract] has.
Map<int, Object> defaultConfig(String variantName, {String contract = contractVersion}) {
  int v(String s) {
    final p = s.split('.').map(int.parse).toList();
    return p[0] * 1000000 + p[1] * 1000 + p[2];
  }

  return {
    for (final spec in configKeySpecs.values)
      if (spec.appliesTo(variantName) && v(spec.since) <= v(contract)) spec.id: spec.defaultValue,
  };
}

/// A contract version one minor above the pinned one: a board newer than this app.
String nextMinor() {
  final v = contractVersion.split('.');
  return '${v[0]}.${int.parse(v[1]) + 1}.0';
}

class MemoryBoard implements BoardLink {
  MemoryBoard({
    required this.capabilities,
    required Map<int, Object> config,
    List<Map<String, Object>>? apps,
    this.revision = 1,
    this.batteryPct = 80,
    Map<int, String?> otherPhones = const {},
  }) : config = {...config},
       apps = [...?apps],
       _connectivity = DemoConnectivity(otherPhones: otherPhones);

  final Uint8List capabilities;

  /// Null: no battery reader (empty Battery Level, no `battery_pct`).
  final int? batteryPct;
  final Map<int, Object> config;
  final List<Map<String, Object>> apps;
  int revision;

  /// The next CONFIG_SET is answered with REVISION_CONFLICT after bumping the revision, as if
  /// another phone had changed a setting.
  bool conflictNext = false;

  /// Every request type received, in order.
  final List<int> received = [];
  final List<Map<String, Object>> notificationPosts = [];
  final List<String> notificationRemovals = [];
  int notificationClears = 0;
  final List<Map<String, Object>> wifiRequests = [];
  final DemoConnectivity _connectivity;
  late final Capabilities _caps = Capabilities.parse(capabilities);
  int? nextBondStatus;

  /// Transfer: installed assets by "type/id" (file bytes), and the open session.
  final Map<String, Uint8List> assets = {};
  int ackWindow = 64;
  int maxChunk = 20;

  /// The bytes of a journaled incomplete transfer: the next XFER_BEGIN resumes after them, reporting
  /// their CRC-32 (or [journalPrefixCrc], to simulate a journal that is not this file's prefix).
  Uint8List? journal;
  int? journalPrefixCrc;

  /// Drops the chunk at this offset once (answered BAD_OFFSET), as a lost write would.
  int? dropChunkAt;

  /// Status of the next XFER_ACK / XFER_FINISH, instead of OK.
  int? failAckWith;
  int? failFinishWith;
  int? failBeginWith;
  int aborts = 0;

  /// `DEVICE_STATUS.ota_state`; absent when null.
  int? otaState;

  /// The firmware image of the last XFER_FINISH that succeeded, and its `version`.
  Uint8List? firmware;
  String? firmwareVersion;

  /// After a firmware XFER_FINISH answered OK the board "restarts": the link closes shortly after.
  bool restartAfterFirmware = false;

  /// The link closes as the next XFER_FINISH arrives: with [finishLost] it is never processed (the
  /// received bytes go to [journalAtClose]), otherwise it is processed but the answer is lost.
  bool closeOnFinish = false;
  bool finishLost = false;
  Uint8List? journalAtClose;

  /// Most bytes received since the last ack, over all transfers.
  int maxUnacked = 0;
  int begins = 0;
  final List<bool> beginRestarts = [];
  final List<int> chunkOffsets = [];
  Uint8List? _xferData;
  Map<String, Object>? _xferBegin;
  int _xferNext = 0;
  int _xferLastAck = 0;

  final _notifications = StreamController<LinkNotification>.broadcast();
  final _closed = Completer<void>();
  final Map<BoardChar, Reassembler> _rx = {};

  @override
  int get mtu => 517;

  @override
  String get description => 'memory';

  @override
  Stream<LinkNotification> get notifications => _notifications.stream;

  @override
  Future<void> get closed => _closed.future;

  @override
  bool get isClosed => _closed.isCompleted;

  @override
  Future<void> close() async {
    if (isClosed) return;
    _closed.complete();
    await _notifications.close();
  }

  @override
  Future<Uint8List> read(BoardChar char) async => switch (char) {
    BoardChar.capabilities => capabilities,
    BoardChar.status => encodeMessage(
      Message(
        MsgType.deviceStatus,
        fields: {
          'battery_pct': ?batteryPct,
          'external_power': ExternalPower.no,
          'notif_count': 3,
          'ota_state': ?otaState,
          if (_caps.has(Features.wifi)) ..._connectivity.wifiStatus,
          if (_caps.has(Features.bonds)) 'bonded_count': _connectivity.bondedCount,
        },
      ),
    ),
    BoardChar.batteryLevel => Uint8List.fromList([?batteryPct]),
    _ => Uint8List(0),
  };

  @override
  Future<void> write(BoardChar char, Uint8List value, {bool withoutResponse = false}) async {
    if (isClosed) throw const LinkClosedException();
    final rx = _rx.putIfAbsent(char, () => Reassembler(char.maxMessage));
    for (final e in rx.add(value)) {
      if (e is ReassembledMessage) {
        final decoded = decodeMessage(e.bytes);
        if (decoded is Decoded) scheduleMicrotask(() => _handle(char, decoded.message));
      }
    }
  }

  /// Sends an event as the board would (e.g. after a change from another source).
  void emit(BoardChar char, Message event) {
    if (isClosed || _notifications.isClosed) return;
    for (final s in splitMessage(encodeMessage(event), maxSegmentForMtu(mtu))) {
      _notifications.add(LinkNotification(char, s));
    }
  }

  /// Each face keeps its own option values (protocol.md §5): a write of `ui.clock_face_opts` stores
  /// them for the face in use; selecting another face without writing them loads its stored values.
  /// Option values stored per face id.
  final storedFaceOptions = <String, String>{};

  void _faceOptions(Map<int, Object> values) {
    if (!config.containsKey(ConfigKey.uiClockFaceOpts)) return;
    final newId = values[ConfigKey.uiClockFaceId] as String?;
    final id = newId ?? config[ConfigKey.uiClockFaceId] as String? ?? '';
    if (values[ConfigKey.uiClockFaceOpts] case final String opts) {
      if (id.isNotEmpty) storedFaceOptions[id] = opts;
    } else if (newId != null && newId != config[ConfigKey.uiClockFaceId]) {
      values[ConfigKey.uiClockFaceOpts] = storedFaceOptions[newId] ?? '';
    }
  }

  void _reply(BoardChar char, Message req, Map<String, Object> fields) =>
      emit(char, Message(req.type | 0x80, reqId: req.reqId, fields: fields));

  Future<void> _closeAfterNotifications() async {
    await _notifications.close();
    await close();
  }

  Map<String, Object>? _bondRefusal() {
    final status = nextBondStatus;
    nextBondStatus = null;
    if (status != null) return {'status': status};
    return _caps.has(Features.bonds) ? null : {'status': StatusCode.unsupported};
  }

  void _handle(BoardChar char, Message req) {
    received.add(req.type);
    final f = req.fields;
    switch (req.type) {
      case MsgType.configGet:
        final keys = (f['key'] as List?)?.cast<int>() ?? (config.keys.toList()..sort());
        _reply(char, req, {
          'status': StatusCode.ok,
          'revision': revision,
          'entry': [
            for (final k in keys)
              if (config.containsKey(k))
                {'key': k, 'value': encodeConfigValue(configKeySpecs[k]!, config[k]!)},
          ],
        });
      case MsgType.configSet:
        if (conflictNext) {
          conflictNext = false;
          revision++;
          _reply(char, req, {'status': StatusCode.revisionConflict});
          return;
        }
        final expected = f['expected_revision'] as int?;
        if (expected != null && expected != revision) {
          _reply(char, req, {'status': StatusCode.revisionConflict});
          return;
        }
        final entries = (f['entry']! as List).cast<Map<String, Object>>();
        final changed = <int>[];
        final keyStatus = <Map<String, Object>>[];
        final values = <int, Object>{};
        for (final e in entries) {
          final key = e['key']! as int;
          if (!config.containsKey(key)) {
            keyStatus.add({'key': key, 'status': StatusCode.unknownKey});
            continue;
          }
          values[key] = decodeConfigValue(configKeySpecs[key]!, e['value']! as Uint8List);
          keyStatus.add({'key': key, 'status': StatusCode.ok});
        }
        _faceOptions(values);
        for (final MapEntry(:key, :value) in values.entries) {
          if (config[key] != value) changed.add(key);
          config[key] = value;
        }
        if (changed.isNotEmpty) revision++;
        _reply(char, req, {'status': StatusCode.ok, 'revision': revision, 'key_status': keyStatus});
        if (changed.isNotEmpty) {
          emit(
            char,
            Message(MsgType.configChanged, fields: {'revision': revision, 'key': changed..sort()}),
          );
        }
      case MsgType.configReset:
        revision++;
        _reply(char, req, {'status': StatusCode.ok, 'revision': revision});
      case MsgType.timeSync:
        config[ConfigKey.timeTzOffsetMin] = f['tz_offset_min']! as int;
        _reply(char, req, {'status': StatusCode.ok});
      case MsgType.wifiSet:
        wifiRequests.add({...f});
        _reply(char, req, {'status': _connectivity.wifiSet(f)});
      case MsgType.wifiList:
        _reply(
          char,
          req,
          _caps.hasWifiList ? _connectivity.wifiList() : {'status': StatusCode.unsupported},
        );
      case MsgType.bondsList:
        _reply(char, req, _bondRefusal() ?? _connectivity.bondsList());
      case MsgType.bondSetName:
        _reply(
          char,
          req,
          _bondRefusal() ?? {'status': _connectivity.bondSetName(f['name']! as String)},
        );
      case MsgType.bondForget:
        final refusal = _bondRefusal();
        if (refusal != null) {
          _reply(char, req, refusal);
          return;
        }
        final result = _connectivity.bondForget(f['id']! as int);
        _reply(char, req, {'status': result.status});
        if (result.disconnect) unawaited(_closeAfterNotifications());
      case MsgType.appsList:
        final offset = f['offset'] as int? ?? 0;
        _reply(char, req, {
          'status': StatusCode.ok,
          'total': apps.length,
          'app': apps.skip(offset).take(16).toList(),
        });
      case MsgType.appsSetPolicy:
        for (final e in (f['entry']! as List).cast<Map<String, Object>>()) {
          final i = apps.indexWhere((a) => a['app_id'] == e['app_id']);
          if (i >= 0) apps[i] = {...apps[i], 'policy': e['policy']!};
        }
        revision++;
        _reply(char, req, {'status': StatusCode.ok, 'revision': revision});
        emit(char, Message(MsgType.configChanged, fields: {'revision': revision}));
      case MsgType.appsForget:
        final ids = (f['app_id'] as List?)?.cast<String>();
        apps.removeWhere((a) => ids == null || ids.contains(a['app_id']));
        _reply(char, req, {'status': StatusCode.ok, 'revision': revision});
      case MsgType.assetList:
        _reply(char, req, {
          'status': StatusCode.ok,
          'total': assets.length,
          'asset': [
            for (final k in assets.keys)
              {
                'asset_type': int.parse(k.split('/').first),
                'id': k.split('/').last,
                'size': assets[k]!.length,
              },
          ],
        });
      case MsgType.xferBegin:
        _xferBeginRequest(char, req);
      case MsgType.xferChunk:
        _xferChunk(char, f);
      case MsgType.xferFinish:
        _xferFinish(char, req);
      case MsgType.xferAbort:
        aborts++;
        _xferData = null;
        _reply(char, req, {'status': StatusCode.ok});
      case MsgType.notifPost:
        notificationPosts.add({...f});
        final category = f['category'] as int? ?? Category.other;
        final priority = f['priority'] as int? ?? Priority.normal;
        final flags = f['flags'] as int? ?? 0;
        final categoryMask = config[ConfigKey.notifCategoryMask] as int? ?? 0xFFFF;
        final minPriority = config[ConfigKey.notifMinPriority] as int? ?? Priority.low;
        final showSilent = config[ConfigKey.notifShowSilent] as bool? ?? true;
        final shown =
            categoryMask & (1 << category) != 0 &&
            priority >= minPriority &&
            (flags & NotifFlags.silent == 0 || showSilent);
        _reply(char, req, {
          'status': StatusCode.ok,
          'notif_id': notificationPosts.length,
          'shown': shown,
        });
      case MsgType.notifRemove:
        notificationRemovals.add(f['key']! as String);
        _reply(char, req, {'status': StatusCode.ok});
      case MsgType.notifClear:
        notificationClears++;
        notificationPosts.clear();
        _reply(char, req, {'status': StatusCode.ok});
      default:
        _reply(char, req, {'status': StatusCode.unsupported});
    }
  }
}

extension on MemoryBoard {
  void _xferBeginRequest(BoardChar char, Message req) {
    final f = req.fields;
    begins++;
    beginRestarts.add(f['restart'] == true);
    if (failBeginWith != null) {
      _reply(char, req, {'status': failBeginWith!});
      return;
    }
    final size = f['size']! as int;
    final stored = journal;
    final resume = f['restart'] != true && stored != null && stored.length <= size;
    _xferBegin = f;
    _xferData = Uint8List(size);
    _xferNext = resume ? stored.length : 0;
    if (resume) _xferData!.setRange(0, stored.length, stored);
    _xferLastAck = _xferNext;
    _reply(char, req, {
      'status': StatusCode.ok,
      'handle': 7,
      'offset': _xferNext,
      'prefix_crc32': resume ? (journalPrefixCrc ?? crc32(stored)) : 0,
      'max_chunk': maxChunk,
      'ack_window': ackWindow,
    });
    journal = null; // used at most once
  }

  void _xferChunk(BoardChar char, Map<String, Object> f) {
    final data = f['data']! as Uint8List;
    final offset = f['offset']! as int;
    chunkOffsets.add(offset);
    void ack(int status) => emit(
      char,
      Message(MsgType.xferAck, fields: {'handle': 7, 'offset': _xferNext, 'status': status}),
    );
    if (dropChunkAt == offset) {
      dropChunkAt = null;
      return; // never arrived; the next chunk's offset is then wrong
    }
    if (offset != _xferNext) {
      ack(StatusCode.badOffset);
      return;
    }
    _xferData!.setRange(offset, offset + data.length, data);
    _xferNext += data.length;
    maxUnacked = math.max(maxUnacked, _xferNext - _xferLastAck);
    if (failAckWith != null) {
      final status = failAckWith!;
      failAckWith = null;
      ack(status);
      return;
    }
    if (_xferNext - _xferLastAck >= ackWindow || _xferNext == _xferData!.length) {
      _xferLastAck = _xferNext;
      ack(StatusCode.ok);
    }
  }

  void _xferFinish(BoardChar char, Message req) {
    final begin = _xferBegin!;
    final data = _xferData!;
    if (closeOnFinish && finishLost) {
      journalAtClose = Uint8List.sublistView(data, 0, _xferNext);
      unawaited(close());
      return;
    }
    var status = failFinishWith ?? StatusCode.ok;
    if (status == StatusCode.ok && _xferNext < data.length) status = StatusCode.badOffset;
    if (status == StatusCode.ok && crc32(data) != begin['crc32']) status = StatusCode.crcMismatch;
    if (status == StatusCode.ok &&
        sha256.convert(data).toString() != toHex(begin['sha256']! as Uint8List)) {
      status = StatusCode.hashMismatch;
    }
    if (status == StatusCode.ok && begin['kind'] == TransferKind.firmware) {
      firmware = data;
      firmwareVersion = begin['version'] as String?;
    } else if (status == StatusCode.ok) {
      assets['${begin['asset_type']}/${begin['id']}'] = data;
    }
    if (closeOnFinish) {
      unawaited(close());
      return;
    }
    _reply(char, req, {'status': status});
    if (status == StatusCode.ok && firmware == data && restartAfterFirmware) {
      unawaited(Future<void>.delayed(const Duration(milliseconds: 10), close));
    }
  }
}

class MemoryConnector implements LinkConnector {
  MemoryConnector(this.board);

  MemoryBoard board;

  @override
  Future<BoardLink> connect(BoardEndpoint endpoint) async => board;
}
