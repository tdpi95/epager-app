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
import 'package:flutter/services.dart';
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
  Future<bool> Function()? removeLocalBond,
  List<Duration> reconnectDelays = const [],
}) async {
  final controller = BoardController(
    endpoint: endpoint,
    connector: MemoryConnector(board),
    iconUploader: iconUploader,
    clock: clock,
    phoneDeviceName: phoneDeviceName,
    onSelfForgotten: onSelfForgotten,
    removeLocalBond: removeLocalBond,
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
  testWidgets('the list scrolls behind both frosted bars with room for the end rows', (
    tester,
  ) async {
    await pumpDevice(tester, board: paper());
    await openTab(tester, l.tabSettings);
    final header = tester.getRect(find.byType(AppBar));
    final tabs = tester.getRect(find.byType(NavigationBar));
    final list = find.byKey(const ValueKey('settings-list'));
    final filters = find.byType(BackdropFilter);
    expect(filters, findsNWidgets(2));
    expect(tester.getRect(filters.first), header);
    expect(tester.getRect(filters.last), tabs);
    expect(tester.getRect(list).top, header.top);
    expect(tester.getRect(list).bottom, tabs.bottom);
    final padding = tester.widget<ListView>(list).padding!.resolve(TextDirection.ltr);
    expect(padding.top, greaterThanOrEqualTo(header.height));
    await tester.drag(list, const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text(l.resetSettings)).dy, lessThan(tabs.top));
    await unmount(tester);
  });

  Future<void> openWifiDialog(WidgetTester tester, {bool iOS = false}) async {
    await pumpDevice(
      tester,
      board: paper(features: Features.wifi),
      iOS: iOS,
    );
    final tile = find.widgetWithText(Card, l.wifiNetworks);
    await tester.scrollUntilVisible(tile, 100);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.wifiAdd));
    await tester.pumpAndSettle();
  }

  testWidgets('Wi-Fi scan is opt-in, handles errors and fills only the selected name', (
    tester,
  ) async {
    const channel = MethodChannel('one.tdpi.epager/notifications');
    var scans = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'scanWifi') return null;
      return switch (++scans) {
        1 => throw PlatformException(code: 'permission'),
        2 => throw PlatformException(code: 'location_off'),
        3 => throw PlatformException(code: 'wifi_off'),
        4 => throw PlatformException(code: 'unavailable'),
        5 => <String>[],
        6 => throw MissingPluginException(),
        _ => ['Cafe', 'Home'],
      };
    });
    await openWifiDialog(tester);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'Manual');
    expect(scans, 0);
    for (final message in [
      l.wifiScanPermission,
      l.wifiScanLocationOff,
      l.wifiScanWifiOff,
      l.wifiScanFailed,
      l.wifiScanEmpty,
      l.wifiScanMissing,
    ]) {
      await tester.tap(find.text(l.wifiScan));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.text('Manual'), findsOneWidget);
    }
    await tester.tap(find.text(l.wifiScan));
    await tester.pumpAndSettle();
    expect(find.text('Cafe'), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(tester.widget<EditableText>(find.byType(EditableText).last).controller.text, isEmpty);
    await tester.enterText(fields.last, 'password');
    await tester.tap(find.text(l.save));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('iOS keeps manual Wi-Fi entry without scan', (tester) async {
    await openWifiDialog(tester, iOS: true);
    expect(find.text(l.wifiScan), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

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
    await tester.scrollUntilVisible(wifiTile, 100);
    // Saved networks and paired phones share the top row.
    expect(tester.getTopLeft(wifiTile).dy, tester.getTopLeft(phonesTile).dy);
    expect(tester.getTopRight(wifiTile).dx, lessThan(tester.getTopLeft(phonesTile).dx));
    expect(find.byIcon(Icons.power), findsNothing, reason: 'external power shows on the battery');
    expect(find.byIcon(Icons.power_off_outlined), findsNothing);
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
        final fields = find.byType(TextFormField);
        expect(
          tester.getTopLeft(fields.last).dy,
          greaterThan(tester.getBottomLeft(fields.first).dy),
        );
        EditableText password() => tester.widget<EditableText>(find.byType(EditableText).last);
        expect(password().obscureText, isTrue);
        await tester.enterText(find.byType(TextFormField).last, 'ééé');
        await tester.tap(find.byTooltip(l.showPassword));
        await tester.pumpAndSettle();
        expect(password().obscureText, isFalse);
        expect(password().controller.text, 'ééé');
        await tester.tap(find.byTooltip(l.hidePassword));
        await tester.pumpAndSettle();
        expect(password().obscureText, isTrue);
        expect(password().controller.text, 'ééé');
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
    var localRemovalAttempts = 0;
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
      removeLocalBond: () async {
        localRemovalAttempts++;
        return false;
      },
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
    expect(localRemovalAttempts, 0);

    await tester.tap(find.byTooltip(l.forget).first);
    await tester.pumpAndSettle();
    expect(find.text(l.bondForgetThis), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, l.forget));
    await tester.pumpAndSettle();
    expect(board.isClosed, isTrue);
    expect(forgotten, isTrue);
    expect(localRemovalAttempts, 1);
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

  testWidgets('clock face: the settings row opens the face screen; tapping a face writes it', (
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
    expect(find.text(l.clockFaceClassic), findsOneWidget); // the face in use, as the subtitle
    await tester.tap(find.text(l.keyClockFace));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // the route animation
    await settle(tester);

    // Every face has a tile with its name and preview; Classic is the selected one.
    final faces = [('', l.clockFaceClassic), ('epager.big', 'Big'), ('epager.minimal', 'Minimal')];
    for (final (id, name) in faces) {
      final tile = find.byKey(ValueKey('clock-face-$id'));
      expect(find.descendant(of: tile, matching: find.text(name)), findsOneWidget);
      final image = tester.widget<Image>(find.descendant(of: tile, matching: find.byType(Image)));
      expect(
        (image.image as AssetImage).assetName,
        'assets/clock_faces/paper/${id.isEmpty ? 'classic' : id}.png',
      );
    }
    expect(_selectedFace(tester), l.clockFaceClassic);

    await _tapFace(tester, 'Minimal');
    expect(board.config[ConfigKey.uiClockFaceId], 'epager.minimal');
    expect(_selectedFace(tester), 'Minimal');
    expect(_sheet, findsOneWidget, reason: 'Minimal has options');
    await _closeOptions(tester);

    // Back in settings, the row shows the new face.
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.text('Minimal'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('clock face: a refused write keeps the face and says why', (tester) async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(builtinFaces: ['epager.big']),
      config: defaultConfig('paper'),
    );
    await pumpDevice(tester, board: board);
    await openTab(tester, l.tabSettings);
    await tester.tap(find.text(l.keyClockFace));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    board.conflictNext = true;
    await tester.tap(find.text('Big'));
    await settle(tester);
    expect(find.text(l.writeConflict), findsOneWidget);
    expect(board.config[ConfigKey.uiClockFaceId], '');
    expect(_selectedFace(tester), l.clockFaceClassic);
    expect(_sheet, findsNothing, reason: 'no options of a face not in use');
    await unmount(tester);
  });

  testWidgets('clock face options: tapping a face opens its options; each face keeps its own', (
    tester,
  ) async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(builtinFaces: ['epager.big', 'epager.minimal']),
      config: {...defaultConfig('paper'), ConfigKey.uiClockFaceId: 'epager.big'},
    );
    await pumpDevice(tester, board: board);
    await _openFaces(tester);

    final optionsPreview = find.byKey(const ValueKey('face-options-preview'));
    final bigTile = find.byKey(const ValueKey('clock-face-epager.big'));
    String preview(Finder of) =>
        (tester.widget<Image>(find.descendant(of: of, matching: find.byType(Image))).image
                as AssetImage)
            .assetName;
    SwitchListTile toggle(String name) =>
        tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, name));

    expect(_sheet, findsNothing);
    // Faces with options are marked.
    expect(find.descendant(of: bigTile, matching: find.byIcon(Icons.tune)), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('clock-face-')),
        matching: find.byIcon(Icons.tune),
      ),
      findsNothing,
    );

    // The face in use: tapping it opens its options.
    await _tapFace(tester, 'Big');
    expect(find.text(l.clockFaceOptionsTitle('Big')), findsOneWidget);
    expect(toggle('Weather').value, isTrue, reason: 'nothing stored: the default');
    expect(toggle('Date').value, isTrue);
    expect(find.text('Digits'), findsNothing, reason: 'Paper draws the digits in black');
    expect(preview(optionsPreview), 'assets/clock_faces/paper/epager.big.png');

    await tester.tap(find.widgetWithText(SwitchListTile, 'Date'));
    await settle(tester);
    expect(board.config[ConfigKey.uiClockFaceOpts], '0200');
    expect(toggle('Date').value, isFalse);
    // The previews of the face in use follow its options.
    expect(preview(optionsPreview), 'assets/clock_faces/paper/epager.big_1-1_2-0.png');
    await _closeOptions(tester);
    expect(preview(bigTile), 'assets/clock_faces/paper/epager.big_1-1_2-0.png');

    // Another face: used at once and its options open, none stored yet.
    await _tapFace(tester, 'Minimal');
    expect(board.config[ConfigKey.uiClockFaceId], 'epager.minimal');
    expect(board.config[ConfigKey.uiClockFaceOpts], '');
    expect(find.text(l.clockFaceOptionsTitle('Minimal')), findsOneWidget);
    expect(find.text('Light'), findsOneWidget); // Style, the default
    expect(toggle('Date').value, isTrue);
    await _closeOptions(tester);

    // Back to Big: the app re-reads the values the board loaded for it.
    await _tapFace(tester, 'Big');
    expect(board.config[ConfigKey.uiClockFaceOpts], '0200');
    expect(toggle('Date').value, isFalse);
    await _closeOptions(tester);

    // Classic has no options: it is used, no sheet opens.
    await _tapFace(tester, l.clockFaceClassic);
    expect(board.config[ConfigKey.uiClockFaceId], '');
    expect(_sheet, findsNothing);
    await unmount(tester);
  });

  testWidgets('clock face options: LCD colour swatches; a refused write is shown in the sheet', (
    tester,
  ) async {
    final base = lcd();
    final board = MemoryBoard(
      batteryPct: null,
      capabilities: capabilitiesValue(
        variant: Variant.lcd,
        displayType: DisplayType.lcdColor,
        width: 296,
        height: 240,
        builtinFaces: ['epager.big', 'epager.night'],
      ),
      config: {...base.config, ConfigKey.uiClockFaceId: 'epager.big'},
    );
    await pumpDevice(tester, board: board);
    await _openFaces(tester);
    await _tapFace(tester, 'Big');
    expect(find.text('Digits'), findsOneWidget);
    expect(find.text('Cyan'), findsOneWidget, reason: 'the default colour, named');
    await tester.tap(find.bySemanticsLabel('Amber'));
    await settle(tester);
    expect(board.config[ConfigKey.uiClockFaceOpts], '0301');
    expect(find.text('Amber'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Amber')),
      isSemantics(isSelected: true, isButton: true),
    );

    board.conflictNext = true;
    await tester.tap(find.bySemanticsLabel('Green'));
    await settle(tester);
    expect(board.config[ConfigKey.uiClockFaceOpts], '0301');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('face-options-sheet')),
        matching: find.text(l.writeConflict),
      ),
      findsOneWidget,
    );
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
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.text(vi.clockFaceClassic), findsOneWidget);
    expect(_selectedFace(tester), 'Số lớn');
    // No preview of a face this app does not know: a placeholder.
    expect(find.text('vendor.future'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('clock-face-vendor.future')),
        matching: find.byIcon(Icons.watch_outlined),
      ),
      findsOneWidget,
    );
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

  testWidgets('a pairing that did not finish: says how to pair again', (tester) async {
    final controller = BoardController(
      endpoint: const TcpEndpoint('memory', 1),
      connector: _PairingFailsConnector(),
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
    expect(find.text(l.connectPairingFailed), findsOneWidget);
    expect(find.text(l.reconnect), findsOneWidget);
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

class _PairingFailsConnector implements LinkConnector {
  @override
  Future<BoardLink> connect(BoardEndpoint endpoint) =>
      Future.error(const PairingFailedException('PairingException'));
}

class _DroppingConnector implements LinkConnector {
  @override
  Future<BoardLink> connect(BoardEndpoint endpoint) =>
      Future.error(const PairedPhoneDroppedException('PlatformException(deviceDisconnected)'));
}

/// Name of the face the clock face screen marks as selected.
String _selectedFace(WidgetTester tester) => tester
    .widgetList<Semantics>(
      find.ancestor(of: find.byType(InkWell), matching: find.byType(Semantics)),
    )
    .where((s) => s.properties.selected == true && s.properties.button == true)
    .single
    .properties
    .label!;

/// Opens the clock face screen from the Settings tab.
Future<void> _openFaces(WidgetTester tester) async {
  await openTab(tester, l.tabSettings);
  await tester.tap(find.text(l.keyClockFace));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1)); // the route animation
  await settle(tester);
}

/// Scrolls the clock face screen to the face card [name] and taps it.
final _sheet = find.byKey(const ValueKey('face-options-sheet'));

Future<void> _closeOptions(WidgetTester tester) async {
  Navigator.of(tester.element(_sheet)).pop();
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await settle(tester);
}

Future<void> _tapFace(WidgetTester tester, String name) async {
  final card = find.descendant(
    of: find.byKey(const ValueKey('clock-face-grid')),
    matching: find.bySemanticsLabel(name),
  );
  await tester.scrollUntilVisible(
    card,
    200,
    scrollable: find.descendant(
      of: find.byKey(const ValueKey('clock-face-grid')),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.ensureVisible(card); // built is not yet on screen
  await tester.pump();
  await tester.tap(card);
  await settle(tester);
  await tester.pump(const Duration(seconds: 1)); // the options sheet, if one opens
  await settle(tester);
}
