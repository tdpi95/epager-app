// App icons (protocol.md §6.4): after connecting, the icons of seen apps that the board lacks are
// uploaded, and on `APP_SEEN` the new app's icon. The board deletes an icon when its app leaves the
// seen list (since 0.12.0), so nothing is remembered on the phone: `ASSET_LIST` is the truth.
import 'dart:async';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../protocol/protocol.dart';
import '../../session/board_requests.dart';
import '../../session/board_session.dart';
import '../assets/asset_transfer.dart';
import 'icon_render.dart';

abstract interface class AppIconUploader {
  /// Whether this uploader can produce icons in [format].
  bool canRender(int format);

  /// Uploads the icon of [appId] in the format and size of [support]. False when there is no icon
  /// image for the app (the board keeps drawing its category icon); throws when the transfer fails.
  Future<bool> upload(BoardSession session, String appId, AssetSupport support);
}

/// Image of an app's icon from the phone.
abstract interface class AppIconSource {
  /// Null when the phone has no such image (yet), e.g. no notification of the app was seen.
  Future<RgbaImage?> load(String appId, AppIconKind kind);
}

/// Android: the Kotlin side renders the notification small icon or the launcher icon to RGBA.
class MethodChannelAppIconSource implements AppIconSource {
  const MethodChannelAppIconSource();

  static const _channel = MethodChannel('com.tdpi.epager/app_icons');

  @override
  Future<RgbaImage?> load(String appId, AppIconKind kind) async {
    final map = await _channel.invokeMapMethod<String, Object?>('load', {
      'appId': appId,
      'kind': kind.name,
    });
    if (map == null) return null;
    return RgbaImage(map['width']! as int, map['height']! as int, map['rgba']! as Uint8List);
  }
}

class SourceAppIconUploader implements AppIconUploader {
  const SourceAppIconUploader(this.source);

  final AppIconSource source;

  @override
  bool canRender(int format) => iconKindForFormat(format) != null;

  @override
  Future<bool> upload(BoardSession session, String appId, AssetSupport support) async {
    final kind = iconKindForFormat(support.format);
    if (kind == null) return false;
    final image = await source.load(appId, kind);
    if (image == null) return _skip('the phone has no image for the app yet');
    final file = renderAppIconFile(image, support);
    if (file == null) return _skip('the image does not fit the board entry');
    await uploadAsset(
      session,
      assetType: AssetType.appIcon,
      id: appIconId(appId),
      file: file,
      // A content tag lets a later version detect changed icons (asset-formats.md).
      version: toHex(sha256.convert(file).bytes).substring(0, 8),
    );
    return true;
  }
}

bool _skip(String why) {
  // Never the app id: it identifies the app (privacy rule).
  if (kDebugMode) debugPrint('app icons: skipped, $why');
  return false;
}

/// The `app_icon` entry of [caps] that [uploader] can render, null if the board has none.
AssetSupport? iconSupportFor(Capabilities? caps, AppIconUploader uploader) => caps
    ?.supportFor(AssetType.appIcon)
    .where((s) => s.width != null && s.height != null && uploader.canRender(s.format))
    .firstOrNull;

/// App IDs among [appIds] whose `app_icon` asset is not installed.
List<String> appsMissingIcons(Iterable<String> appIds, Iterable<AssetEntry> installed) {
  final ids = {
    for (final a in installed)
      if (a.assetType == AssetType.appIcon) a.id,
  };
  return [
    for (final appId in appIds)
      if (!ids.contains(appIconId(appId))) appId,
  ];
}

/// After connecting: compares the seen apps with the installed icons and uploads what is missing.
/// Does nothing when the board has no `app_icon` entry [uploader] can render. One app failing
/// (e.g. `IMAGE_INVALID`) does not stop the others; a full asset partition (`NO_SPACE`) or a
/// dropped link does. Returns the app IDs whose icon was uploaded.
Future<List<String>> reconcileAppIcons(
  BoardSession session,
  Iterable<String> appIds,
  AppIconUploader uploader, {
  void Function(Object error)? onError,
}) async {
  final support = iconSupportFor(session.capabilities, uploader);
  if (support == null) return const [];
  final uploaded = <String>[];
  for (final appId in appsMissingIcons(appIds, await session.assetList())) {
    try {
      if (await uploader.upload(session, appId, support)) uploaded.add(appId);
    } on BoardStatusException catch (e) {
      onError?.call(e);
      if (e.status == StatusCode.noSpace) break;
    } on TimeoutException catch (e) {
      onError?.call(e);
      break; // the board stopped answering; the next connection tries again
    } on PlatformException catch (e) {
      onError?.call(e); // the phone could not produce the image
    }
  }
  return uploaded;
}
