// Uploads one asset or firmware image with the transfer protocol (protocol.md §7): XFER_BEGIN,
// windowed XFER_CHUNKs acknowledged by XFER_ACK events, XFER_FINISH. Resumes a journaled transfer of
// the same file when its prefix CRC matches.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../ble/board_link.dart';
import '../../protocol/protocol.dart';
import '../../session/board_session.dart';

/// Upload progress: bytes the board has acknowledged out of the file size.
typedef TransferProgress = void Function(int acked, int total);

/// The caller stopped the transfer (its `cancelled` callback returned true).
class TransferCancelledException implements Exception {
  const TransferCancelledException();
}

// One transfer runs at a time on a board (protocol.md §7.1): uploads on a session are queued.
final Expando<Future<void>> _queues = Expando('transfer queue');

/// Runs [body] after the transfers queued on [session] before it; the next one waits for [body]
/// and then for [holdUntil], if given.
Future<T> _enqueue<T>(
  BoardSession session,
  Future<T> Function() body, {
  Future<void> Function(T)? holdUntil,
}) {
  final previous = _queues[session] ?? Future<void>.value();
  final run = previous.catchError((Object _) {}).then((_) => body());
  // Stored without its error: the caller gets that from [run].
  _queues[session] = run.then((v) => holdUntil?.call(v)).catchError((Object _) {});
  return run;
}

/// Uploads [file] (a complete asset file, asset-formats.md) as asset [id] of [assetType] and
/// returns once the board has installed it. Throws [BoardStatusException] when the board refuses a
/// step (NO_SPACE, TOO_LARGE, IMAGE_INVALID, ...), [TimeoutException] when it stops answering, and the link's exception when it drops.
/// A failed transfer is aborted on the board, so the next one starts clean.
Future<void> uploadAsset(
  BoardSession session, {
  required int assetType,
  required String id,
  required Uint8List file,
  String? version,
  TransferProgress? onProgress,
}) => _enqueue(session, () async {
  final fields = _beginFields(TransferKind.asset, id, file, version, assetType: assetType);
  final upload = await _sendFile(session, fields, file, onProgress);
  await upload.finish();
});

/// A firmware image the board has received completely; [finish] asks it to install the image
/// (releases.md, protocol.md §7.4). Further transfers on the session wait until [finish] succeeds,
/// fails for good, or [abort] is called.
class FirmwareUpload {
  FirmwareUpload._(this._upload) : resumedFrom = _upload.resumedFrom {
    unawaited(_upload.session.closed.then((_) => _release())); // nothing left to wait for
  }

  /// Sends [image] (the signed application image) as firmware [version] and returns once the
  /// board has acknowledged every byte. A journaled transfer of the same image is resumed. Throws
  /// like [uploadAsset]; BUSY, TOO_LARGE, VERSION_REJECTED and LOW_BATTERY come from XFER_BEGIN.
  /// A dropped link leaves the board's journal, so sending again on the next connection resumes.
  /// When [cancelled] returns true the transfer is aborted and [TransferCancelledException] thrown.
  static Future<FirmwareUpload> send(
    BoardSession session, {
    required Uint8List image,
    required String version,
    TransferProgress? onProgress,
    bool Function()? cancelled,
  }) {
    final fields = _beginFields(TransferKind.firmware, firmwareTransferId, image, version);
    return _enqueue(
      session,
      () async => FirmwareUpload._(await _sendFile(session, fields, image, onProgress, cancelled)),
      holdUntil: (u) => u._released.future,
    );
  }

  final _Upload _upload;
  final _released = Completer<void>();

  /// The offset the board resumed from (0 for a new transfer).
  final int resumedFrom;

  /// XFER_FINISH. On OK the board sets the image as its boot partition and restarts about a second
  /// later. LOW_BATTERY keeps the session, so [finish] can be called again once the board is
  /// charging; any other failure discards the transfer on the board.
  Future<void> finish() async {
    try {
      await _upload.finish();
      _release();
    } on BoardStatusException catch (e) {
      if (e.status != StatusCode.lowBattery) _release();
      rethrow;
    } catch (_) {
      _release();
      rethrow;
    }
  }

  /// Discards the received data on the board (best effort).
  Future<void> abort() async {
    await _upload.abort();
    _release();
  }

  void _release() {
    if (!_released.isCompleted) _released.complete();
  }
}

/// The `id` of a firmware transfer (protocol.md §7.2 rule 3).
const firmwareTransferId = 'firmware';

Map<String, Object> _beginFields(
  int kind,
  String id,
  Uint8List file,
  String? version, {
  int? assetType,
}) => {
  'kind': kind,
  'id': id,
  'asset_type': ?assetType,
  'size': file.length,
  'crc32': crc32(file),
  'sha256': Uint8List.fromList(sha256.convert(file).bytes),
  'version': ?version,
};

/// A transfer whose data the board has acknowledged; not yet finished.
class _Upload {
  _Upload(this.session, this.handle, this.resumedFrom, this._acks);

  final BoardSession session;
  final int handle;
  final int resumedFrom;
  final _AckQueue _acks;

  Future<void> finish() async {
    try {
      await session.requestOk(MsgType.xferFinish, {'handle': handle});
    } on BoardStatusException catch (e) {
      // LOW_BATTERY and BAD_OFFSET leave the session receiving (protocol.md §7.4).
      if (e.status != StatusCode.lowBattery) await abort();
      rethrow;
    } catch (_) {
      await abort();
      rethrow;
    } finally {
      unawaited(_acks.cancel());
    }
  }

