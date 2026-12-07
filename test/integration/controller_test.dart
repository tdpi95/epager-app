// BoardController end to end against the pinned fake board over TCP.
@Tags(['integration'])
library;

import 'package:epager_app/ble/ble_link.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/apps/app_icons.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_board.dart';

class RecordingUploader implements AppIconUploader {
  final List<(String, AssetSupport)> calls = [];

  @override
  bool canRender(int format) => true;

  @override
  Future<bool> upload(BoardSession session, String appId, AssetSupport support) async {
    calls.add((appId, support));
    return true;
  }
}

/// Polls [condition] (the controller updates asynchronously from board events).
Future<void> eventually(bool Function() condition, {String? reason}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out: ${reason ?? 'condition'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  late FakeBoardProcess board;
  late BoardController controller;
  late RecordingUploader uploader;

  setUp(() async {
    board = await FakeBoardProcess.start();
    uploader = RecordingUploader();
    controller = BoardController(
      endpoint: TcpEndpoint('127.0.0.1', board.port),
      connector: const DefaultLinkConnector(allowTcp: true),
      iconUploader: uploader,
      reconnectDelays: const [Duration(milliseconds: 200)],
    );
  });

  tearDown(() async {
    controller.dispose();
    await board.stop();
  });

  test('connect: time sync, config, status, apps; missing icons reconciled', () async {
    // Board state before the app connects: two seen apps, one with an icon already installed.
    await board.command('icon com.zing.zalo zalo', expect: 'icon installed');
    await board.command('post "Hi" app=Zalo id=com.zing.zalo', expect: 'posted');
    await board.command('post "Hi" app=Chat id=com.example.chat', expect: 'posted');

    await controller.connect();
    expect(controller.phase, ConnectionPhase.connected, reason: '${controller.lastError}');
    expect(controller.canWrite, isTrue);
    expect(controller.config[ConfigKey.timeTzOffsetMin], DateTime.now().timeZoneOffset.inMinutes);
    expect(controller.config.containsKey(ConfigKey.displayFullRefreshEvery), isTrue);
    expect(controller.status, isNotNull);
    expect(
      controller.apps!.map((a) => a.appId),
      containsAll(['com.zing.zalo', 'com.example.chat']),
    );
    // Icons are sent in the background after connecting.
    await eventually(() => uploader.calls.isNotEmpty, reason: 'icon upload');
    expect(uploader.calls.map((c) => c.$1), ['com.example.chat']);
    final support = uploader.calls.single.$2;
    expect((support.width, support.height, support.format), (24, 24, AssetFormat.mono1));
  });

  // The console's config commands need the board's one link to be free (tools/README.md), so the
  // live CONFIG_CHANGED path is covered by session_test.dart and the controller unit tests.
  test('a change made while the app was away is loaded on reconnect', () async {
    await controller.connect();
    expect(controller.config[ConfigKey.uiClock24h], isTrue);
    final revision = controller.revision!;
    await controller.disconnect();
    await board.command('clock 12');
    await controller.connect();
    expect(controller.config[ConfigKey.uiClock24h], isFalse);
    expect(controller.revision, greaterThan(revision));
  });

  test('writes with expected_revision; policy change refreshes apps', () async {
    await controller.connect();
    expect(await controller.setConfig(ConfigKey.notifMinPriority, Priority.high), WriteOutcome.ok);
    expect(controller.config[ConfigKey.notifMinPriority], Priority.high);

    await board.command('post "Hi" app=Mail id=com.example.mail', expect: 'posted');
    await eventually(
      () => controller.apps!.any((a) => a.appId == 'com.example.mail'),
      reason: 'APP_SEEN',
    );
    expect(uploader.calls.map((c) => c.$1), ['com.example.mail']);
    expect(await controller.setAppPolicy('com.example.mail', AppPolicy.block), WriteOutcome.ok);
    expect(
      controller.apps!.firstWhere((a) => a.appId == 'com.example.mail').policy,
      AppPolicy.block,
    );
    expect(await controller.forgetApps(), WriteOutcome.ok);
    expect(controller.apps, isEmpty);
  });

  test('each face keeps its options: switching faces reloads ui.clock_face_opts', () async {
    await controller.connect();
    // Without its screen the fake board lists no built-in faces; the core stores options by id anyway.
    expect(await controller.setConfig(ConfigKey.uiClockFaceId, 'epager.big'), WriteOutcome.ok);
    expect(await controller.setConfig(ConfigKey.uiClockFaceOpts, '0200'), WriteOutcome.ok);
    expect(await controller.setConfig(ConfigKey.uiClockFaceId, 'epager.minimal'), WriteOutcome.ok);
    expect(controller.config[ConfigKey.uiClockFaceOpts], '', reason: 'Minimal has none stored');
    expect(await controller.setConfig(ConfigKey.uiClockFaceId, 'epager.big'), WriteOutcome.ok);
    expect(controller.config[ConfigKey.uiClockFaceOpts], '0200');
  });

  test('reset restores defaults', () async {
    await controller.connect();
    await controller.setConfig(ConfigKey.uiLanguage, Language.vi);
    expect(await controller.resetConfig(), WriteOutcome.ok);
    expect(controller.config[ConfigKey.uiLanguage], Language.en);
  });

  test('the board dropping the link: reconnect, and the connect hook runs again', () async {
    await controller.connect();
    await board.command('disconnect');
    await eventually(() => controller.phase != ConnectionPhase.connected, reason: 'drop seen');
    await eventually(() => controller.phase == ConnectionPhase.connected, reason: 'reconnected');
    expect(controller.config, isNotEmpty);
    expect(await controller.setConfig(ConfigKey.uiClock24h, false), WriteOutcome.ok);
  });
}
