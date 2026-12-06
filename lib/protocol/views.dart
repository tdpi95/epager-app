// Typed read-only views over decoded messages. Unknown enum values resolve to the registry fallback
// (protocol.md §2.3); the raw value stays available.
import 'codec.dart';
import 'generated/registry.g.dart';

class DisplayInfo {
  DisplayInfo.fromFields(Map<String, Object> f)
    : type = f['type']! as int,
      width = f['width']! as int,
      height = f['height']! as int,
      colorDepth = f['color_depth']! as int,
      refreshClass = f['refresh_class']! as int;

  /// Raw `display_type`; compare with [DisplayType] after [enumSpecs] resolution.
  final int type;
  final int width;
  final int height;
  final int colorDepth;
  final int refreshClass;

  int get resolvedType => enumSpecs['display_type']!.resolve(type);
}

class AssetSupport {
  AssetSupport.fromFields(Map<String, Object> f)
    : assetType = f['asset_type']! as int,
      format = f['format']! as int,
      maxSize = f['max_size']! as int,
      width = f['width'] as int?,
      height = f['height'] as int?;

  final int assetType;
  final int format;
  final int maxSize;

  /// Exact image size the board requires, when it sends one (always for `app_icon`).
  final int? width;
  final int? height;
}

/// The Capabilities read value (protocol.md §4): read first, before anything else.
class Capabilities {
  Capabilities._(Message m)
    : contractVersion = m.fields['contract_version']! as String,
      deviceName = m.fields['device_name']! as String,
      boardId = m.fields['board_id']! as String,
      variant = m.fields['variant']! as int,
      firmwareVersion = m.fields['firmware_version']! as String,
      display = DisplayInfo.fromFields((m.fields['display']! as Map).cast()),
      features = m.fields['features']! as int,
      transports = m.fields['transports']! as int,
      storageTotal = m.fields['storage_total'] as int?,
      storageFree = m.fields['storage_free'] as int?,
      assetSupport = [
        for (final a in (m.fields['asset_support'] as List? ?? const []))
          AssetSupport.fromFields((a as Map).cast()),
      ],
      maxMtu = m.fields['max_mtu'] as int?,
      configRevision = m.fields['config_revision'] as int?,
      builtinFaces = [...?(m.fields['builtin_face'] as List?)?.cast<String>()];

  /// Parses the raw read value (a whole message, no segment header). Throws [FormatException] if it
  /// is not a valid CAPABILITIES message.
  factory Capabilities.parse(List<int> readValue) {
    final result = decodeMessage(readValue);
    if (result is! Decoded) throw FormatException('invalid capabilities: $result');
    if (result.message.type != MsgType.capabilities) {
      throw FormatException('expected CAPABILITIES, got ${result.message.name}');
    }
    return Capabilities._(result.message);
  }

  final String contractVersion;
  final String deviceName;
  final String boardId;

  /// Raw `variant`; [variantName] applies the fallback.
  final int variant;
  final String firmwareVersion;
  final DisplayInfo display;
  final int features;
  final int transports;
  final int? storageTotal;
  final int? storageFree;
  final List<AssetSupport> assetSupport;
  final int? maxMtu;
  final int? configRevision;

  /// Ids of the built-in clock faces other than Classic, in display order (since 0.16.0; empty on
  /// an older board, which then offers Classic only).
  final List<String> builtinFaces;

  /// The board shows installable clock faces (`asset_support` lists `clock_face`, since 0.15.0).
  bool get hasClockFaces => assetSupport.any((a) => a.assetType == AssetType.clockFace);

  String get variantName => enumSpecs['variant']!.nameOf(variant);

  /// [mask] is a [Features] constant, e.g. `caps.has(Features.touch)`.
  bool has(int mask) => features & mask != 0;

  /// Wi-Fi provisioning predates listing, so the feature bit alone is insufficient.
  bool get hasWifiList => has(Features.wifi) && _minorAtLeast(contractVersion, 0, 19);

  List<AssetSupport> supportFor(int assetType) =>
      assetSupport.where((a) => a.assetType == assetType).toList();
}

