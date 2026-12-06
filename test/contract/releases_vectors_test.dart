import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contracts.dart';

void main() {
  final vectors = loadVectors('releases.json');

  group('manifests', () {
    for (final c in casesOf(vectors, 'manifests')) {
      test(c['name'] as String, () {
        final problem = c['problem'] as String?;
        if (problem == null) {
          expect(() => ReleaseManifest.fromJson(c['manifest']), returnsNormally);
          return;
        }
        final expected = switch (problem) {
          'schema' => ManifestProblem.schema,
          'duplicate_board_id' => ManifestProblem.duplicateBoardId,
          'file_name' => ManifestProblem.fileName,
          _ => throw StateError('unknown problem $problem'),
        };
        expect(
          () => ReleaseManifest.fromJson(c['manifest']),
          throwsA(isA<InvalidManifestException>().having((e) => e.problem, 'problem', expected)),
        );
      });
    }
  });

  group('select', () {
    for (final c in casesOf(vectors, 'select')) {
      test(c['name'] as String, () {
        final board = c['board'] as Map<String, dynamic>;
        final choice = selectRelease(
          c['manifest'],
          boardId: board['board_id'] as String,
          variant: board['variant'] as String,
          firmwareVersion: board['firmware_version'] as String,
          appContract: c['app_contract'] as String,
          developerMode: c['developer_mode'] as bool,
        );
        final expect_ = c['expect'] as Map<String, dynamic>;
        final actual = switch (choice) {
          ReleaseOffer(:final image) => {'image': image.file},
          ReleaseRefused(:final reason) => {'refuse': reason.wireName},
        };
        expect(actual, expect_);
      });
    }
  });
}
