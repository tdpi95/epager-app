// The one place for platform differences (AGENTS.md). Dart code elsewhere stays platform-neutral.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class PlatformFeatures {
  const PlatformFeatures({required this.isIOS});

  factory PlatformFeatures.current() =>
      PlatformFeatures(isIOS: defaultTargetPlatform == TargetPlatform.iOS);

  final bool isIOS;

  /// Android forwards phone notifications to the board (NOTIF_POST). iOS never does: the board
  /// reads notifications from iOS itself over ANCS, and the iOS app must never claim otherwise.
  bool get canForwardNotifications => !isIOS;

  /// The phone can render an installed app's notification small icon and launcher icon (Android).
  /// iOS bundle IDs would need a curated pack (protocol.md §6.4), which is not built.
  bool get canExtractAppIcons => !isIOS;

  /// The board gets notifications from the OS directly (ANCS), without this app.
  bool get osSharesNotifications => isIOS;

  Future<String?> phoneDeviceName() async {
    if (isIOS) return null; // M8 will supply the iOS device name.
    return const MethodChannel('com.tdpi.epager/notifications')
        .invokeMethod<String>('phoneDeviceName');
  }
}
