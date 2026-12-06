// Dependencies of the UI, overridden with fakes in tests.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'ble/ble_link.dart';
import 'ble/board_link.dart';
import 'features/apps/app_icons.dart';
import 'features/demo/demo_board.dart';
import 'features/devices/known_boards.dart';
import 'features/forwarding/notification_forwarder.dart';
import 'features/forwarding/notification_platform.dart';
import 'features/ota/firmware_source.dart';
import 'features/ota/phone_battery.dart';
import 'platform_features.dart';

final platformFeaturesProvider = Provider<PlatformFeatures>((_) => PlatformFeatures.current());

/// The fake board over TCP is offered in debug builds only.
final developerFeaturesProvider = Provider<bool>((_) => kDebugMode);

/// Simulated boards for people without one (and for store review); in every build.
final demoBoardsProvider = Provider<DemoBoards>((_) => DemoBoards());

final linkConnectorProvider = Provider<LinkConnector>(
  (ref) => DefaultLinkConnector(
    allowTcp: ref.watch(developerFeaturesProvider),
    demo: ref.watch(demoBoardsProvider).connect,
  ),
);

final boardScannerProvider = Provider<BoardScanner>((_) => BleScanner());

final knownBoardsProvider = Provider<KnownBoards>((ref) {
  final boards = KnownBoards(PrefsKnownBoardStore());
  ref.onDispose(boards.dispose);
  return boards;
});

/// Uploads app icons on APP_SEEN and after connecting. Null where the phone cannot supply the
/// images (iOS: the curated bundle-ID icon pack is not built yet).
final appIconUploaderProvider = Provider<AppIconUploader?>(
  (ref) => ref.watch(platformFeaturesProvider).canExtractAppIcons
      ? const SourceAppIconUploader(MethodChannelAppIconSource())
      : null,
);

final notificationPlatformProvider = Provider<NotificationPlatform>(
  (_) => const MethodChannelNotificationPlatform(),
);

final forwardingFilterStoreProvider = Provider<ForwardingFilterStore>(
  (_) => PrefsForwardingFilterStore(),
);

final notificationForwarderProvider = Provider<NotificationForwarder>((ref) {
  final forwarder = NotificationForwarder(
    platform: ref.watch(notificationPlatformProvider),
    filters: ref.watch(forwardingFilterStoreProvider),
  );
  ref.onDispose(forwarder.dispose);
  return forwarder;
});

/// Firmware releases (GitHub, on demand, no user data).
final firmwareSourceProvider = Provider<FirmwareSource>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return GithubFirmwareSource(client);
});

final phoneBatteryProvider = Provider<PhoneBattery>((_) => PluginPhoneBattery());

/// Opens a web link in the phone's browser; false when nothing could open it.
typedef LinkOpener = Future<bool> Function(Uri link);

final linkOpenerProvider = Provider<LinkOpener>(
  (_) =>
      (link) => launchUrl(link, mode: LaunchMode.externalApplication),
);

/// OTA developer mode: explicit, for this app session only (never stored), and offered only where
/// [developerFeaturesProvider] is on (debug builds).
final otaDeveloperModeProvider = NotifierProvider<OtaDeveloperMode, bool>(OtaDeveloperMode.new);

class OtaDeveloperMode extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) => state = on && ref.read(developerFeaturesProvider);
}
