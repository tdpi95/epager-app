// Firmware through the transfer engine (protocol.md §7, releases.md) against the in-memory board.
import 'dart:async';
import 'dart:typed_data';

import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/assets/asset_transfer.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/firmware_images.dart';
import '../support/memory_board.dart';

void main() {
  late MemoryBoard board;
  late BoardSession session;
  final image = buildFirmwareImage(payload: 300);

  Future<void> open({String contract = contractVersion, int? ver}) async {
    board =
        MemoryBoard(
            capabilities: capabilitiesValue(contract: contract, ver: ver),
            config: defaultConfig('paper'),
          )
          ..maxChunk = 200
          ..ackWindow = 1000;
    session = await BoardSession.open(board, requestTimeout: const Duration(milliseconds: 500));
  }

  setUp(open);
  tearDown(() => session.close());

  test('XFER_BEGIN kind firmware, id "firmware", the release version; FINISH installs', () async {
    final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
    expect(upload.resumedFrom, 0);
    expect(board.firmware, isNull);
    await upload.finish();
    expect(board.firmware, image);
    expect(board.firmwareVersion, '0.5.0');
    expect(board.assets, isEmpty);
  });

  test('a journaled transfer of the same image resumes', () async {
    board.journal = Uint8List.sublistView(image, 0, 4096);
    final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
    expect(upload.resumedFrom, 4096);
    expect(board.chunkOffsets.first, 4096);
    await upload.finish();
    expect(board.firmware, image);
  });

  test('LOW_BATTERY at FINISH keeps the data; other transfers wait; a retry installs', () async {
    board.failFinishWith = StatusCode.lowBattery;
    final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
    await expectLater(
      upload.finish(),
      throwsA(isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.lowBattery)),
    );
    expect(board.aborts, 0);

    var iconDone = false;
    final icon = uploadAsset(
      session,
      assetType: AssetType.appIcon,
      id: 'abc',
      file: Uint8List(88),
    ).then((_) => iconDone = true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(iconDone, isFalse, reason: 'the firmware session is not finished yet');

    board.failFinishWith = null;
    await upload.finish();
    expect(board.firmware, image);
    await icon;
    expect(iconDone, isTrue);
  });

  test('a refused FINISH aborts the transfer and frees the queue', () async {
    board.failFinishWith = StatusCode.signatureInvalid;
    final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
    await expectLater(upload.finish(), throwsA(isA<BoardStatusException>()));
    expect(board.aborts, 1);
    board.failFinishWith = null;
    await uploadAsset(session, assetType: AssetType.appIcon, id: 'abc', file: Uint8List(88));
  });

  test('a refused BEGIN (VERSION_REJECTED) throws its status', () async {
    board.failBeginWith = StatusCode.versionRejected;
    await expectLater(
      FirmwareUpload.send(session, image: image, version: '0.1.0'),
      throwsA(
        isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.versionRejected),
      ),
    );
  });

  test('cancelling aborts the transfer on the board', () async {
    board
      ..maxChunk = 20
      ..ackWindow = 40;
    var acked = 0;
    await expectLater(
      FirmwareUpload.send(
        session,
        image: image,
        version: '0.5.0',
        onProgress: (a, _) => acked = a,
        cancelled: () => acked >= 200,
      ),
      throwsA(isA<TransferCancelledException>()),
    );
    expect(board.aborts, 1);
    expect(board.firmware, isNull);
  });

  test('a link that drops while waiting for an ack fails at once, not after the timeout', () async {
    await session.close(); // closes the setUp board too
    board = MemoryBoard(capabilities: capabilitiesValue(), config: defaultConfig('paper'));
    final silent = _SilentChunks(board);
    session = await BoardSession.open(silent, requestTimeout: const Duration(seconds: 30));
    final send = FirmwareUpload.send(session, image: image, version: '0.5.0');
    // The board takes the chunks but never acknowledges them; then the link drops.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await silent.close();
    await expectLater(
      send.timeout(const Duration(seconds: 5)),
      throwsA(isA<LinkClosedException>()),
    );
  });

  test('a board of another contract major takes firmware, nothing else (protocol.md §4)', () async {
    await session.close();
    await open(contract: '1.0.0', ver: 1);
    expect(session.canConfigure, isFalse);
    await expectLater(
      uploadAsset(session, assetType: AssetType.appIcon, id: 'abc', file: Uint8List(88)),
      throwsA(isA<ReadOnlySessionException>()),
    );
    final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
    await upload.finish();
    expect(board.firmware, image);
  });
}

/// Passes everything to [inner] except XFER_CHUNK writes, which vanish (no XFER_ACK ever comes).
class _SilentChunks implements BoardLink {
  _SilentChunks(this.inner);

  final MemoryBoard inner;

  @override
  int get mtu => inner.mtu;

  @override
  String get description => 'silent';

  @override
  Future<Uint8List> read(BoardChar char) => inner.read(char);

  @override
  Future<void> write(BoardChar char, Uint8List value, {bool withoutResponse = false}) async {
    if (char == BoardChar.transfer && withoutResponse) return;
    await inner.write(char, value, withoutResponse: withoutResponse);
  }

  @override
  Stream<LinkNotification> get notifications => inner.notifications;

  @override
  Future<void> get closed => inner.closed;

  @override
  bool get isClosed => inner.isClosed;

  @override
  Future<void> close() => inner.close();
}
