import 'package:epager_app/app_providers.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/apps/app_icons.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/features/devices/device_screen.dart';
import 'package:epager_app/features/forwarding/notification_platform.dart';
import 'package:epager_app/l10n/app_localizations.dart';
import 'package:epager_app/platform_features.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_icon_source.dart';
import '../support/fake_notification_platform.dart';
import '../support/memory_board.dart';

final l = lookupAppLocalizations(const Locale('en'));

Future<MemoryBoard> pumpDevice(
  WidgetTester tester, {
  required MemoryBoard board,
  bool iOS = false,
  Locale locale = const Locale('en'),
  AppIconUploader? iconUploader,
  DateTime Function()? clock,
  NotificationPlatform? notifications,
  BoardEndpoint endpoint = const TcpEndpoint('memory', 1),
  Future<String?> Function()? phoneDeviceName,
  Future<void> Function()? onSelfForgotten,
  List<Duration> reconnectDelays = const [],
}) async {
  final controller = BoardController(
    endpoint: endpoint,
    connector: MemoryConnector(board),
    iconUploader: iconUploader,
    clock: clock,
    phoneDeviceName: phoneDeviceName,
    onSelfForgotten: onSelfForgotten,
    reconnectDelays: reconnectDelays,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        platformFeaturesProvider.overrideWithValue(PlatformFeatures(isIOS: iOS)),
        if (notifications != null) notificationPlatformProvider.overrideWithValue(notifications),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: DeviceScreen(controller: controller, fallbackName: 'board'),
      ),
    ),
  );
  await settle(tester);
  return board;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1)); // tab animation
  await settle(tester);
}

/// Scrolls the settings list until [finder] is built.
Future<void> scrollTo(WidgetTester tester, Finder finder) => tester.scrollUntilVisible(
  finder,
  200,
  scrollable: find.descendant(
    of: find.byKey(const ValueKey('settings-list')),
    matching: find.byType(Scrollable),
  ),
);

/// Disposes the screen (and its controller) so no timers outlive the test.
Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await settle(tester);
}

MemoryBoard paper({String contract = contractVersion, int? features}) => MemoryBoard(
  capabilities: features == null
      ? capabilitiesValue(contract: contract)
      : capabilitiesValue(contract: contract, features: features),
  config: defaultConfig('paper', contract: contract),
);

MemoryBoard lcd() => MemoryBoard(
  batteryPct: null,
  capabilities: capabilitiesValue(
    variant: Variant.lcd,
    displayType: DisplayType.lcdColor,
    width: 240,
    height: 240,
    features: Features.androidNotifications | Features.ancs | Features.animation | Features.touch,
  ),
  config: defaultConfig('lcd'),
);

