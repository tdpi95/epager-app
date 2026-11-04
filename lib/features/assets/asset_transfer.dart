// Uploads one asset with the transfer protocol (protocol.md §7): XFER_BEGIN, windowed XFER_CHUNKs
// acknowledged by XFER_ACK events, XFER_FINISH. Resumes a journaled transfer of the same file when
// its prefix CRC matches.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../protocol/protocol.dart';
import '../../session/board_session.dart';

/// Upload progress: bytes the board has acknowledged out of the file size.
typedef TransferProgress = void Function(int acked, int total);

// One transfer runs at a time on a board (protocol.md §7.1): uploads on a session are queued.
final Expando<Future<void>> _queues = Expando('transfer queue');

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
}) {
  final previous = _queues[session] ?? Future<void>.value();
  final run = previous
      .catchError((Object _) {})
      .then(
        (_) => _upload(
          session,
          assetType: assetType,
          id: id,
          file: file,
          version: version,
          onProgress: onProgress,
        ),
      );
  _queues[session] = run;
  return run;
}

Future<void> _upload(
  BoardSession session, {
  required int assetType,
  required String id,
  required Uint8List file,
  String? version,
  TransferProgress? onProgress,
}) async {
  // Acks can arrive before the BEGIN response is processed: collect them from the start.
  final acks = _AckQueue(session.events);
  int? handle;
  try {
    final begin = await _begin(session, assetType, id, file, version);
    handle = begin.handle;
    await _sendAll(session, acks, begin, file, onProgress);
    await session.requestOk(MsgType.xferFinish, {'handle': handle});
    handle = null; // installed: nothing left to abort
  } catch (_) {
    if (handle != null && !session.isClosed) {
      // Best effort: discards the stored data; the failure the caller sees is the original one.
      await session.request(MsgType.xferAbort, {'handle': handle}).then((_) {}, onError: (_) {});
    }
    rethrow;
  } finally {
    unawaited(acks.cancel());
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

Future<_Begin> _begin(
  BoardSession session,
  int assetType,
  String id,
  Uint8List file,
  String? version,
) async {
  final fields = <String, Object>{
    'kind': TransferKind.asset,
    'id': id,
    'asset_type': assetType,
    'size': file.length,
    'crc32': crc32(file),
    'sha256': Uint8List.fromList(sha256.convert(file).bytes),
    'version': ?version,
  };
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
    _sub = events.where((m) => m.type == MsgType.xferAck).listen((m) {
      final waiter = _waiter;
      if (waiter != null) {
        _waiter = null;
        waiter.complete(m);
      } else {
        _queued.add(m);
      }
    });
  }

  late final StreamSubscription<Message> _sub;
  final List<Message> _queued = [];
  Completer<Message>? _waiter;

  /// The next ack for [handle]; acks of other handles (an earlier session) are dropped.
  Future<Message> next(int handle, Duration timeout) async {
    while (true) {
      while (_queued.isNotEmpty) {
        final m = _queued.removeAt(0);
        if (m.fields['handle'] == handle) return m;
      }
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
