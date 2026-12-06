// The firmware update screen: entry points, versions, offers and refusals, failure messages,
// leaving during an update, developer mode visibility.
import 'package:epager_app/app_providers.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/features/devices/device_screen.dart';
import 'package:epager_app/features/ota/firmware_image.dart';
import 'package:epager_app/features/ota/firmware_source.dart';
import 'package:epager_app/features/ota/ota_controller.dart';
import 'package:epager_app/features/ota/ota_screen.dart';
import 'package:epager_app/features/ota/phone_battery.dart';
import 'package:epager_app/l10n/app_localizations.dart';
import 'package:epager_app/platform_features.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_ota.dart';
import '../support/firmware_images.dart';
import '../support/memory_board.dart';

final l = lookupAppLocalizations(const Locale('en'));

void main() {
  late FakeSource source;
  late FakeBattery battery;
  late List<Uri> opened;
  late bool browserAvailable;

  setUp(() {
    source = FakeSource(buildFirmwareImage(payload: 2000));
    battery = FakeBattery();
    opened = [];
    browserAvailable = true;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpDevice(
    WidgetTester tester,
    MemoryBoard board, {
    bool developer = false,
    Locale locale = const Locale('en'),
  }) async {
    final controller = BoardController(
      endpoint: const TcpEndpoint('memory', 1),
      connector: MemoryConnector(board),
      reconnectDelays: const [],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          platformFeaturesProvider.overrideWithValue(PlatformFeatures(isIOS: false)),
          developerFeaturesProvider.overrideWithValue(developer),
          firmwareSourceProvider.overrideWithValue(source),
          phoneBatteryProvider.overrideWithValue(battery),
          linkOpenerProvider.overrideWithValue((link) async {
            opened.add(link);
            return browserAvailable;
          }),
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
  }

  MemoryBoard paper({int? features, String contract = contractVersion, int? ver}) => MemoryBoard(
    capabilities: features == null
        ? capabilitiesValue(contract: contract, ver: ver)
        : capabilitiesValue(features: features, contract: contract, ver: ver),
    config: defaultConfig('paper'),
  );

  Future<void> openOta(WidgetTester tester) async {
    final row = find.byKey(const ValueKey('status-firmware'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // route animation
    await settle(tester);
  }

  testWidgets('the firmware row opens the screen: versions and the offer', (tester) async {
    await pumpDevice(tester, paper());
    await openOta(tester);
    expect(find.text(l.otaTitle), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('ota-installed'))).data, '0.1.0');
    expect(tester.widget<Text>(find.byKey(const ValueKey('ota-available'))).data, '0.5.0');
    expect(
      find.text(l.otaUpdateAvailable('0.5.0', formatBytes(source.image.length))),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('ota-install')), findsOneWidget);
    expect(find.text(l.otaReleaseNotes), findsOneWidget);
    expect(find.byKey(const ValueKey('ota-developer')), findsNothing);
  });

  testWidgets('release notes open in the browser', (tester) async {
    await pumpDevice(tester, paper());
    await openOta(tester);
    await tester.tap(find.byKey(const ValueKey('ota-notes-open')));
    await settle(tester);
    expect(opened, [Uri.parse('https://example.com/notes')]);
    expect(find.text(l.otaNoBrowser), findsNothing);

    browserAvailable = false;
    await tester.tap(find.text(l.otaReleaseNotes));
    await settle(tester);
    expect(opened, hasLength(2));
    expect(find.text(l.otaNoBrowser), findsOneWidget);
  });

  testWidgets('no update: the reason, and a way to check again', (tester) async {
    source.version = '0.1.0';
    await pumpDevice(tester, paper());
    await openOta(tester);
    expect(find.text(l.otaNoUpdateNotNewer), findsOneWidget);
    expect(find.text(l.otaCheckAgain), findsOneWidget);
    expect(find.byKey(const ValueKey('ota-install')), findsNothing);
  });

  testWidgets('a board refusal is explained', (tester) async {
    final board = paper()..failBeginWith = StatusCode.versionRejected;
    await pumpDevice(tester, board);
    await openOta(tester);
    await tester.tap(find.byKey(const ValueKey('ota-install')));
    await settle(tester);
    expect(find.text(l.otaFailVersionRejected), findsOneWidget);
    expect(find.byKey(const ValueKey('ota-retry')), findsOneWidget);
  });

  testWidgets('a low phone battery is explained before anything is sent', (tester) async {
    battery.reading = const PhoneBatteryReading(level: 12);
    final board = paper();
    await pumpDevice(tester, board);
    await openOta(tester);
    await tester.tap(find.byKey(const ValueKey('ota-install')));
    await settle(tester);
    expect(find.text(l.otaFailPhoneBattery(12, phoneBatteryMinimumPct)), findsOneWidget);
    expect(board.begins, 0);
  });

  testWidgets('LOW_BATTERY at finish: retry offered, and leaving is blocked', (tester) async {
    final board = paper()..failFinishWith = StatusCode.lowBattery;
    await pumpDevice(tester, board);
    await openOta(tester);
    await tester.tap(find.byKey(const ValueKey('ota-install')));
    await settle(tester);
    expect(find.text(l.otaLowBatteryAtFinish), findsOneWidget);
    expect(find.byKey(const ValueKey('ota-retry')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text(l.otaTitle), findsOneWidget, reason: 'still on the OTA screen');
    expect(find.text(l.otaLeaveBlocked), findsOneWidget);

    await tester.tap(find.text(l.otaCancel));
    await settle(tester);
    expect(board.aborts, 1);
    expect(find.byKey(const ValueKey('ota-install')), findsOneWidget);
  });

  testWidgets('no entry on a board without the ota feature', (tester) async {
    await pumpDevice(tester, paper(features: Features.ancs | Features.battery));
    final row = find.byKey(const ValueKey('status-firmware'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    final tile = find.descendant(of: row, matching: find.byType(ListTile));
    expect(tester.widget<ListTile>(tile).onTap, isNull);
    expect(find.descendant(of: row, matching: find.byIcon(Icons.chevron_right)), findsNothing);
  });

  testWidgets('the compatibility banner offers the update only when the firmware is older', (
    tester,
  ) async {
    var opened = 0;
    Future<void> banner(CompatibilityStatus status) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CompatibilityBanner(
            compatibility: Compatibility(status, boardVersion: '0.1.0'),
            onUpdateFirmware: () => opened++,
          ),
        ),
      ),
    );
    await banner(CompatibilityStatus.updateFirmware);
    await tester.tap(find.text(l.otaUpdateFirmwareAction));
    expect(opened, 1);
    await banner(CompatibilityStatus.updateApp);
    expect(find.text(l.otaUpdateFirmwareAction), findsNothing);
  });

  testWidgets('developer mode is offered in developer builds only, off by default', (tester) async {
    await pumpDevice(tester, paper(), developer: true);
    await openOta(tester);
    final toggle = find.byKey(const ValueKey('ota-developer'));
    await tester.scrollUntilVisible(toggle, 200, scrollable: find.byType(Scrollable).last);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    expect(find.text(l.otaPickFile), findsNothing);
    await tester.tap(toggle);
    await settle(tester);
    expect(find.text(l.otaPickFile), findsOneWidget);
    expect(source.fetches.last, isTrue, reason: 'pre-releases are fetched in developer mode');
  });

  testWidgets('Vietnamese strings', (tester) async {
    final vi = lookupAppLocalizations(const Locale('vi'));
    await pumpDevice(tester, paper(), locale: const Locale('vi'));
    final row = find.byKey(const ValueKey('status-firmware'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(find.text(vi.otaTitle), findsOneWidget);
    expect(find.text(vi.otaInstall), findsOneWidget);
  });

  group('failure messages', () {
    test('each board status the contract names for firmware has its own message', () {
      final statuses = {
        StatusCode.versionRejected: l.otaFailVersionRejected,
        StatusCode.lowBattery: l.otaFailLowBattery,
        StatusCode.signatureInvalid: l.otaFailSignature,
        StatusCode.imageInvalid: l.otaFailImage,
        StatusCode.tooLarge: l.otaFailTooLarge,
        StatusCode.busy: l.otaFailBusy,
        StatusCode.unsupported: l.otaFailUnsupported,
        StatusCode.crcMismatch: l.otaFailChecksum,
        StatusCode.hashMismatch: l.otaFailChecksum,
      };
      statuses.forEach((status, text) {
        expect(failureText(l, OtaBoardRefused(status)), text, reason: statusNames[status]);
      });
      expect(failureText(l, const OtaBoardRefused(0xEE)), l.otaFailBoard('status 238'));
    });

    test('download, image, phone and reconnect problems', () {
      expect(
        failureText(l, const OtaFetchFailed(FirmwareFetchProblem.hashMismatch)),
        l.otaFailDownloadCorrupt,
      );
      expect(failureText(l, const OtaFetchFailed(FirmwareFetchProblem.network)), l.otaFailNetwork);
      expect(failureText(l, const OtaImageRejected(FirmwareImageKind.unsigned)), l.otaFailUnsigned);
      expect(failureText(l, const OtaImageRejected(FirmwareImageKind.invalid)), l.otaFailNotImage);
      expect(failureText(l, const OtaBoardLost()), l.otaFailBoardLost);
      expect(failureText(l, const OtaNoVersion()), l.otaFailNoVersion);
    });
  });
}