  /// Best effort: discards the stored data; the failure the caller sees is the original one.
  Future<void> abort() async {
    unawaited(_acks.cancel());
    if (session.isClosed) return;
    await session.request(MsgType.xferAbort, {'handle': handle}).then((_) {}, onError: (_) {});
  }
}

Future<_Upload> _sendFile(
  BoardSession session,
  Map<String, Object> fields,
  Uint8List file,
  TransferProgress? onProgress, [
  bool Function()? cancelled,
]) async {
  // Acks can arrive before the BEGIN response is processed: collect them from the start.
  final acks = _AckQueue(session.events);
  int? handle;
  try {
    final begin = await _begin(session, fields, file);
    handle = begin.handle;
    await _sendAll(session, acks, begin, file, onProgress, cancelled);
    return _Upload(session, begin.handle, begin.offset, acks);
  } catch (_) {
    unawaited(acks.cancel());
    if (handle != null && !session.isClosed) {
      await session.request(MsgType.xferAbort, {'handle': handle}).then((_) {}, onError: (_) {});
    }
    rethrow;
  }
}

class _Begin {
  const _Begin({
    required this.handle,
    required this.offset,
    required this.maxChunk,
    required this.ackWindow,
  });

  final int handle;
  final int offset;
  final int maxChunk;
  final int ackWindow;
}

Future<_Begin> _begin(BoardSession session, Map<String, Object> fields, Uint8List file) async {
  var rsp = await session.requestOk(MsgType.xferBegin, fields);
  final offset = rsp.fields['offset'] as int? ?? 0;
  if (offset > 0 && rsp.fields['prefix_crc32'] != crc32Update(0, file, 0, offset)) {
    // The journaled bytes are not this file's prefix: start over (protocol.md §7.2).
    rsp = await session.requestOk(MsgType.xferBegin, {...fields, 'restart': true});
  }
  return _Begin(
    handle: rsp.fields['handle']! as int,
    offset: rsp.fields['offset'] as int? ?? 0,
    maxChunk: math.max(1, rsp.fields['max_chunk'] as int? ?? 1),
    ackWindow: math.max(1, rsp.fields['ack_window'] as int? ?? 1),
  );
}

Future<void> _sendAll(
  BoardSession session,
  _AckQueue acks,
  _Begin begin,
  Uint8List file,
  TransferProgress? onProgress,
  bool Function()? cancelled,
) async {
  final chunkLimit = math.min(
    begin.maxChunk,
    messageSpecs[MsgType.xferChunk]!.fieldByName('data')!.maxLen!,
  );
  var acked = begin.offset; // the board has everything below this
  var next = begin.offset; // the next byte to send
  int? restartedAt; // a BAD_OFFSET already handled: later chunks in flight draw the same answer
  onProgress?.call(acked, file.length);
  while (acked < file.length) {
    if (cancelled?.call() ?? false) throw const TransferCancelledException();
    // Never more than one window of unacknowledged bytes in flight (protocol.md §7.3).
    while (next < file.length && next - acked < begin.ackWindow) {
      final end = math.min(math.min(next + chunkLimit, file.length), acked + begin.ackWindow);
      await session.send(MsgType.xferChunk, {
        'handle': begin.handle,
        'offset': next,
        'data': Uint8List.sublistView(file, next, end),
      });
      next = end;
    }
    final ack = await acks.next(begin.handle, session.requestTimeout);
    final status = ack.fields['status']! as int;
    final offset = ack.fields['offset']! as int;
    if (status == StatusCode.ok) {
      acked = math.max(acked, offset);
      restartedAt = null;
    } else if (status == StatusCode.badOffset && offset < file.length) {
      // A chunk was dropped: continue from where the board is (protocol.md §7.3 rule 2).
      if (offset != restartedAt) {
        restartedAt = offset;
        acked = offset;
        next = offset;
      }
    } else {
      throw BoardStatusException(status, 'XFER_ACK');
    }
    onProgress?.call(acked, file.length);
  }
}

/// XFER_ACK events of one session, queued from creation so none is missed.
class _AckQueue {
  _AckQueue(Stream<Message> events) {
    _sub = events
        .where((m) => m.type == MsgType.xferAck)
        .listen(
          (m) {
            final waiter = _waiter;
            if (waiter != null) {
              _waiter = null;
              waiter.complete(m);
            } else {
              _queued.add(m);
            }
          },
          // The session's events end when its link closes: no ack can come any more.
          onDone: () {
            _closed = true;
            final waiter = _waiter;
            _waiter = null;
            waiter?.completeError(const LinkClosedException());
          },
        );
  }

  late final StreamSubscription<Message> _sub;
  final List<Message> _queued = [];
  Completer<Message>? _waiter;
  bool _closed = false;

  /// The next ack for [handle]; acks of other handles (an earlier session) are dropped.
  Future<Message> next(int handle, Duration timeout) async {
    while (true) {
      while (_queued.isNotEmpty) {
        final m = _queued.removeAt(0);
        if (m.fields['handle'] == handle) return m;
      }
      if (_closed) throw const LinkClosedException();
      final waiter = _waiter = Completer<Message>();
      final m = await waiter.future.timeout(
        timeout,
        onTimeout: () {
          _waiter = null;
          throw TimeoutException('no XFER_ACK', timeout);
        },
      );
      if (m.fields['handle'] == handle) return m;
    }
  }

  Future<void> cancel() => _sub.cancel();
}
