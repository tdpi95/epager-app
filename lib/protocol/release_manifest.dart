// Firmware release manifest and image selection (contracts/releases.md, release-manifest.schema.json).
import 'generated/registry.g.dart';

/// A semantic version (semver 2.0). Build metadata is accepted and ignored for precedence.
class SemVer implements Comparable<SemVer> {
  const SemVer(this.major, this.minor, this.patch, [this.pre = const []]);

  final int major;
  final int minor;
  final int patch;

  /// Pre-release identifiers (`rc.1` → `['rc', '1']`); empty for a release.
  final List<String> pre;

  bool get isPrerelease => pre.isNotEmpty;

  static final RegExp _pattern = RegExp(
    r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
    r'(?:-((?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*))*))?'
    r'(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$',
  );

  /// Null when [text] is not `MAJOR.MINOR.PATCH[-pre][+build]`.
  static SemVer? tryParse(String text) {
    final m = _pattern.firstMatch(text);
    if (m == null) return null;
    return SemVer(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      m.group(4)?.split('.') ?? const [],
    );
  }

  @override
  int compareTo(SemVer other) {
    for (final (a, b) in [(major, other.major), (minor, other.minor), (patch, other.patch)]) {
      if (a != b) return a.compareTo(b);
    }
    // A release is newer than its own pre-releases.
    if (pre.isEmpty || other.pre.isEmpty) return other.pre.length.compareTo(pre.length).sign;
    for (var i = 0; i < pre.length && i < other.pre.length; i++) {
      final c = _comparePre(pre[i], other.pre[i]);
      if (c != 0) return c;
    }
    return pre.length.compareTo(other.pre.length);
  }

  static int _comparePre(String a, String b) {
    final (na, nb) = (int.tryParse(a), int.tryParse(b));
    if (na != null && nb != null) return na.compareTo(nb);
    if (na != null) return -1; // numeric identifiers sort before alphanumeric ones
    if (nb != null) return 1;
    return a.compareTo(b);
  }

  bool operator >(SemVer other) => compareTo(other) > 0;
  bool operator <(SemVer other) => compareTo(other) < 0;

  @override
  String toString() => '$major.$minor.$patch${pre.isEmpty ? '' : '-${pre.join('.')}'}';
}

/// One board's image in a release.
class ReleaseImage {
  const ReleaseImage({
    required this.boardId,
    required this.variant,
    required this.file,
    required this.size,
    required this.sha256,
    this.minAppContract,
  });

  final String boardId;

  /// Registry enum `variant` name (`paper`, `lcd`).
  final String variant;

  /// Release asset name, `epager-<board_id>-<version>.bin`.
  final String file;
  final int size;

  /// Lower-case hex SHA-256 of the file.
  final String sha256;
  final String? minAppContract;
}

/// Why a manifest is invalid (the `problem` values of releases.json).
enum ManifestProblem { schema, duplicateBoardId, fileName }

class InvalidManifestException implements Exception {
  const InvalidManifestException(this.problem, this.detail);

  final ManifestProblem problem;
  final String detail;

  @override
  String toString() => 'InvalidManifestException(${problem.name}: $detail)';
}

/// A valid `manifest.json` (manifest_version 1).
class ReleaseManifest {
  const ReleaseManifest({
    required this.version,
    required this.contractVersion,
    required this.images,
    this.notesUrl,
  });

  /// Validates decoded JSON against the schema and the rules of releases.md. Throws
  /// [InvalidManifestException]. Unknown properties are ignored at every level.
  factory ReleaseManifest.fromJson(Object? json) {
    Never bad(String detail) => throw InvalidManifestException(ManifestProblem.schema, detail);
    String str(Map<String, Object?> m, String key, RegExp pattern, {int? maxLength}) {
      final v = m[key];
      if (v is! String || !pattern.hasMatch(v) || (maxLength != null && v.length > maxLength)) {
        bad(key);
      }
      return v;
    }

    if (json is! Map<String, Object?>) bad('not an object');
    if (json['manifest_version'] != 1) bad('manifest_version');
    final version = str(json, 'version', _release, maxLength: 32);
    final contract = str(json, 'contract_version', _core);
    final notes = json['notes_url'];
    if (notes != null &&
        (notes is! String || !notes.startsWith('https://') || notes.length > 512)) {
      bad('notes_url');
    }
    final rawImages = json['images'];
    if (rawImages is! List || rawImages.isEmpty) bad('images');
    final images = <ReleaseImage>[];
    for (final raw in rawImages) {
      if (raw is! Map<String, Object?>) bad('image');
      final size = raw['size'];
      if (size is! int || size < 1 || size > 0xFFFFFFFF) bad('size');
      final minApp = raw['min_app_contract'];
      if (minApp != null && (minApp is! String || !_core.hasMatch(minApp))) bad('min_app_contract');
      images.add(
        ReleaseImage(
          boardId: str(raw, 'board_id', _boardId),
          variant: str(raw, 'variant', _variant),
          file: str(raw, 'file', _file, maxLength: 128),
          size: size,
          sha256: str(raw, 'sha256', _sha256),
          minAppContract: minApp as String?,
        ),
      );
    }
    final ids = <String>{};
    for (final image in images) {
      if (!ids.add(image.boardId)) {
        throw InvalidManifestException(ManifestProblem.duplicateBoardId, image.boardId);
      }
      if (image.file != 'epager-${image.boardId}-$version.bin') {
        throw InvalidManifestException(ManifestProblem.fileName, image.file);
      }
    }
    return ReleaseManifest(
      version: version,
      contractVersion: contract,
      images: images,
      notesUrl: notes as String?,
    );
  }

