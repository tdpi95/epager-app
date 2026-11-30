// Dependencies of the UI, overridden with fakes in tests.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ble/ble_link.dart';
import 'ble/board_link.dart';
import 'features/apps/app_icons.dart';
import 'features/demo/demo_board.dart';
import 'features/devices/known_boards.dart';
import 'features/forwarding/notification_forwarder.dart';
import 'features/forwarding/notification_platform.dart';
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
