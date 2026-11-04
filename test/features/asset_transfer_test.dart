// The transfer engine against the in-memory board: windowing, resume, lost chunks, failures.
import 'dart:async';
import 'dart:typed_data';

import 'package:epager_app/features/assets/asset_transfer.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/memory_board.dart';

Uint8List _file(int length) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) (i * 7 + 3) & 0xFF]);

void main() {
  late MemoryBoard board;
  late BoardSession session;

  setUp(() async {
    board = MemoryBoard(capabilities: capabilitiesValue(), config: defaultConfig('paper'));
    session = await BoardSession.open(board, requestTimeout: const Duration(milliseconds: 500));
  });

  tearDown(() => session.close());

  Future<void> upload(Uint8List file, {TransferProgress? onProgress}) => uploadAsset(
    session,
    assetType: AssetType.appIcon,
    id: 'abc',
    file: file,
    onProgress: onProgress,
  );

  test('sends the file in chunks no larger than max_chunk and installs it', () async {
    board
      ..maxChunk = 20
      ..ackWindow = 50;
    final file = _file(130);
    final progress = <int>[];
    await upload(file, onProgress: (acked, total) => progress.add(acked));

    expect(board.assets['${AssetType.appIcon}/abc'], file);
    expect(board.chunkOffsets.first, 0);
    expect(board.chunkOffsets, orderedEquals([...board.chunkOffsets]..sort()));
    expect(progress.first, 0);
    expect(progress.last, 130);
    expect(board.aborts, 0);
  });

  test('never has more than one ack window of bytes in flight', () async {
    board
      ..maxChunk = 20
      ..ackWindow = 45;
    await upload(_file(300));
    expect(board.maxUnacked, lessThanOrEqualTo(45));
    expect(board.assets, isNotEmpty);
  });

  test(
    'a lost chunk is answered BAD_OFFSET and the engine continues from the acked offset',
    () async {
      board
        ..maxChunk = 20
        ..ackWindow = 100
        ..dropChunkAt = 20;
      final file = _file(100);
      await upload(file);
      expect(board.assets['${AssetType.appIcon}/abc'], file);
      expect(board.chunkOffsets.where((o) => o == 20), hasLength(2)); // sent again
    },
  );

  test('resumes a journaled transfer whose prefix CRC matches', () async {
    final file = _file(100);
    board.journal = Uint8List.sublistView(file, 0, 40);
    await upload(file);
    expect(board.beginRestarts, [false]);
    expect(board.chunkOffsets.first, 40);
    expect(board.assets['${AssetType.appIcon}/abc'], file);
  });

  test('restarts when the journaled prefix CRC differs', () async {
    final file = _file(100);
    board
      ..journal = Uint8List(40)
      ..journalPrefixCrc = 1234;
    await upload(file);
    expect(board.beginRestarts, [false, true]);
    expect(board.chunkOffsets.first, 0);
    expect(board.assets['${AssetType.appIcon}/abc'], file);
  });

  test('XFER_BEGIN refused: the status is thrown and nothing is aborted', () async {
    board.failBeginWith = StatusCode.noSpace;
    await expectLater(
      upload(_file(50)),
      throwsA(isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.noSpace)),
    );
    expect(board.aborts, 0);
  });

  test('a failed ack aborts the session and throws the status', () async {
    board
      ..maxChunk = 20
      ..failAckWith = StatusCode.noSpace;
    await expectLater(
      upload(_file(100)),
      throwsA(isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.noSpace)),
    );
    expect(board.aborts, 1);
    expect(board.assets, isEmpty);
  });

  test('XFER_FINISH refused (IMAGE_INVALID): thrown, aborted, nothing installed', () async {
    board.failFinishWith = StatusCode.imageInvalid;
    await expectLater(
      upload(_file(50)),
      throwsA(
        isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.imageInvalid),
      ),
    );
    expect(board.aborts, 1);
    expect(board.assets, isEmpty);
  });

  test('a board that never acks times out instead of hanging', () async {
    board
      ..maxChunk = 200
      ..ackWindow = 1000
      ..dropChunkAt = 0; // the only chunk is lost: no later chunk draws a BAD_OFFSET
    await expectLater(upload(_file(100)), throwsA(isA<TimeoutException>()));
  });

  test('uploads on one session run one after the other', () async {
    final a = upload(_file(60));
    final b = uploadAsset(session, assetType: AssetType.appIcon, id: 'def', file: _file(70));
    await Future.wait([a, b]);
    expect(board.begins, 2);
    expect(
      board.assets.keys,
      containsAll(['${AssetType.appIcon}/abc', '${AssetType.appIcon}/def']),
    );
  });
}