enum CompatibilityStatus {
  /// Same contract major: talk normally, ignore unknown fields, messages and enum values.
  compatible,

  /// The board's contract major is older: only a firmware update is allowed.
  updateFirmware,

  /// The board's contract major is newer: only a firmware update is allowed; the app is outdated.
  updateApp,

  /// The board's contract version is unreadable: treated as incompatible.
  unknown,
}

class Compatibility {
  const Compatibility(this.status, {required this.boardVersion, this.boardIsNewer = false});

  final CompatibilityStatus status;
  final String boardVersion;

  /// Compatible, but the board speaks a newer minor (it may have features this app does not show).
  final bool boardIsNewer;

  /// Anything other than `XFER_*` firmware updates may be written (protocol.md §4).
  bool get canConfigure => status == CompatibilityStatus.compatible;
}

final RegExp _semver = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$');

bool _minorAtLeast(String version, int major, int minor) {
  final match = _semver.firstMatch(version);
  if (match == null) return false;
  final actual = (int.parse(match.group(1)!), int.parse(match.group(2)!));
  return actual.compareTo((major, minor)) >= 0;
}

/// Compares the board's CONTRACT_VERSION with this app's (compatibility.md: same major = compatible).
Compatibility checkCompatibility(String boardVersion, {String appVersion = contractVersion}) {
  final board = _semver.firstMatch(boardVersion);
  final app = _semver.firstMatch(appVersion)!;
  if (board == null) {
    return Compatibility(CompatibilityStatus.unknown, boardVersion: boardVersion);
  }
  int part(RegExpMatch m, int i) => int.parse(m.group(i)!);
  final (bMajor, aMajor) = (part(board, 1), part(app, 1));
  if (bMajor < aMajor) {
    return Compatibility(CompatibilityStatus.updateFirmware, boardVersion: boardVersion);
  }
  if (bMajor > aMajor) {
    return Compatibility(CompatibilityStatus.updateApp, boardVersion: boardVersion);
  }
  final newer = (part(board, 2), part(board, 3)).compareTo((part(app, 2), part(app, 3))) > 0;
  return Compatibility(
    CompatibilityStatus.compatible,
    boardVersion: boardVersion,
    boardIsNewer: newer,
  );
}

extension on (int, int) {
  int compareTo((int, int) other) =>
      $1 != other.$1 ? $1.compareTo(other.$1) : $2.compareTo(other.$2);
}

/// DEVICE_STATUS (Status read value and event). Every field is optional on the wire.
class DeviceStatus {
  DeviceStatus.fromMessage(Message m)
    : _batteryPct = m.fields['battery_pct'] as int?,
      _externalPower = m.fields['external_power'] as int?,
      uptimeS = m.fields['uptime_s'] as int?,
      notifCount = m.fields['notif_count'] as int?,
      bondedCount = m.fields['bonded_count'] as int?,
      pairingMode = m.fields['pairing_mode'] as bool?,
      _wifiState = m.fields['wifi_state'] as int?,
      wifiSsid = m.fields['wifi_ssid'] as String?,
      _otaState = m.fields['ota_state'] as int?;

  final int? _batteryPct;
  final int? _externalPower;
  final int? uptimeS;
  final int? notifCount;
  final int? bondedCount;
  final bool? pairingMode;
  final int? _wifiState;
  final String? wifiSsid;
  final int? _otaState;

  int? get wifiState => _wifiState == null ? null : enumSpecs['wifi_state']!.resolve(_wifiState);

  /// 0-100, or null when the board has no battery reader or could not read it (255) or did not say.
  int? get batteryPct => (_batteryPct == null || _batteryPct > 100) ? null : _batteryPct;

  /// An [ExternalPower] value (fallback `unknown`).
  int get externalPower =>
      enumSpecs['external_power']!.resolve(_externalPower ?? ExternalPower.unknown);

  /// An [OtaState] value (fallback `none`).
  int get otaState => enumSpecs['ota_state']!.resolve(_otaState ?? OtaState.none);
}
