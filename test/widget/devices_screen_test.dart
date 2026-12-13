import 'dart:async';

import 'package:epager_app/app.dart';
import 'package:epager_app/app_providers.dart';
import 'package:epager_app/ble/ble_link.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/app_settings/app_settings.dart';
import 'package:epager_app/features/demo/demo_board.dart';
import 'package:epager_app/features/devices/known_boards.dart';
import 'package:epager_app/features/forwarding/notification_forwarder.dart';
import 'package:epager_app/l10n/app_localizations.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_notification_platform.dart';
import '../support/memory_board.dart';

final l = lookupAppLocalizations(const Locale('en'));

class FakeScanner implements BoardScanner {
  // ignore: close_sinks, lives as long as the test
  final results = StreamController<DiscoveredBoard>.broadcast();
  bool permitted = true;
  final List<BoardEndpoint> unpaired = [];

  @override
  Future<bool> ensurePermissions() async => permitted;

  @override
  Stream<DiscoveredBoard> start() => results.stream;

  @override
  Future<void> stop() async {}

  @override
  Future<void> unpair(BoardEndpoint endpoint) async => unpaired.add(endpoint);
}

class FakeAppSettingsPreferences extends Fake implements SharedPreferencesAsync {
  FakeAppSettingsPreferences({this.shouldFailWrites});

  final Map<String, List<String>> _values = {};
  final bool Function()? shouldFailWrites;

  @override
  Future<List<String>?> getStringList(String key) async => _values[key];

  @override
  Future<void> setStringList(String key, List<String> value) async {
    if (shouldFailWrites?.call() ?? false) throw StateError('App settings write failed');
    _values[key] = List.of(value);
  }
}

Future<(FakeScanner, MemoryKnownBoardStore)> pumpApp(
  WidgetTester tester, {
  List<KnownBoard> known = const [],
  bool developer = false,
  LinkConnector? connector,
  NotificationForwarder? forwarder,
  DemoBoards? demo,
  FakeAppSettingsPreferences? appSettings,
}) async {
  final scanner = FakeScanner();
  final store = MemoryKnownBoardStore(known);
  final notifications = FakeNotificationPlatform();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appSettingsPreferencesProvider.overrideWithValue(
          appSettings ?? FakeAppSettingsPreferences(),
        ),
        boardScannerProvider.overrideWithValue(scanner),
        knownBoardsProvider.overrideWithValue(KnownBoards(store)),
        developerFeaturesProvider.overrideWithValue(developer),
        demoBoardsProvider.overrideWithValue(demo ?? DemoBoards(connectDelay: Duration.zero)),
        notificationPlatformProvider.overrideWithValue(notifications),
        forwardingFilterStoreProvider.overrideWithValue(MemoryForwardingFilterStore()),
        if (connector != null) linkConnectorProvider.overrideWithValue(connector),
        if (forwarder != null) notificationForwarderProvider.overrideWithValue(forwarder),
      ],
      child: const EpagerApp(),
    ),
  );
  await tester.pumpAndSettle();
  return (scanner, store);
}

