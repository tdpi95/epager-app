// App-icon upload against the pinned fake board over TCP (protocol.md §6.4, §7).
@Tags(['integration'])
library;

import 'package:epager_app/ble/ble_link.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/apps/app_icons.dart';
import 'package:epager_app/features/apps/icon_render.dart';
import 'package:epager_app/features/assets/asset_transfer.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_requests.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_icon_source.dart';
import '../support/fake_board.dart';

Future<void> eventually(bool Function() condition, {String? reason}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out: ${reason ?? 'condition'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  late FakeBoardProcess board;

  setUp(() async => board = await FakeBoardProcess.start());
  tearDown(() async => board.stop());

  group('session', () {
    late BoardSession session;

    setUp(() async => session = await BoardSession.open(await board.connect()));
    tearDown(() async => session.close());

    test('uploads an icon in the board format; ASSET_LIST shows it with its version tag', () async {
      final support = session.capabilities!.supportFor(AssetType.appIcon).single;
      final uploader = SourceAppIconUploader(FakeAppIconSource({'com.example.chat': disc(48)}));

      expect(await uploader.upload(session, 'com.example.chat', support), isTrue);

      final icons = (await session.assetList()).where((a) => a.assetType == AssetType.appIcon);
      final icon = icons.single;
      expect(icon.id, appIconId('com.example.chat'));
      expect(icon.size, 88); // 24x24 mono1: 16-byte header + 72 bytes
      expect(icon.version, matches(RegExp(r'^[0-9a-f]{8}$')));
    });

    test('a file the board refuses fails with its status and leaves the session usable', () async {
      final support = session.capabilities!.supportFor(AssetType.appIcon).single;
      final good = renderAppIconFile(disc(48), support)!;
      final wrongSize = buildAssetFile(
        assetType: AssetType.appIcon,
        format: AssetFormat.mono1,
        width: 16,
        height: 16,
        payload: packMono1(16, 16, (x, y) => true),
      );
      await expectLater(
        uploadAsset(
          session,
          assetType: AssetType.appIcon,
          id: appIconId('com.bad'),
          file: wrongSize,
        ),
        throwsA(
          isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.imageInvalid),
        ),
      );
      await uploadAsset(
        session,
        assetType: AssetType.appIcon,
        id: appIconId('com.good'),
        file: good,
      );
      expect((await session.assetList()).map((a) => a.id), [appIconId('com.good')]);
    });

    test('reports progress up to the file size', () async {
      final support = session.capabilities!.supportFor(AssetType.appIcon).single;
      final progress = <int>[];
      await uploadAsset(
        session,
        assetType: AssetType.appIcon,
        id: appIconId('com.example.p'),
        file: renderAppIconFile(disc(24), support)!,
        onProgress: (acked, total) => progress.add(acked),
      );
      expect(progress.last, 88);
      expect(progress, orderedEquals([...progress]..sort()));
    });

    test('forgetting an app removes its icon on the board (contract 0.12.0)', () async {
      final support = session.capabilities!.supportFor(AssetType.appIcon).single;
      final uploader = SourceAppIconUploader(
        FakeAppIconSource({'com.example.a': disc(40), 'com.example.b': disc(30)}),
      );
      await board.command('post "Hi" app=A id=com.example.a', expect: 'posted');
      await board.command('post "Hi" app=B id=com.example.b', expect: 'posted');
      await uploader.upload(session, 'com.example.a', support);
      await uploader.upload(session, 'com.example.b', support);
      expect((await session.assetList()), hasLength(2));

      await session.appsForget(['com.example.a']);

      expect((await session.assetList()).map((a) => a.id), [appIconId('com.example.b')]);
    });
  });

  group('controller', () {
    late BoardController controller;
    late FakeAppIconSource source;

    setUp(() {
      source = FakeAppIconSource({'com.example.chat': disc(48), 'com.example.mail': disc(36)});
      controller = BoardController(
        endpoint: TcpEndpoint('127.0.0.1', board.port),
        connector: const DefaultLinkConnector(allowTcp: true),
        iconUploader: SourceAppIconUploader(source),
        reconnectDelays: const [Duration(milliseconds: 200)],
      );
    });

    tearDown(() => controller.dispose());

    test(
      'after connecting uploads the icons the board lacks; apps without an image are skipped',
      () async {
        await board.command('post "Hi" app=Chat id=com.example.chat', expect: 'posted');
        await board.command('post "Hi" app=Other id=com.example.other', expect: 'posted');

        await controller.connect();
        expect(controller.phase, ConnectionPhase.connected, reason: '${controller.lastError}');
        expect(controller.supportsAppIcons, isTrue);
        await eventually(() => controller.hasAppIcon('com.example.chat'), reason: 'chat icon');
        await eventually(() => !controller.syncingAppIcons, reason: 'sync finished');

        expect(controller.hasAppIcon('com.example.other'), isFalse);
        expect(
          source.requests.map((r) => r.$1),
          containsAll(['com.example.chat', 'com.example.other']),
        );
        expect(source.requests.every((r) => r.$2 == AppIconKind.smallIcon), isTrue);
      },
    );

    test('APP_SEEN uploads that app\'s icon; forgetting the app drops the mark', () async {
      await controller.connect();
      await eventually(() => !controller.syncingAppIcons, reason: 'initial sync');

      await board.command('post "Hi" app=Mail id=com.example.mail', expect: 'posted');
      await eventually(() => controller.hasAppIcon('com.example.mail'), reason: 'mail icon');

      expect(await controller.forgetApps(['com.example.mail']), WriteOutcome.ok);
      expect(controller.hasAppIcon('com.example.mail'), isFalse);

      // The board forgot the icon with the app: a new APP_SEEN uploads it again.
      await board.command('post "Again" app=Mail id=com.example.mail', expect: 'posted');
      await eventually(() => controller.hasAppIcon('com.example.mail'), reason: 'mail icon again');
    });
  });
}