  /// Release version (`MAJOR.MINOR.PATCH[-pre]`), the tag without `v`.
  final String version;

  /// The contract the images implement.
  final String contractVersion;
  final List<ReleaseImage> images;
  final String? notesUrl;

  static final _core = RegExp(r'^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})$');
  static final _release = RegExp(
    r'^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$',
  );
  static final _boardId = RegExp(r'^[a-z0-9][a-z0-9_-]{0,47}$');
  static final _variant = RegExp(r'^[a-z0-9_]{1,32}$');
  static final _file = RegExp(r'^epager-[a-z0-9_-]+-[0-9A-Za-z.-]+\.bin$');
  static final _sha256 = RegExp(r'^[0-9a-f]{64}$');
}

/// The refusal reasons of releases.md "App behaviour", in the order they are checked.
enum ReleaseRefusal {
  invalidManifest('invalid_manifest'),
  prerelease('prerelease'),
  noImage('no_image'),
  variantMismatch('variant_mismatch'),
  contractMajor('contract_major'),
  appTooOld('app_too_old'),
  notNewer('not_newer');

  const ReleaseRefusal(this.wireName);

  /// The name used by releases.md and its vectors.
  final String wireName;
}

sealed class ReleaseChoice {
  const ReleaseChoice();
}

/// The release has an image the app may offer for this board.
class ReleaseOffer extends ReleaseChoice {
  const ReleaseOffer(this.manifest, this.image);

  final ReleaseManifest manifest;
  final ReleaseImage image;
}

class ReleaseRefused extends ReleaseChoice {
  const ReleaseRefused(this.reason, {this.manifest});

  final ReleaseRefusal reason;

  /// Null when the manifest itself is invalid.
  final ReleaseManifest? manifest;
}

/// Decides whether to offer a release to a board (releases.md "App behaviour"): the first matching
/// refusal wins. [manifestJson] is the decoded `manifest.json`; the board fields come from its
/// Capabilities.
ReleaseChoice selectRelease(
  Object? manifestJson, {
  required String boardId,
  required String variant,
  required String firmwareVersion,
  String appContract = contractVersion,
  required bool developerMode,
}) {
  final ReleaseManifest manifest;
  try {
    manifest = ReleaseManifest.fromJson(manifestJson);
  } on InvalidManifestException {
    return const ReleaseRefused(ReleaseRefusal.invalidManifest);
  }
  ReleaseRefused refuse(ReleaseRefusal r) => ReleaseRefused(r, manifest: manifest);

  final version = SemVer.tryParse(manifest.version)!;
  if (version.isPrerelease && !developerMode) return refuse(ReleaseRefusal.prerelease);
  final image = manifest.images.where((i) => i.boardId == boardId).firstOrNull;
  if (image == null) return refuse(ReleaseRefusal.noImage);
  if (image.variant != variant) return refuse(ReleaseRefusal.variantMismatch);
  final app = SemVer.tryParse(appContract)!;
  if (SemVer.tryParse(manifest.contractVersion)!.major != app.major) {
    return refuse(ReleaseRefusal.contractMajor);
  }
  final minApp = image.minAppContract;
  if (minApp != null && app < SemVer.tryParse(minApp)!) return refuse(ReleaseRefusal.appTooOld);
  // An unparsable running version: the board decides (VERSION_REJECTED).
  final running = SemVer.tryParse(firmwareVersion);
  if (running != null && !(version > running)) return refuse(ReleaseRefusal.notNewer);
  return ReleaseOffer(manifest, image);
}
