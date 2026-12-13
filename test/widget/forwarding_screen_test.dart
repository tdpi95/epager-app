import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/features/forwarding/forwarding_screen.dart';
import 'package:epager_app/features/forwarding/notification_forwarder.dart';
import 'package:epager_app/l10n/app_localizations.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_notification_platform.dart';
import '../support/memory_board.dart';

void main() {
  testWidgets('onboarding shows permission steps and enables the foreground service', (
    tester,
  ) async {
    final platform = FakeNotificationPlatform();
    final forwarder = NotificationForwarder(
      platform: platform,
      filters: MemoryForwardingFilterStore(),
    );
    addTearDown(forwarder.dispose);
    addTearDown(platform.close);
    await forwarder.start();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ForwardingScreen(platform: platform, forwarder: forwarder),
      ),
    );
    await tester.pumpAndSettle();
    final l = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l.forwardingPrivacy), findsOneWidget);
    final header = tester.getRect(find.byType(AppBar));
    expect(tester.getRect(find.byType(BackdropFilter)), header);
    expect(tester.getTopLeft(find.byType(ListView)).dy, header.top);
    expect(tester.getTopLeft(find.text(l.forwardingPrivacy)).dy, greaterThan(header.bottom));
    expect(find.text(l.forwardingNotificationAccess), findsOneWidget);
    expect(find.text(l.forwardingCompanion), findsOneWidget);
    expect(find.text(l.forwardingCompanionSelectBoard), findsOneWidget);
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, l.forwardingCompanion)).onTap,
      isNull,
    );

    await tester.tap(find.text(l.forwardingServiceNotification));
    await tester.pumpAndSettle();
    expect(platform.state.postNotifications, isTrue);

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.forwardingBackground));
    await tester.pumpAndSettle();
    expect(platform.state.serviceEnabled, isTrue);
  });

  testWidgets('companion setup targets the selected board and can be retried', (tester) async {
    const address = '12:34:56:78:90:AB';
    final platform = FakeNotificationPlatform()..associationSucceeds = false;
    final forwarder = NotificationForwarder(
      platform: platform,
      filters: MemoryForwardingFilterStore(),
    );
    final controller = BoardController(
      endpoint: const BleEndpoint(address),
      connector: MemoryConnector(
        MemoryBoard(capabilities: capabilitiesValue(), config: defaultConfig('paper')),
      ),
    );
    addTearDown(controller.dispose);
    addTearDown(forwarder.dispose);
    addTearDown(platform.close);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ForwardingScreen(platform: platform, forwarder: forwarder, controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    final l = lookupAppLocalizations(const Locale('en'));
    final tile = find.widgetWithText(ListTile, l.forwardingCompanion);
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(platform.associationRequests, [address]);
    expect(find.text(l.forwardingCompanionRetry), findsOneWidget);

    platform.associationSucceeds = true;
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(platform.associationRequests, [address, address]);
    expect(find.text(l.forwardingCompanionRetry), findsNothing);
    expect(tester.widget<ListTile>(tile).onTap, isNull);
  });

  testWidgets('each seen app has its own mask-numbers toggle', (tester) async {
    final platform = FakeNotificationPlatform();
    final store = MemoryForwardingFilterStore();
    final forwarder = NotificationForwarder(platform: platform, filters: store);
    final board = MemoryBoard(
      capabilities: capabilitiesValue(),
      config: defaultConfig('paper'),
      apps: [
        {'app_id': 'bank.app', 'name': 'Bank', 'policy': AppPolicy.default_},
        {'app_id': 'chat.app', 'name': 'Chat', 'policy': AppPolicy.default_},
      ],
    );
    final controller = BoardController(
      endpoint: const BleEndpoint('AA'),
      connector: MemoryConnector(board),
    );
    addTearDown(controller.dispose);
    addTearDown(forwarder.dispose);
    addTearDown(platform.close);
    await tester.runAsync(() async {
      await forwarder.start();
      await controller.connect();
    });
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ForwardingScreen(platform: platform, forwarder: forwarder, controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    final l = lookupAppLocalizations(const Locale('en'));
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(find.text(l.forwardingMaskNumbersOn), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(SwitchListTile, 'Bank'),
        matching: find.byTooltip(l.forwardingMaskNumbers),
      ),
    );
    await tester.pumpAndSettle();
    expect(store.masked, {'bank.app'});
    expect(find.text(l.forwardingMaskNumbersOn), findsOneWidget);
  });

  testWidgets('the test notification sends the content typed in the dialog', (tester) async {
    final platform = FakeNotificationPlatform();
    final forwarder = NotificationForwarder(
      platform: platform,
      filters: MemoryForwardingFilterStore(),
    );
    final board = MemoryBoard(capabilities: capabilitiesValue(), config: defaultConfig('paper'));
    final controller = BoardController(
      endpoint: const BleEndpoint('AA'),
      connector: MemoryConnector(board),
      onSessionChanged: forwarder.attachSession,
    );
    addTearDown(forwarder.dispose); // runs after the controller, which detaches from it
    addTearDown(controller.dispose);
    addTearDown(platform.close);
    await tester.runAsync(() async {
      await forwarder.start();
      await controller.connect();
    });
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ForwardingScreen(platform: platform, forwarder: forwarder, controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    final l = lookupAppLocalizations(const Locale('en'));
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.forwardingSendTest));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, l.forwardingTestTitle), 'Code 123456');
    await tester.enterText(find.widgetWithText(TextField, l.forwardingTestBody), 'Hello');
    await tester.tap(find.text(l.forwardingSend));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(board.notificationPosts.last['title'], 'Code 123456');
    expect(board.notificationPosts.last['body'], 'Hello');
  });
}
