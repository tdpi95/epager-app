// Firmware update (M6) against the pinned fake board over TCP: install and restart, the board's
// refusals, LOW_BATTERY at start and finish, a dropped link with resume, a rollback, and a board of
// another contract major.
@Tags(['integration'])
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:epager_app/ble/ble_link.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/assets/asset_transfer.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/features/ota/ota_controller.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_board.dart';
import '../support/fake_ota.dart';
import '../support/firmware_images.dart';

void main() {
  late FakeBoardProcess board;

  setUp(() async => board = await FakeBoardProcess.start());
  tearDown(() async => board.stop());

  final image = buildFirmwareImage(version: '0.5.0', payload: 60000);

  group('transfer engine', () {
    late BoardSession session;

    setUp(() async => session = await BoardSession.open(await board.connect()));
    tearDown(() async => session.close());

    test('VERSION_REJECTED for a version that is not newer', () async {
      await expectLater(
        FirmwareUpload.send(session, image: image, version: '0.1.0'),
        throwsA(_status(StatusCode.versionRejected)),
      );
    });

    test('LOW_BATTERY at XFER_BEGIN', () async {
      await board.command('battery 10');
      await expectLater(
        FirmwareUpload.send(session, image: image, version: '0.5.0'),
        throwsA(_status(StatusCode.lowBattery)),
      );
    });

    test('LOW_BATTERY at XFER_FINISH keeps the data; plugged in, FINISH installs', () async {
      final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
      await board.command('battery 10');
      await expectLater(upload.finish(), throwsA(_status(StatusCode.lowBattery)));
      await board.command('battery 10 ext');
      await upload.finish();
      await board.waitFor('[ota] reboot');
    });

    test('SIGNATURE_INVALID and IMAGE_INVALID from the board image check', () async {
      for (final (command, status) in [
        ('fw-image signature_invalid', StatusCode.signatureInvalid),
        ('fw-image image_invalid', StatusCode.imageInvalid),
      ]) {
        await board.command(command);
        final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
        await expectLater(upload.finish(), throwsA(_status(status)));
      }
    });

    test('a dropped link: the next XFER_BEGIN resumes from the journal', () async {
      var dropped = false;
      await expectLater(
        FirmwareUpload.send(
          session,
          image: image,
          version: '0.5.0',
          onProgress: (acked, _) {
            if (!dropped && acked >= 20000) {
              dropped = true;
              unawaited(board.command('disconnect'));
            }
          },
        ),
        throwsA(isA<LinkClosedException>()),
      );
      session = await BoardSession.open(await board.connect());
      final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
      expect(upload.resumedFrom, greaterThan(0));
      await upload.finish();
      await board.waitFor('[ota] reboot');
    });

    test(
      'all data sent, link dropped before XFER_FINISH: resumes at the end, then installs',
      () async {
        await FirmwareUpload.send(session, image: image, version: '0.5.0');
        await board.command('disconnect');
        await session.closed;
        session = await BoardSession.open(await board.connect());
        final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
        expect(upload.resumedFrom, image.length);
        await upload.finish();
        await board.waitFor('[ota] reboot');
      },
    );

    test('a board of another contract major takes a firmware update (protocol.md §4)', () async {
      await session.close();
      // The app pretends to be major 1, so this board is the older side: read-only, firmware only.
      session = await BoardSession.open(await board.connect(), appContractVersion: '1.0.0');
      expect(session.canConfigure, isFalse);
      expect(session.compatibility.status, CompatibilityStatus.updateFirmware);
      await expectLater(
        uploadAsset(session, assetType: AssetType.appIcon, id: 'x', file: Uint8List(88)),
        throwsA(isA<ReadOnlySessionException>()),
      );
      final upload = await FirmwareUpload.send(session, image: image, version: '0.5.0');
      await upload.finish();
      await board.waitFor('[ota] reboot');
    });
  });

  group('OTA flow', () {
    late BoardController controller;
    late FakeSource source;
    late OtaController ota;

    setUp(() async {
      controller = BoardController(
        endpoint: TcpEndpoint('127.0.0.1', board.port),
        connector: const DefaultLinkConnector(allowTcp: true),
        reconnectDelays: const [Duration(milliseconds: 300)],
      );
      await controller.connect();
      source = FakeSource(image, boardId: controller.capabilities!.boardId);
      ota = OtaController(
        board: controller,
        source: source,
        phoneBattery: FakeBattery(),
        reconnectTimeout: const Duration(seconds: 20),
        verifyTimeout: const Duration(seconds: 20),
        pollInterval: const Duration(milliseconds: 200),
      );
    });

    tearDown(() {
      ota.dispose();
      controller.dispose();
    });

    test('install: restart, reconnect, ota_state updated, new version', () async {
      await ota.check();
      expect(ota.step, OtaStep.available);
      await ota.install();
      expect(ota.step, OtaStep.updated, reason: '${ota.failure}');
      expect(controller.capabilities!.firmwareVersion, '0.5.0');
    }, timeout: const Timeout(Duration(seconds: 60)));

    test('a failed self-check is reported as rolled back', () async {
      await board.command('self-check fail');
      await ota.check();
      await ota.install();
      expect(ota.step, OtaStep.rolledBack, reason: '${ota.failure}');
      expect(controller.capabilities!.firmwareVersion, '0.1.0');
    }, timeout: const Timeout(Duration(seconds: 60)));

    test('a dropped link while sending: reconnects and resumes', () async {
      await ota.check();
      var dropped = false;
      ota.addListener(() {
        if (!dropped && ota.step == OtaStep.sending && ota.done >= 20000) {
          dropped = true;
          unawaited(board.command('disconnect'));
        }
      });
      final steps = <OtaStep>[];
      ota.addListener(() {
        if (steps.isEmpty || steps.last != ota.step) steps.add(ota.step);
      });
      await ota.install();
      expect(ota.step, OtaStep.updated, reason: '${ota.failure}');
      expect(steps, containsAllInOrder([OtaStep.sending, OtaStep.reconnecting, OtaStep.sending]));
    }, timeout: const Timeout(Duration(seconds: 60)));
  });
}

Matcher _status(int status) =>
    isA<BoardStatusException>().having((e) => e.status, 'status', status);
