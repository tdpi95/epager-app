// The OTA flow against the in-memory board: release choice, gates, refusals, LOW_BATTERY at finish,
// the restart and the result the new image reports.
import 'dart:async';

import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/features/ota/firmware_image.dart';
import 'package:epager_app/features/ota/firmware_source.dart';
import 'package:epager_app/features/ota/ota_controller.dart';
import 'package:epager_app/features/ota/phone_battery.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_ota.dart';
import '../support/firmware_images.dart';
import '../support/memory_board.dart';

const _endpoint = TcpEndpoint('memory', 1);

void main() {
  late MemoryBoard board;
  late MemoryConnector connector;
  late BoardController controller;
  late FakeSource source;
  late FakeBattery battery;
  late OtaController ota;
  late List<OtaStep> steps;

  MemoryBoard newBoard({String firmware = '0.1.0', int? otaState}) =>
      MemoryBoard(
          capabilities: capabilitiesValue(firmwareVersion: firmware),
          config: defaultConfig('paper'),
        )
        ..otaState = otaState
        ..ackWindow = 2000
        ..maxChunk = 400;

  OtaController makeOta({bool developerMode = false}) {
    final c = OtaController(
      board: controller,
      source: source,
      phoneBattery: battery,
      developerMode: developerMode,
      reconnectTimeout: const Duration(seconds: 2),
      verifyTimeout: const Duration(seconds: 2),
      pollInterval: const Duration(milliseconds: 20),
      resendGrace: const Duration(milliseconds: 100),
    );
    c.addListener(() {
      if (steps.isEmpty || steps.last != c.step) steps.add(c.step);
    });
    return c;
  }

  setUp(() async {
    board = newBoard();
    connector = MemoryConnector(board);
    controller = BoardController(
      endpoint: _endpoint,
      connector: connector,
      reconnectDelays: const [Duration(milliseconds: 10)],
    );
    await controller.connect();
    source = FakeSource(buildFirmwareImage(payload: 2000));
    battery = FakeBattery();
    steps = [];
    ota = makeOta();
  });

  tearDown(() {
    ota.dispose();
    controller.dispose();
  });

  /// After the firmware is installed the board restarts as [next].
  void restartsAs(MemoryBoard next) {
    board.restartAfterFirmware = true;
    unawaited(board.closed.then((_) => connector.board = next));
  }

  group('check', () {
    test('a newer release for this board is offered', () async {
      await ota.check();
      expect(ota.step, OtaStep.available);
      expect(ota.offer!.manifest.version, '0.5.0');
      expect(source.fetches, [false]);
    });

    test('the same version: no update, with the reason', () async {
      source.version = '0.1.0';
      await ota.check();
      expect(ota.step, OtaStep.noUpdate);
      expect(ota.refusal!.reason, ReleaseRefusal.notNewer);
    });

    test('a pre-release is offered only in developer mode, which asks for pre-releases', () async {
      source.version = '0.5.0-rc.1';
      await ota.check();
      expect(ota.refusal!.reason, ReleaseRefusal.prerelease);
      ota.developerMode = true;
      await Future<void>.delayed(Duration.zero);
      expect(ota.step, OtaStep.available);
      expect(source.fetches.last, isTrue);
    });

    test('no connection to the server', () async {
      source.fetchError = const FirmwareFetchException(FirmwareFetchProblem.network);
      await ota.check();
      expect(ota.step, OtaStep.failed);
      expect((ota.failure! as OtaFetchFailed).problem, FirmwareFetchProblem.network);
    });
  });

  group('install', () {
    test('download, send, finish, restart, updated', () async {
      restartsAs(newBoard(firmware: '0.5.0', otaState: OtaState.updated));
      await ota.check();
      await ota.install();
      expect(ota.step, OtaStep.updated, reason: '${ota.failure}');
      expect(board.firmware, source.image);
      expect(board.firmwareVersion, '0.5.0');
      expect(steps, [
        OtaStep.checking,
        OtaStep.available,
        OtaStep.downloading,
        OtaStep.sending,
        OtaStep.finishing,
        OtaStep.restarting,
        OtaStep.updated,
      ]);
      expect(controller.capabilities!.firmwareVersion, '0.5.0');
    });

    group('the answer to XFER_FINISH is lost', () {
      /// The link closes as XFER_FINISH arrives, which the board never sees; it comes back on the
      /// old firmware as [next], with the received data journaled.
      void finishLostThen(MemoryBoard from, MemoryBoard next) {
        from
          ..closeOnFinish = true
          ..finishLost = true;
        unawaited(from.closed.then((_) => connector.board = next..journal = from.journalAtClose));
      }

      test('never arrived: resumed at the end, finished again, updated', () async {
        final second = newBoard();
        finishLostThen(board, second);
        second.restartAfterFirmware = true;
        unawaited(
          second.closed.then((_) {
            connector.board = newBoard(firmware: '0.5.0', otaState: OtaState.updated);
          }),
        );
        await ota.check();
        await ota.install();
        expect(ota.step, OtaStep.updated, reason: '${ota.failure}');
        expect(second.begins, 1);
        expect(second.chunkOffsets, isEmpty, reason: 'every byte was journaled');
        expect(second.firmware, source.image);
        expect(
          steps,
          containsAllInOrder([
            OtaStep.finishing,
            OtaStep.restarting,
            OtaStep.sending,
            OtaStep.finishing,
            OtaStep.restarting,
            OtaStep.updated,
          ]),
        );
      });

      test('lost twice: sent again only once, then the board is reported lost', () async {
        final second = newBoard();
        finishLostThen(board, second);
        finishLostThen(second, newBoard());
        await ota.check();
        await ota.install();
        expect(ota.step, OtaStep.failed);
        expect(ota.failure, isA<OtaBoardLost>());
        expect(second.begins, 1);
      });

      test('arrived and installed: nothing is sent again', () async {
        final next = newBoard(firmware: '0.5.0');
        board.closeOnFinish = true;
        unawaited(board.closed.then((_) => connector.board = next));
        await ota.check();
        await ota.install();
        expect(ota.step, OtaStep.updated, reason: '${ota.failure}');
        expect(board.firmware, source.image);
        expect(next.begins, 0);
      });
    });

    test('pending_verify, then rolled back', () async {
      final next = newBoard(otaState: OtaState.pendingVerify);
      restartsAs(next);
      await ota.check();
      final done = ota.install();
      await _until(() => ota.step == OtaStep.verifying);
      next.otaState = OtaState.rolledBack;
      await done;
      expect(ota.step, OtaStep.rolledBack);
    });

    test('a phone below the minimum and not charging does not start', () async {
      battery.reading = const PhoneBatteryReading(level: 10);
      await ota.check();
      await ota.install();
      expect(ota.step, OtaStep.failed);
      expect((ota.failure! as OtaPhoneBatteryLow).level, 10);
      expect(board.begins, 0);
    });

    test('a low phone that is charging may update', () async {
      battery.reading = const PhoneBatteryReading(level: 10, charging: true);
      restartsAs(newBoard(firmware: '0.5.0', otaState: OtaState.updated));
      await ota.check();
      await ota.install();
      expect(ota.step, OtaStep.updated);
    });

    test('an unsigned image is refused unless developer mode is on', () async {
      source.image = buildFirmwareImage(payload: 2000, signed: false);
      await ota.check();
      await ota.install();
      expect((ota.failure! as OtaImageRejected).kind, FirmwareImageKind.unsigned);
      expect(board.begins, 0);

      ota.dispose();
      ota = makeOta(developerMode: true);
      restartsAs(newBoard(firmware: '0.5.0', otaState: OtaState.updated));
      await ota.check();
      await ota.install();
      expect(ota.step, OtaStep.updated);
      expect(ota.imageInfo!.kind, FirmwareImageKind.unsigned);
    });

    test('a board refusal at XFER_BEGIN is reported with its status', () async {
      board.failBeginWith = StatusCode.versionRejected;
      await ota.check();
      await ota.install();
      expect((ota.failure! as OtaBoardRefused).status, StatusCode.versionRejected);
    });

    test('LOW_BATTERY at XFER_FINISH waits for a retry, which installs', () async {
      board.failFinishWith = StatusCode.lowBattery;
      restartsAs(newBoard(firmware: '0.5.0', otaState: OtaState.updated));
      await ota.check();
      await ota.install();
      expect(ota.step, OtaStep.lowBatteryAtFinish);
      expect(ota.busy, isTrue);
      board.failFinishWith = null;
      await ota.retryFinish();
      expect(ota.step, OtaStep.updated);
    });

    test('cancel while sending aborts on the board and offers the release again', () async {
      board
        ..maxChunk = 20
        ..ackWindow = 40;
      await ota.check();
      ota.addListener(() {
        if (ota.step == OtaStep.sending && ota.done > 100) ota.cancel();
      });
      await ota.install();
      expect(ota.step, OtaStep.available);
      expect(board.aborts, 1);
      expect(board.firmware, isNull);
    });

    test('measures the rate while sending and estimates the time left', () async {
      var now = DateTime(2026);
      ota.dispose();
      ota = OtaController(
        board: controller,
        source: source,
        phoneBattery: battery,
        clock: () => now = now.add(const Duration(milliseconds: 500)),
        reconnectTimeout: const Duration(milliseconds: 200),
        verifyTimeout: const Duration(milliseconds: 200),
      );
      board
        ..maxChunk = 100
        ..ackWindow = 1000;
      final seen = <(Duration?, double?)>[];
      ota.addListener(() {
        if (ota.step == OtaStep.sending) seen.add((ota.remaining, ota.bytesPerSecond));
      });
      await ota.check();
      await ota.install();
      final measured = seen.where((s) => s.$2 != null).toList();
      expect(measured, isNotEmpty);
      expect(measured.first.$1, isNotNull);
      expect(seen.first.$2, isNull, reason: 'no estimate before any data');
    });
  });

  group('developer mode local file', () {
    test('uses the version from the image', () async {
      ota.dispose();
      ota = makeOta(developerMode: true);
      restartsAs(newBoard(firmware: '0.7.0', otaState: OtaState.updated));
      ota.useLocalImage('fw.bin', buildFirmwareImage(version: '0.7.0', payload: 2000));
      expect(ota.step, OtaStep.localReady);
      expect(ota.localImage!.info.appVersion, '0.7.0');
      await ota.install();
      expect(board.firmwareVersion, '0.7.0');
      expect(ota.step, OtaStep.updated);
    });

    test('is ignored outside developer mode', () {
      ota.useLocalImage('fw.bin', buildFirmwareImage());
      expect(ota.localImage, isNull);
    });
  });
}

Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
