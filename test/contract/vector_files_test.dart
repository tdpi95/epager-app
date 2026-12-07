// Guards around the vector suite: every app+board file is covered, versions match the pin, and the
// generated registry matches the pinned contracts.
import 'dart:convert';
import 'dart:io';

import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contracts.dart';

/// app+board vector files and the test that runs them. A new app+board file fails this test
/// until a test for it is added.
const covered = {
  'messages.json': 'messages_vectors_test.dart',
  'segments.json': 'segments_vectors_test.dart',
  'config_values.json': 'config_values_vectors_test.dart',
  'crc32.json': 'crc32_vectors_test.dart',
  'transfer.json': 'transfer_vectors_test.dart',
  'app_icons.json': 'app_icons_vectors_test.dart',
  'releases.json': 'releases_vectors_test.dart',
};

/// app-scope vector files whose code is not written yet, with the milestone that adds it. Move a
/// file to [covered] when its test exists.
const deferred = {
  'clock_faces.json': 'clock faces (parse, options, eval, gallery; not scheduled, PLAN §8 Q13)',
};

void main() {
  final lock = readLock();

  test('every vector file belongs to the pinned contract version', () {
    final files = Directory(vectorsDir)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'));
    expect(files, isNotEmpty);
    for (final f in files) {
      final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      expect(json['contract_version'], lock['contract_version'], reason: f.path);
    }
  });

  test('every app+board vector file is covered by a test', () {
    final appFiles = <String>{};
    for (final f in Directory(vectorsDir).listSync().whereType<File>()) {
      if (!f.path.endsWith('.json')) continue;
      final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      if ((json['scope'] as String).contains('app')) appFiles.add(f.uri.pathSegments.last);
    }
    expect(appFiles, {...covered.keys, ...deferred.keys});
    for (final testFile in covered.values) {
      expect(File('test/contract/$testFile').existsSync(), isTrue, reason: testFile);
    }
  });

  test('the generated registry is from the pinned contract', () {
    expect(contractVersion, lock['contract_version']);
    final result = Process.runSync(dartExecutable, [
      'run',
      'tools/codegen/gen_registry.dart',
      '--check',
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
  });

  test('the built-in face names are from the pinned firmware', () {
    final result = Process.runSync(dartExecutable, [
      'run',
      'tools/codegen/gen_builtin_faces.dart',
      '--check',
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
  });

  test('the clock face previews are from the pinned firmware', () {
    final python = '$firmwareDir/tools/.venv/bin/python';
    expect(File(python).existsSync(), isTrue, reason: '$python not found (docs/setup.md)');
    final result = Process.runSync(python, ['tools/codegen/gen_face_previews.py', '--check']);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
  });
}