void main() {
  testWidgets('a long Wi-Fi name does not stretch the Status tile row', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final board = await pumpDevice(tester, board: paper(features: Features.wifi | Features.bonds));
    final wifi = find.widgetWithText(Card, l.wifiNetworks);
    final phones = find.widgetWithText(Card, l.bondedCount);
    await tester.scrollUntilVisible(wifi, 100);
    final height = tester.getSize(wifi).height;
    final phonesHeight = tester.getSize(phones).height;
    const ssid = 'NPHome_2G-Network-For-Long-Names';
    board.emit(
      BoardChar.status,
      Message(
        MsgType.deviceStatus,
        fields: {
          'wifi_ssid': ssid,
          'wifi_state': WifiState.connected,
          'bonded_count': 2,
          'external_power': ExternalPower.no,
        },
      ),
    );
    await settle(tester);
    expect(tester.getSize(wifi).height, height);
    expect(tester.getSize(phones).height, phonesHeight);
    expect(tester.widget<Text>(find.text(ssid)).overflow, TextOverflow.ellipsis);

    await tester.ensureVisible(wifi);
    await tester.tap(wifi);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(ssid)).maxLines, isNull);
  });

  testWidgets('Wi-Fi screen validates UTF-8 input, shows result and refreshes saved networks', (
    tester,
  ) async {
    final board = await pumpDevice(
      tester,
      board: paper(features: Features.wifi | Features.bonds | Features.ota),
    );
    await openTab(tester, l.tabSettings);
    expect(find.text(l.wifiNetworks), findsNothing);
    expect(find.text(l.bondedCount), findsNothing);
    await openTab(tester, l.tabStatus);
    final wifiTile = find.widgetWithText(Card, l.wifiNetworks);
    final phonesTile = find.widgetWithText(Card, l.bondedCount);
    final powerTile = find.widgetWithText(Card, l.externalPower);
    await tester.scrollUntilVisible(wifiTile, 100);
    // Saved networks and paired phones share the top row; power starts the next one.
    expect(tester.getTopLeft(wifiTile).dy, tester.getTopLeft(phonesTile).dy);
    expect(tester.getTopRight(wifiTile).dx, lessThan(tester.getTopLeft(phonesTile).dx));
    expect(tester.getTopLeft(powerTile).dy, greaterThan(tester.getBottomLeft(wifiTile).dy));
    expect(tester.getTopLeft(powerTile).dx, tester.getTopLeft(wifiTile).dx);
    expect(find.byIcon(Icons.system_update), findsNothing, reason: 'no firmware update tile');
    expect(find.descendant(of: wifiTile, matching: find.text(l.wifiUnconfigured)), findsOneWidget);
    await tester.tap(wifiTile);
    await tester.pumpAndSettle();
    expect(find.text(l.wifiEmpty), findsOneWidget);
    for (final name in ['Office', 'Home', 'Cafe']) {
      await tester.tap(find.text(l.wifiAdd));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, name);
      if (name == 'Office') {
        await tester.enterText(find.byType(TextFormField).last, 'ééé');
        await tester.tap(find.text(l.save));
        await tester.pumpAndSettle();
        expect(find.text(l.wifiInvalidPassword(63)), findsOneWidget);
        await tester.enterText(find.byType(TextFormField).last, 'éééé');
      }
      await tester.tap(find.text(l.save));
      await tester.pumpAndSettle();
    }
    expect(find.text(l.wifiReplacement('Office')), findsOneWidget);
    board.emit(
      BoardChar.status,
      Message(
        MsgType.deviceStatus,
        fields: {'wifi_state': WifiState.authFailed, 'wifi_ssid': 'Cafe'},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(l.wifiAuthFailed), findsOneWidget);
    await tester.tap(find.byTooltip(l.forget).last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, l.forget));
    await tester.pumpAndSettle();
    expect(find.text('Office'), findsNothing);
    await tester.tap(find.text(l.wifiForgetAll));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, l.forget));
    await tester.pumpAndSettle();
    expect(find.text(l.wifiEmpty), findsOneWidget);
  });

  testWidgets('older Wi-Fi firmware stays configurable and hides the two list screens', (
    tester,
  ) async {
    final board = await pumpDevice(
      tester,
      board: paper(contract: '0.18.0', features: Features.wifi),
    );
    board.emit(BoardChar.status, Message(MsgType.deviceStatus, fields: {'bonded_count': 1}));
    await settle(tester);
    expect(find.text(l.wifiNetworks), findsNothing);
    final phonesTile = find.widgetWithText(Card, l.bondedCount);
    expect(phonesTile, findsOneWidget);
    expect(find.descendant(of: phonesTile, matching: find.byType(InkWell)), findsNothing);
    expect(board.received, contains(MsgType.configGet));
    expect(board.received, isNot(contains(MsgType.wifiList)));
    expect(board.received, isNot(contains(MsgType.bondSetName)));
  });

  testWidgets('paired phones names this phone, retries a busy list and confirms each forget', (
    tester,
  ) async {
    var forgotten = false;
    final board = await pumpDevice(
      tester,
      board: MemoryBoard(
        capabilities: capabilitiesValue(features: Features.bonds),
        config: defaultConfig('paper'),
        otherPhones: {2: 'Spare', 3: null},
      )..nextBondStatus = StatusCode.busy,
      endpoint: const BleEndpoint('board'),
      phoneDeviceName: () async => '${'á' * 15}😀',
      onSelfForgotten: () async => forgotten = true,
      reconnectDelays: const [Duration(milliseconds: 10)],
    );
    expect(board.received.where((type) => type == MsgType.bondSetName), hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(board.received.where((type) => type == MsgType.bondSetName), hasLength(2));
    final pairedPhones = find.widgetWithText(Card, l.bondedCount);
    await tester.scrollUntilVisible(pairedPhones, 100);
    expect(find.descendant(of: pairedPhones, matching: find.text('3')), findsOneWidget);
    board.nextBondStatus = StatusCode.busy;
    await tester.tap(pairedPhones);
    await tester.pumpAndSettle();
    expect(find.text(l.boardManagementBusy), findsOneWidget);
    await tester.tap(find.byTooltip(l.boardManagementRefresh));
    await tester.pumpAndSettle();
    expect(find.text('á' * 15), findsOneWidget);
    expect(find.text(l.bondThisPhone), findsOneWidget);
    expect(find.text(l.bondPhoneNumber(3)), findsOneWidget);
    await tester.tap(find.byTooltip(l.forget).at(1));
    await tester.pumpAndSettle();
    expect(find.text(l.bondForgetOther('Spare')), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, l.forget));
    await tester.pumpAndSettle();
    expect(find.text('Spare'), findsNothing);
    expect(board.isClosed, isFalse);

    await tester.tap(find.byTooltip(l.forget).first);
    await tester.pumpAndSettle();
    expect(find.text(l.bondForgetThis), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, l.forget));
    await tester.pumpAndSettle();
    expect(board.isClosed, isTrue);
    expect(forgotten, isTrue);
    expect(find.text(l.bondRemoveInSettings), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(board.received.where((type) => type == MsgType.bondSetName), hasLength(2));
    await unmount(tester);
  });

  testWidgets('Paper on Android: status, every settings section, no banner', (tester) async {
    await pumpDevice(tester, board: paper());
    expect(find.text('ePager-TEST'), findsOneWidget);
    expect(find.byKey(const ValueKey('compat-banner')), findsNothing);
    expect(find.text(l.notifAndroidTitle), findsOneWidget);
    expect(find.text(l.notifIosBody), findsNothing);
    expect(find.text(l.variantPaper), findsOneWidget);
    expect(find.text('80 %'), findsOneWidget);

    await openTab(tester, l.tabSettings);
    for (final text in [
      l.sectionNotifications,
      l.keyDefaultAppPolicy,
      l.keyCategoryMask,
      l.keyMinPriority,
      l.keyShowSilent,
      l.keyShowBody,
      l.sectionQuietHours,
      l.keyQuietEnabled,
      l.sectionDisplay,
      l.keyOrientation,
      l.keyFullRefreshEvery,
      l.sectionGeneral,
      l.keyLanguage,
      l.keyClock24h,
      l.keyTempUnit,
    ]) {
      await scrollTo(tester, find.text(text));
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await unmount(tester);
  });

  testWidgets('iOS: the board gets notifications from iOS, nothing claims forwarding', (
    tester,
  ) async {
    await pumpDevice(tester, board: paper(), iOS: true);
    expect(find.text(l.notifIosTitle), findsOneWidget);
    expect(find.text(l.notifIosBody), findsOneWidget);
    expect(find.text(l.notifAndroidTitle), findsNothing);
    expect(find.text(l.notifAndroidNotSetUp), findsNothing);
    await unmount(tester);
  });

  testWidgets('Android: the notification card follows the phone forwarding setup, hidden once on', (
    tester,
  ) async {
    AndroidOnboardingState setup({required bool access, required bool service}) =>
        AndroidOnboardingState(
          notificationAccess: access,
          postNotifications: true,
          companionAssociated: true,
          ignoringBatteryOptimizations: false,
          serviceEnabled: service,
        );
    final notifications = FakeNotificationPlatform();
    await pumpDevice(tester, board: paper(), notifications: notifications);
    expect(find.text(l.notifAndroidNotSetUp), findsOneWidget);
    expect(find.text(l.forwardingSetUp), findsOneWidget);

    // Access granted in system settings, then back to the app.
    notifications.state = setup(access: true, service: false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text(l.notifAndroidNotSetUp), findsNothing);
    expect(find.text(l.notifAndroidAccessOnly), findsOneWidget);

    notifications.state = setup(access: true, service: true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.byKey(const ValueKey('notification-source')), findsNothing);
    expect(find.text(l.notifAndroidTitle), findsNothing);
    await unmount(tester);
  });

  testWidgets('synthetic LCD: LCD, no Paper-only or climate settings', (tester) async {
    await pumpDevice(tester, board: lcd());
    expect(find.text(l.variantLcd), findsOneWidget);
    expect(find.text(l.displayDesc(240, 240, l.displayLcd)), findsOneWidget);
    expect(find.text(l.battery), findsNothing, reason: 'no battery feature, no reading');
    await openTab(tester, l.tabSettings);
    // The list is lazy and LCD has more keys than fit on screen: scroll to the one we check.
    await scrollTo(tester, find.text(l.keyClock24h));
    expect(find.text(l.keyClock24h), findsOneWidget);
    await scrollTo(tester, find.text(l.resetSettings));
    expect(find.text(l.keyFullRefreshEvery), findsNothing);
    expect(find.text(l.keyTempUnit), findsNothing);
    await unmount(tester);
  });

  testWidgets('LCD backlight: named settings; a slider and an idle-time menu write to the board', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600); // the whole Display section on screen
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final board = await pumpDevice(tester, board: lcd());
    await openTab(tester, l.tabSettings);
    await scrollTo(tester, find.text(l.keyIdleOff));
    expect(find.text(l.keyBrightness), findsOneWidget);
    expect(find.text(l.keyIdleDim), findsOneWidget);
    expect(find.text('display.brightness'), findsNothing);
    expect(find.text(l.sectionOther), findsNothing);

    await scrollTo(tester, find.byType(Slider));
    await tester.ensureVisible(find.byType(Slider));
    await settle(tester);
    await tester.drag(find.byType(Slider), const Offset(-2000, 0));
    await settle(tester);
    expect(board.config[ConfigKey.displayBrightness], 0);
    expect(find.text(l.off), findsOneWidget);

    await scrollTo(tester, find.text(l.keyIdleOff));

    final idleOff = find.byKey(const ValueKey('setting-${ConfigKey.displayIdleOffS}'));
    await tester.tap(find.descendant(of: idleOff, matching: find.text(l.minutesShort(1))));
    await settle(tester);
    await tester.tap(find.text(l.minutesShort(5)).last);
    await tester.pump(const Duration(seconds: 1)); // the menu fades out
    await settle(tester);
    expect(board.config[ConfigKey.displayIdleOffS], 300);
    await unmount(tester);
  });

  testWidgets('a board without notification features hides those sections', (tester) async {
    await pumpDevice(tester, board: paper(features: Features.buttons));
    expect(find.byKey(const ValueKey('notification-source')), findsOneWidget);
    expect(find.text(l.notifUnsupported), findsOneWidget);
    await openTab(tester, l.tabSettings);
    expect(find.text(l.sectionNotifications), findsNothing);
    expect(find.text(l.sectionQuietHours), findsNothing);
    expect(find.text(l.sectionDisplay), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('older minor: keys the board does not have are not shown', (tester) async {
    await pumpDevice(tester, board: paper(contract: '0.5.0'));
    expect(find.byKey(const ValueKey('compat-banner')), findsNothing);
    await openTab(tester, l.tabSettings);
    await scrollTo(tester, find.text(l.resetSettings));
    expect(find.text(l.keyLanguage), findsOneWidget);
    expect(find.text(l.keyClock24h), findsNothing);
    expect(find.text(l.keyTempUnit), findsNothing);
    await unmount(tester);
  });

  testWidgets('newer minor: works, with an info banner', (tester) async {
    await pumpDevice(tester, board: paper(contract: nextMinor()));
    expect(find.text(l.compatBoardNewer), findsOneWidget);
    await openTab(tester, l.tabSettings);
    expect(
      tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, l.keyShowBody)).onChanged,
      isNotNull,
    );
    await unmount(tester);
  });

  testWidgets('different major: "update app" banner, nothing written', (tester) async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(contract: '1.0.0', ver: 1),
      config: defaultConfig('paper'),
    );
    await pumpDevice(tester, board: board);
    expect(find.text(l.compatUpdateApp('1.0.0')), findsOneWidget);
    expect(find.byKey(const ValueKey('notification-source')), findsNothing);
    await openTab(tester, l.tabSettings);
    expect(find.text(l.notConnectedHint), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(board.received, isEmpty, reason: 'no request at all, not even TIME_SYNC');
    await unmount(tester);
  });

  testWidgets('"update firmware" banner', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: CompatibilityBanner(
            compatibility: Compatibility(CompatibilityStatus.updateFirmware, boardVersion: '0.2.0'),
          ),
        ),
      ),
    );
    expect(find.text(l.compatUpdateFirmware('0.2.0')), findsOneWidget);
  });

  testWidgets('toggling a setting writes it; a conflict reloads and tells the user', (
    tester,
  ) async {
    final board = await pumpDevice(tester, board: paper());
    await openTab(tester, l.tabSettings);
    await tester.tap(find.widgetWithText(SwitchListTile, l.keyShowBody));
    await settle(tester);
    expect(board.config[ConfigKey.displayShowBody], isFalse);
    expect(
      tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, l.keyShowBody)).value,
      isFalse,
    );

    board.conflictNext = true;
    await tester.tap(find.widgetWithText(SwitchListTile, l.keyShowBody));
    await settle(tester);
    expect(find.text(l.writeConflict), findsOneWidget);
    expect(board.config[ConfigKey.displayShowBody], isFalse);
    await unmount(tester);
  });

  testWidgets('clock face: built-in faces by name; choosing one writes ui.clock_face_id', (
    tester,
  ) async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(builtinFaces: ['epager.big', 'epager.minimal']),
      config: defaultConfig('paper'),
    );
    await pumpDevice(tester, board: board);
    await openTab(tester, l.tabSettings);
    expect(find.text(l.sectionClockFace), findsOneWidget);
    expect(find.text(l.keyClockFace), findsOneWidget);
    await tester.tap(find.text(l.clockFaceClassic));
    await settle(tester);
    expect(find.text('Big'), findsOneWidget);
    await tester.tap(find.text('Minimal'));
    await tester.pump(const Duration(seconds: 1)); // the menu fades out
    await settle(tester);
    expect(board.config[ConfigKey.uiClockFaceId], 'epager.minimal');
    expect(find.text('Minimal'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('clock face: no selector on a board without clock faces', (tester) async {
    await pumpDevice(tester, board: paper());
    await openTab(tester, l.tabSettings);
    expect(find.text(l.keyClockFace), findsNothing);
    await unmount(tester);
  });

  testWidgets('clock face: Vietnamese names; an unknown face shows its id', (tester) async {
    final vi = lookupAppLocalizations(const Locale('vi'));
    final board = MemoryBoard(
      capabilities: capabilitiesValue(builtinFaces: ['epager.big', 'vendor.future']),
      config: {...defaultConfig('paper'), ConfigKey.uiClockFaceId: 'epager.big'},
    );
    await pumpDevice(tester, board: board, locale: const Locale('vi'));
    await openTab(tester, vi.tabSettings);
    await tester.tap(find.text('Số lớn'));
    await settle(tester);
    expect(find.text(vi.clockFaceClassic), findsOneWidget);
    expect(find.text('vendor.future'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('quiet hours with Bluetooth off: a dropped link is not an error', (tester) async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(),
      config: {...defaultConfig('paper'), ConfigKey.quietEnabled: true}, // 22:00-07:00, radio off
    );
    await pumpDevice(tester, board: board, clock: () => DateTime.utc(2026, 11, 16, 23));
    await board.close();
    await settle(tester);
    expect(find.byKey(const ValueKey('quiet-radio-off')), findsOneWidget);
    expect(find.text(l.quietRadioOffNote('7:00 AM')), findsOneWidget);
    expect(find.text(l.phaseDisconnected), findsNothing);
    await unmount(tester);
  });

  testWidgets('apps tab: policy change goes to the board', (tester) async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(),
      config: defaultConfig('paper'),
      apps: [
        {
          'app_id': 'com.example.chat',
          'name': 'Chat',
          'policy': AppPolicy.default_,
          'source': NotifSource.android,
        },
      ],
    );
    await pumpDevice(tester, board: board);
    await openTab(tester, l.tabApps);
    expect(find.text('Chat'), findsOneWidget);
    await tester.tap(find.text(l.appPolicyDefault));
    await settle(tester);
    await tester.tap(find.text(l.appPolicyBlock).last);
    await settle(tester);
    expect(board.apps.single['policy'], AppPolicy.block);
    await unmount(tester);
  });

  testWidgets('apps tab: icons are uploaded and marked; apps without an image stay unmarked', (
    tester,
  ) async {
    Map<String, Object> app(String id, String name) => {
      'app_id': id,
      'name': name,
      'policy': AppPolicy.default_,
      'source': NotifSource.android,
    };
    final board = MemoryBoard(
      capabilities: capabilitiesValue(),
      config: defaultConfig('paper'),
      apps: [app('com.example.chat', 'Chat'), app('com.example.plain', 'Plain')],
    );
    final source = FakeAppIconSource({'com.example.chat': disc(48)});
    await pumpDevice(tester, board: board, iconUploader: SourceAppIconUploader(source));
    await openTab(tester, l.tabApps);

    expect(board.assets.keys, ['${AssetType.appIcon}/${appIconId('com.example.chat')}']);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    expect(find.byIcon(Icons.hide_image_outlined), findsOneWidget);
    expect(tester.widget<Icon>(find.byIcon(Icons.image_outlined)).semanticLabel, l.appIconOnBoard);
    await unmount(tester);
  });

  testWidgets('apps tab: no icon marks without an uploader (iOS)', (tester) async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(),
      config: defaultConfig('paper'),
      apps: [
        {'app_id': 'com.example.chat', 'name': 'Chat', 'policy': AppPolicy.default_},
      ],
    );
    await pumpDevice(tester, board: board);
    await openTab(tester, l.tabApps);
    expect(find.byIcon(Icons.image_outlined), findsNothing);
    expect(find.byIcon(Icons.hide_image_outlined), findsNothing);
    await unmount(tester);
  });

  testWidgets('Vietnamese UI', (tester) async {
    await pumpDevice(tester, board: paper(), locale: const Locale('vi'));
    final vi = lookupAppLocalizations(const Locale('vi'));
    expect(find.text(vi.tabSettings), findsOneWidget);
    expect(find.text(vi.notifAndroidTitle), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a paired phone the board hangs up on: says to close pairing mode', (tester) async {
    final controller = BoardController(
      endpoint: const TcpEndpoint('memory', 1),
      connector: _DroppingConnector(),
      reconnectDelays: const [],
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DeviceScreen(controller: controller, fallbackName: 'board'),
        ),
      ),
    );
    await settle(tester);
    expect(find.text(l.connectPairedPhoneDropped), findsOneWidget);
    expect(find.textContaining('PlatformException'), findsNothing);
    await unmount(tester);
  });
}

class _DroppingConnector implements LinkConnector {
  @override
  Future<BoardLink> connect(BoardEndpoint endpoint) =>
      Future.error(const PairedPhoneDroppedException('PlatformException(deviceDisconnected)'));
}
