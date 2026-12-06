// The GitHub firmware source against recorded responses (test/fixtures/github, no network).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:epager_app/features/ota/firmware_source.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String fixture(String name) => File('test/fixtures/github/$name').readAsStringSync();

const latestUrl =
    'https://github.com/tdpi95/epager-firmware/releases/latest/download/manifest.json';
const releasesUrl = 'https://api.github.com/repos/tdpi95/epager-firmware/releases?per_page=20';

void main() {
  group('fetchManifest', () {
    test('the stable URL of the newest release; a generic User-Agent and nothing else', () async {
      final requests = <http.Request>[];
      final source = GithubFirmwareSource(
        MockClient((r) async {
          requests.add(r);
          return http.Response(fixture('manifest_v0.4.0.json'), 200);
        }),
      );

      final manifest = await source.fetchManifest(includePrereleases: false);

      expect(requests.single.url.toString(), latestUrl);
      expect(requests.single.headers, {'User-Agent': 'epager-app'});
      final choice = selectRelease(
        manifest,
        boardId: 'waveshare_s3_epaper_154_v2',
        variant: 'paper',
        firmwareVersion: '0.3.2',
        appContract: '0.19.0',
        developerMode: false,
      );
      expect(choice, isA<ReleaseOffer>());
      expect((choice as ReleaseOffer).image.size, 1642496);
      expect(choice.manifest.notesUrl, endsWith('/v0.4.0'));
    });

    test('developer mode: the newest release by semver from the releases API', () async {
      final urls = <String>[];
      final source = GithubFirmwareSource(
        MockClient((r) async {
          urls.add(r.url.toString());
          if (r.url.toString() == releasesUrl) {
            expect(r.headers['Accept'], 'application/vnd.github+json');
            return http.Response(fixture('releases_api.json'), 200);
          }
          return http.Response(fixture('manifest_v0.4.0.json'), 200);
        }),
      );
      await source.fetchManifest(includePrereleases: true);
      expect(urls, [
        releasesUrl,
        'https://github.com/tdpi95/epager-firmware/releases/download/v0.4.0/manifest.json',
      ]);
    });

    test('developer mode includes pre-releases and skips drafts', () async {
      // The recorded list has no pre-release yet: add a synthetic one and a newer draft.
      final releases = jsonDecode(fixture('releases_api.json')) as List<Object?>;
      Map<String, Object?> extra(String tag, {bool draft = false, bool pre = false}) => {
        'tag_name': tag,
        'draft': draft,
        'prerelease': pre,
        'assets': [
          {
            'name': 'manifest.json',
            'browser_download_url':
                'https://github.com/tdpi95/epager-firmware/releases/download/$tag/manifest.json',
          },
        ],
      };
      final list = [extra('v0.6.0', draft: true), extra('v0.5.0-rc.1', pre: true), ...releases];
      final urls = <String>[];
      final source = GithubFirmwareSource(
        MockClient((r) async {
          urls.add(r.url.toString());
          return r.url.toString() == releasesUrl
              ? http.Response(jsonEncode(list), 200)
              : http.Response('{}', 200);
        }),
      );
      await source.fetchManifest(includePrereleases: true);
      expect(urls.last, endsWith('/download/v0.5.0-rc.1/manifest.json'));
    });

    test('server errors, missing and unreadable manifests', () async {
      Future<FirmwareFetchProblem> problem(http.Response response) async {
        final source = GithubFirmwareSource(MockClient((_) async => response));
        try {
          await source.fetchManifest(includePrereleases: false);
        } on FirmwareFetchException catch (e) {
          return e.problem;
        }
        fail('no exception');
      }

      expect(await problem(http.Response('', 503)), FirmwareFetchProblem.network);
      expect(await problem(http.Response('Not Found', 404)), FirmwareFetchProblem.noManifest);
      expect(await problem(http.Response('<html>', 200)), FirmwareFetchProblem.noManifest);
    });

    test('no connection is a network problem', () async {
      final source = GithubFirmwareSource(
        MockClient((_) async => throw const SocketException('offline')),
      );
      await expectLater(
        source.fetchManifest(includePrereleases: false),
        throwsA(
          isA<FirmwareFetchException>().having(
            (e) => e.problem,
            'problem',
            FirmwareFetchProblem.network,
          ),
        ),
      );
    });
  });

  group('download', () {
    final image = Uint8List.fromList(List.generate(5000, (i) => i * 13 & 0xFF));
    ReleaseManifest manifest({int? size, String? hash}) => ReleaseManifest.fromJson({
      'manifest_version': 1,
      'version': '0.5.0',
      'contract_version': '0.19.0',
      'images': [
        {
          'board_id': 'waveshare_s3_epaper_154_v2',
          'variant': 'paper',
          'file': 'epager-waveshare_s3_epaper_154_v2-0.5.0.bin',
          'size': size ?? image.length,
          'sha256': hash ?? sha256.convert(image).toString(),
        },
      ],
    });

    GithubFirmwareSource serving(List<int> body, {List<Uri>? urls}) => GithubFirmwareSource(
      MockClient.streaming((request, _) async {
        urls?.add(request.url);
        return http.StreamedResponse(
          Stream.fromIterable([body.sublist(0, 2000), body.sublist(2000)]),
          200,
        );
      }),
    );

    test('from the release URL, with progress; size and SHA-256 match', () async {
      final urls = <Uri>[];
      final m = manifest();
      final progress = <int>[];
      final bytes = await serving(
        image,
        urls: urls,
      ).download(m, m.images.single, onProgress: (d, _) => progress.add(d));
      expect(bytes, image);
      expect(
        urls.single.toString(),
        'https://github.com/tdpi95/epager-firmware/releases/download/v0.5.0/'
        'epager-waveshare_s3_epaper_154_v2-0.5.0.bin',
      );
      expect(progress, [2000, 5000]);
    });

    Future<FirmwareFetchProblem> problem(GithubFirmwareSource source, ReleaseManifest m) async {
      try {
        await source.download(m, m.images.single);
      } on FirmwareFetchException catch (e) {
        return e.problem;
      }
      fail('no exception');
    }

    test('a wrong size is refused', () async {
      expect(
        await problem(serving(image), manifest(size: image.length + 1)),
        FirmwareFetchProblem.sizeMismatch,
      );
      // More bytes than promised: stopped as soon as they arrive.
      expect(
        await problem(serving(image), manifest(size: 4000)),
        FirmwareFetchProblem.sizeMismatch,
      );
    });

    test('a wrong SHA-256 is refused', () async {
      expect(
        await problem(serving(image), manifest(hash: 'ab' * 32)),
        FirmwareFetchProblem.hashMismatch,
      );
    });

    test('an HTTP error is a network problem', () async {
      final source = GithubFirmwareSource(
        MockClient.streaming((_, _) async => http.StreamedResponse(const Stream.empty(), 404)),
      );
      final m = manifest();
      expect(await problem(source, m), FirmwareFetchProblem.network);
    });
  });
}