void main() {
  testWidgets('app language and theme change immediately and survive a restart', (tester) async {
    final vi = lookupAppLocalizations(const Locale('vi'));
    final preferences = FakeAppSettingsPreferences();
    final platform = tester.binding.platformDispatcher;
    platform.localesTestValue = const [Locale('en')];
    platform.platformBrightnessTestValue = Brightness.light;
    addTearDown(platform.clearLocalesTestValue);
    addTearDown(platform.clearPlatformBrightnessTestValue);

    Brightness brightness() => Theme.of(tester.element(find.byType(AppBar))).brightness;
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await pumpApp(tester, appSettings: preferences);
    expect(find.text(l.devicesTitle), findsOneWidget);
    expect(brightness(), Brightness.light);
    await tap(find.byTooltip(l.appSettingsTitle));
    await tap(find.text('Tiếng Việt'));
    expect(find.text(vi.appSettingsTitle), findsOneWidget);
    await tap(find.text(vi.appSettingsDark));
    expect(brightness(), Brightness.dark);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text(vi.devicesTitle), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, appSettings: preferences);
    expect(find.text(vi.devicesTitle), findsOneWidget);
    expect(brightness(), Brightness.dark);

    await tap(find.byTooltip(vi.appSettingsTitle));
    await tap(find.widgetWithText(RadioListTile<AppLanguage>, vi.appSettingsSystem));
    expect(find.text(l.appSettingsTitle), findsOneWidget);
    platform.platformBrightnessTestValue = Brightness.dark;
    await tap(find.text(l.appSettingsLight));
    expect(brightness(), Brightness.light);
    await tap(find.widgetWithText(RadioListTile<ThemeMode>, l.appSettingsSystem));
    expect(brightness(), Brightness.dark);
  });

  testWidgets('a failed save keeps the previous app settings and allows retrying', (tester) async {
    var failWrites = true;
    final preferences = FakeAppSettingsPreferences(shouldFailWrites: () => failWrites);
    await pumpApp(tester, appSettings: preferences);
    await tester.tap(find.byTooltip(l.appSettingsTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếng Việt'));
    await tester.pumpAndSettle();
    expect(find.text(l.appSettingsSaveFailed), findsOneWidget);
    expect(find.text(l.appSettingsTitle), findsOneWidget);

    failWrites = false;
    await tester.tap(find.text('Tiếng Việt'));
    await tester.pumpAndSettle();
    final vi = lookupAppLocalizations(const Locale('vi'));
    expect(find.text(vi.appSettingsTitle), findsOneWidget);
  });

  testWidgets('first start: no boards, no fake board in release builds', (tester) async {
    await pumpApp(tester);
    expect(find.text(l.devicesTitle), findsOneWidget);
    expect(find.text(l.noBoards), findsOneWidget);
    expect(find.text(l.fakeBoard), findsNothing);
  });

  testWidgets('developer builds offer the fake board over TCP', (tester) async {
    await pumpApp(tester, developer: true);
    expect(find.text(l.fakeBoard), findsOneWidget);
    expect(find.text('10.0.2.2'), findsOneWidget);
  });

  testWidgets('scan lists boards that are not known yet', (tester) async {
    final (scanner, _) = await pumpApp(
      tester,
      known: const [KnownBoard(endpoint: BleEndpoint('AA'), name: 'ePager-00AA', variant: 1)],
    );
    expect(find.text('ePager-00AA'), findsOneWidget);
    await tester.tap(find.text(l.scan));
    await tester.pump();
    expect(find.text(l.scanning), findsOneWidget);
    scanner.results
      ..add(const DiscoveredBoard(endpoint: BleEndpoint('AA'), name: 'ePager-00AA'))
      ..add(const DiscoveredBoard(endpoint: BleEndpoint('BB'), name: 'ePager-00BB', rssi: -60));
    await tester.pump();
    expect(find.text('ePager-00AA'), findsOneWidget, reason: 'known boards are not repeated');
    expect(find.text('ePager-00BB'), findsOneWidget);
    expect(find.text('-60 dBm'), findsOneWidget);
    await tester.tap(find.text(l.stopScan));
    await tester.pump();
  });

  testWidgets('denied Bluetooth permission is explained', (tester) async {
    final (scanner, _) = await pumpApp(tester);
    scanner.permitted = false;
    await tester.tap(find.text(l.scan));
    await tester.pump();
    expect(find.text(l.bluetoothPermissionDenied), findsOneWidget);
  });

  testWidgets('forget removes the board and its bond', (tester) async {
    final (scanner, store) = await pumpApp(
      tester,
      known: const [KnownBoard(endpoint: BleEndpoint('AA'), name: 'ePager-00AA')],
    );
    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.forget));
    await tester.pumpAndSettle();
    expect(find.text(l.forgetBoardTitle('ePager-00AA')), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, l.forget));
    await tester.pumpAndSettle();
    expect(find.text('ePager-00AA'), findsNothing);
    expect(store.boards, isEmpty);
    expect(scanner.unpaired, [const BleEndpoint('AA')]);
  });

  testWidgets('forgetting this phone unpairs the selected Android board after disconnect', (
    tester,
  ) async {
    const endpoint = BleEndpoint('12:34:56:78:90:AB');
    final board = MemoryBoard(
      capabilities: capabilitiesValue(features: Features.bonds),
      config: defaultConfig('paper'),
    );
    const channel = MethodChannel('one.tdpi.epager/notifications');
    final messenger = tester.binding.defaultBinaryMessenger;
    final removedAddresses = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'removeCompanionBond') {
        expect(board.isClosed, isTrue);
        final arguments = call.arguments as Map<Object?, Object?>;
        removedAddresses.add(arguments['deviceAddress'] as String);
        return true;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final (_, store) = await pumpApp(
      tester,
      known: const [KnownBoard(endpoint: endpoint, name: 'ePager-00AA')],
      connector: MemoryConnector(board),
    );
    await tester.tap(find.text('ePager-00AA'));
    await tester.pumpAndSettle();
    final pairedPhones = find.widgetWithText(Card, l.bondedCount);
    await tester.scrollUntilVisible(pairedPhones, 100);
    await tester.tap(pairedPhones);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l.forget));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, l.forget));
    await tester.pumpAndSettle();

    expect(removedAddresses, [endpoint.deviceId]);
    expect(store.boards, isEmpty);
    expect(find.text(l.bondThisForgotten), findsOneWidget);
    expect(find.text(l.bondRemoveInSettings), findsNothing);
  });

  testWidgets('rename stores a local nickname and clearing it restores the board name', (
    tester,
  ) async {
    final board = MemoryBoard(capabilities: capabilitiesValue(), config: defaultConfig('paper'));
    final (_, store) = await pumpApp(
      tester,
      known: const [KnownBoard(endpoint: BleEndpoint('AA'), name: 'ePager-00AA')],
      connector: MemoryConnector(board),
    );

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.rename));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kitchen');
    await tester.tap(find.widgetWithText(TextButton, l.save));
    await tester.pumpAndSettle();
    expect(find.text('Kitchen'), findsOneWidget);
    expect(store.boards.single.name, 'ePager-00AA');
    expect(store.boards.single.nickname, 'Kitchen');

    await tester.tap(find.text('Kitchen'));
    await tester.pumpAndSettle();
    expect(find.text('Kitchen'), findsOneWidget, reason: 'nickname is also the detail title');
    expect(store.boards.single.nickname, 'Kitchen', reason: 'Capabilities refresh preserves it');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<void>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.rename));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.widgetWithText(TextButton, l.save));
    await tester.pumpAndSettle();
    expect(find.text('ePager-TEST'), findsOneWidget);
    expect(store.boards.single.nickname, isNull);
  });

  testWidgets('leaving board details keeps the foreground connection for forwarding', (
    tester,
  ) async {
    final platform = FakeNotificationPlatform();
    final forwarder = NotificationForwarder(
      platform: platform,
      filters: MemoryForwardingFilterStore(),
    );
    addTearDown(platform.close);
    addTearDown(forwarder.dispose);
    final board = MemoryBoard(capabilities: capabilitiesValue(), config: defaultConfig('paper'));
    await pumpApp(
      tester,
      known: const [KnownBoard(endpoint: BleEndpoint('AA'), name: 'ePager-00AA')],
      connector: MemoryConnector(board),
      forwarder: forwarder,
    );

    await tester.tap(find.text('ePager-00AA'));
    await tester.pumpAndSettle();
    expect(find.text(l.phaseDisconnected), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(board.isClosed, isFalse);

    await forwarder.sendTestNotification();
    expect(board.notificationPosts, hasLength(1));
  });

  testWidgets('release builds offer demo boards; one opens with a banner and is not remembered', (
    tester,
  ) async {
    final (_, store) = await pumpApp(tester);
    final paper = find.byKey(const ValueKey('demo-board-${Variant.paper}'));
    await tester.scrollUntilVisible(paper, 200);
    expect(find.text(l.demoSectionTitle), findsOneWidget);
    expect(find.text(l.demoBoardLcd), findsOneWidget);

    await tester.tap(paper);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('demo-banner')), findsOneWidget);
    expect(find.text('ePager Demo Paper'), findsOneWidget);
    expect(find.text(l.phaseConnected), findsOneWidget);
    final received = find.byKey(const ValueKey('demo-received'));
    await tester.scrollUntilVisible(received, 150);
    expect(received, findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(store.boards, isEmpty);
    expect(find.text(l.knownBoards), findsNothing);
  });

  testWidgets('the LCD demo board shows its backlight settings, the Paper one does not have them', (
    tester,
  ) async {
    final demo = DemoBoards(connectDelay: Duration.zero);
    await pumpApp(tester, demo: demo);
    final lcd = find.byKey(const ValueKey('demo-board-${Variant.lcd}'));
    await tester.scrollUntilVisible(lcd, 200);
    await tester.drag(find.byType(ListView), const Offset(0, -300)); // out from under the button
    await tester.pumpAndSettle();
    await tester.tap(lcd);
    await tester.pumpAndSettle();
    expect(find.text('ePager Demo LCD'), findsOneWidget);

    await tester.tap(find.text(l.tabSettings));
    await tester.pumpAndSettle();
    final banner = find.byKey(const ValueKey('demo-banner'));
    final header = tester.getRect(find.byType(AppBar));
    expect(tester.getRect(find.byType(BackdropFilter).first), header);
    final start = tester.getRect(banner);
    expect(start.top, greaterThanOrEqualTo(header.bottom));
    final position = Scrollable.of(tester.element(banner)).position;
    position.jumpTo(40);
    await tester.pump();
    final travel = start.top - tester.getTopLeft(banner).dy;
    expect(travel, closeTo(20, 0.1));
    position.jumpTo(start.bottom - header.bottom + 20);
    await tester.pump();
    expect(tester.getBottomLeft(banner).dy, lessThanOrEqualTo(header.bottom));
    expect(tester.getRect(find.byType(AppBar)), header);
    position.jumpTo(0);
    await tester.pump();
    expect(tester.getRect(banner), start);

    await tester.scrollUntilVisible(find.text(l.keyBrightness), 200);
    expect(find.text(l.keyBrightness), findsOneWidget);
    expect(demo.of(Variant.lcd).config[ConfigKey.displayBrightness], isNotNull);
    expect(demo.of(Variant.paper).config.containsKey(ConfigKey.displayBrightness), isFalse);
  });
}
