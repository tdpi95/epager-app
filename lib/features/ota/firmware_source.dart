// Where firmware images come from (contracts/releases.md): GitHub Releases of the public firmware
// repository, fetched on demand without a token and without any user data.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../protocol/protocol.dart';
import '../assets/asset_transfer.dart' show TransferProgress;

/// The repository releases.md names.
const firmwareRepository = 'tdpi95/epager-firmware';

enum FirmwareFetchProblem {
  /// No connection, a timeout, or an HTTP status other than 200.
  network,

  /// No release has a `manifest.json`, or it is not JSON.
  noManifest,

  /// The downloaded image is not the size the manifest gives.
  sizeMismatch,

  /// The downloaded image's SHA-256 is not the manifest's.
  hashMismatch,
}

class FirmwareFetchException implements Exception {
  const FirmwareFetchException(this.problem, [this.detail]);

  final FirmwareFetchProblem problem;
  final String? detail;

  @override
  String toString() =>
      'FirmwareFetchException(${problem.name}${detail == null ? '' : ': $detail'})';
}

abstract interface class FirmwareSource {
  /// The decoded `manifest.json` of the newest release, for [selectRelease] to judge. With
  /// [includePrereleases] (developer mode) the newest release including pre-releases.
  Future<Object?> fetchManifest({required bool includePrereleases});

  /// Downloads [image] of [manifest]; its size and SHA-256 are checked against the manifest
  /// (releases.md "App behaviour") before it is returned.
  Future<Uint8List> download(
    ReleaseManifest manifest,
    ReleaseImage image, {
    TransferProgress? onProgress,
  });
}

/// Checks a downloaded (or otherwise obtained) image against its manifest entry.
void verifyImage(Uint8List bytes, ReleaseImage image) {
  if (bytes.length != image.size) {
    throw FirmwareFetchException(
      FirmwareFetchProblem.sizeMismatch,
      '${bytes.length} != ${image.size}',
    );
  }
  if (sha256.convert(bytes).toString() != image.sha256) {
    throw const FirmwareFetchException(FirmwareFetchProblem.hashMismatch);
  }
}

class GithubFirmwareSource implements FirmwareSource {
  GithubFirmwareSource(
    this._client, {
    this.repository = firmwareRepository,
    this.timeout = const Duration(seconds: 30),
  });

  final http.Client _client;
  final String repository;

  /// For a whole small request, and between two parts of a download.
  final Duration timeout;

  // GitHub asks API clients for a User-Agent; a generic one, nothing about the user or the phone.
  static const _headers = {'User-Agent': 'epager-app'};

  Uri get _latestManifest =>
      Uri.parse('https://github.com/$repository/releases/latest/download/manifest.json');

  Uri get _releasesApi =>
      Uri.parse('https://api.github.com/repos/$repository/releases?per_page=20');

  /// releases.md: the image URL of a release; GitHub redirects it to the asset host.
  Uri imageUrl(ReleaseManifest manifest, ReleaseImage image) => Uri.parse(
    'https://github.com/$repository/releases/download/v${manifest.version}/${image.file}',
  );

  @override
  Future<Object?> fetchManifest({required bool includePrereleases}) async {
    final url = includePrereleases ? await _newestManifestUrl() : _latestManifest;
    return _json(await _get(url));
  }

  /// The `manifest.json` of the newest non-draft release by semver, pre-releases included.
  Future<Uri> _newestManifestUrl() async {
    final releases = _json(
      await _get(_releasesApi, headers: {'Accept': 'application/vnd.github+json'}),
    );
    if (releases is! List) throw const FirmwareFetchException(FirmwareFetchProblem.noManifest);
    (SemVer, Uri)? best;
    for (final r in releases.whereType<Map<String, Object?>>()) {
      final tag = r['tag_name'];
      if (r['draft'] == true || tag is! String || !tag.startsWith('v')) continue;
      final version = SemVer.tryParse(tag.substring(1));
      final asset = (r['assets'] as List? ?? const [])
          .whereType<Map<String, Object?>>()
          .where((a) => a['name'] == 'manifest.json')
          .firstOrNull;
      final url = asset?['browser_download_url'];
      if (version == null || url is! String) continue;
      if (best == null || version > best.$1) best = (version, Uri.parse(url));
    }
    if (best == null) throw const FirmwareFetchException(FirmwareFetchProblem.noManifest);
    return best.$2;
  }

  @override
  Future<Uint8List> download(
    ReleaseManifest manifest,
    ReleaseImage image, {
    TransferProgress? onProgress,
  }) async {
    final request = http.Request('GET', imageUrl(manifest, image))..headers.addAll(_headers);
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(timeout);
    } on Exception catch (e) {
      throw FirmwareFetchException(FirmwareFetchProblem.network, e.runtimeType.toString());
    }
    if (response.statusCode != 200) {
      throw FirmwareFetchException(FirmwareFetchProblem.network, 'HTTP ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    try {
      await for (final part in response.stream.timeout(timeout)) {
        bytes.add(part);
        // Never hold more than the manifest promised.
        if (bytes.length > image.size) {
          throw const FirmwareFetchException(FirmwareFetchProblem.sizeMismatch);
        }
        onProgress?.call(bytes.length, image.size);
      }
    } on FirmwareFetchException {
      rethrow;
    } on Exception catch (e) {
      throw FirmwareFetchException(FirmwareFetchProblem.network, e.runtimeType.toString());
    }
    final file = bytes.takeBytes();
    verifyImage(file, image);
    return file;
  }

  Future<http.Response> _get(Uri url, {Map<String, String> headers = const {}}) async {
    final http.Response response;
    try {
      response = await _client.get(url, headers: {..._headers, ...headers}).timeout(timeout);
    } on Exception catch (e) {
      throw FirmwareFetchException(FirmwareFetchProblem.network, e.runtimeType.toString());
    }
    if (response.statusCode == 404) {
      throw const FirmwareFetchException(FirmwareFetchProblem.noManifest, 'HTTP 404');
    }
    if (response.statusCode != 200) {
      throw FirmwareFetchException(FirmwareFetchProblem.network, 'HTTP ${response.statusCode}');
    }
    return response;
  }

  static Object? _json(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const FirmwareFetchException(FirmwareFetchProblem.noManifest, 'not JSON');
    }
  }
}
