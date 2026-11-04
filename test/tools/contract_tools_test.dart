// Tests for tools/check_contracts and tools/bump_contract against throwaway git repositories:
// <tmp>/epager-app (copies of the scripts + a lock) next to <tmp>/epager-firmware.
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _toolsDir = Directory('tools').absolute.path;

late Directory _root;
late String _app;
late String _fw;
late String _commit1; // contract 0.6.0
late String _commit2; // contract 0.7.0

String _git(String repo, List<String> args) {
  final result = Process.runSync('git', [
    '-c',
    'user.name=test',
    '-c',
    'user.email=test@example.invalid',
    '-c',
    'commit.gpgsign=false',
    '-C',
    repo,
    ...args,
  ]);
  if (result.exitCode != 0) {
    throw StateError('git ${args.join(' ')} failed: ${result.stderr}');
  }
  return (result.stdout as String).trim();
}

void _write(String path, String content) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(content);
}

void _writeLock(String commit, String version) {
  _write('$_app/contracts.lock', '''
# test lock
firmware_repo=example/epager-firmware
firmware_commit=$commit
contract_version=$version
''');
}

String _lock() => File('$_app/contracts.lock').readAsStringSync();

ProcessResult _run(String tool, {List<String> args = const [], String? firmwareDir}) {
  final env = Map.of(Platform.environment)
    ..remove('EPAGER_FIRMWARE_DIR')
    ..['CI'] = 'true'; // skip the "pushed?" warning, there is no remote here
  if (firmwareDir != null) env['EPAGER_FIRMWARE_DIR'] = firmwareDir;
  return Process.runSync(
    '$_app/tools/$tool',
    args,
    environment: env,
    includeParentEnvironment: false,
  );
}

void main() {
  setUp(() {
    _root = Directory.systemTemp.createTempSync('epager_contract_tools_');
    _app = '${_root.path}/epager-app';
    _fw = '${_root.path}/epager-firmware';
    Directory('$_app/tools').createSync(recursive: true);
    for (final tool in ['check_contracts', 'bump_contract']) {
      File('$_toolsDir/$tool').copySync('$_app/tools/$tool');
      Process.runSync('chmod', ['+x', '$_app/tools/$tool']);
    }

    Directory(_fw).createSync();
    _git(_fw, ['init', '-q', '-b', 'main']);
    _write('$_fw/contracts/CONTRACT_VERSION', '0.6.0\n');
    _write('$_fw/contracts/CHANGELOG.md', '# Contract changelog\n\n## 0.6.0\n- clock keys\n');
    _git(_fw, ['add', '.']);
    _git(_fw, ['commit', '-q', '-m', 'contract 0.6.0']);
    _commit1 = _git(_fw, ['rev-parse', 'HEAD']);

    _write('$_fw/contracts/CONTRACT_VERSION', '0.7.0\n');
    _write(
      '$_fw/contracts/CHANGELOG.md',
      '# Contract changelog\n\n## 0.7.0\n- brightness key\n\n## 0.6.0\n- clock keys\n',
    );
    _git(_fw, ['commit', '-q', '-am', 'contract 0.7.0']);
    _commit2 = _git(_fw, ['rev-parse', 'HEAD']);

    _git(_fw, ['checkout', '-q', _commit1]);
    _writeLock(_commit1, '0.6.0');
  });

  tearDown(() => _root.deleteSync(recursive: true));

  group('check_contracts', () {
    test('passes when the sibling firmware is at the pin', () {
      final r = _run('check_contracts');
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect(r.stdout, contains('OK'));
    });

    test('uses EPAGER_FIRMWARE_DIR when set', () {
      Directory(_fw).renameSync('${_root.path}/elsewhere');
      expect(_run('check_contracts').exitCode, 1);
      expect(_run('check_contracts', firmwareDir: '${_root.path}/elsewhere').exitCode, 0);
    });

    test('fails when the firmware is at another commit', () {
      _git(_fw, ['checkout', '-q', _commit2]);
      final r = _run('check_contracts');
      expect(r.exitCode, 1);
      expect(r.stderr, contains('not at the pinned commit'));
    });

    test('fails on local edits and untracked files under contracts/', () {
      _write('$_fw/contracts/CHANGELOG.md', 'edited\n');
      expect(_run('check_contracts').exitCode, 1);

      _git(_fw, ['checkout', '-q', '--', 'contracts']);
      _write('$_fw/contracts/new.json', '{}');
      final r = _run('check_contracts');
      expect(r.exitCode, 1);
      expect(r.stderr, contains('local changes'));
    });

    test('ignores changes outside contracts/', () {
      _write('$_fw/build/out.bin', 'x');
      expect(_run('check_contracts').exitCode, 0);
    });

    test('fails when the firmware directory is missing', () {
      Directory(_fw).deleteSync(recursive: true);
      final r = _run('check_contracts');
      expect(r.exitCode, 1);
      expect(r.stderr, contains('not found'));
    });

    test('fails when the lock version differs from CONTRACT_VERSION', () {
      _writeLock(_commit1, '0.5.0');
      final r = _run('check_contracts');
      expect(r.exitCode, 1);
      expect(r.stderr, contains('0.5.0'));
    });

    test('exits 2 on a missing or invalid lock', () {
      _writeLock('abc', '0.6.0');
      expect(_run('check_contracts').exitCode, 2);
      File('$_app/contracts.lock').deleteSync();
      expect(_run('check_contracts').exitCode, 2);
    });
  });

  group('bump_contract', () {
    test('shows the changelog diff and updates the lock with --yes', () {
      final r = _run('bump_contract', args: ['--yes', _commit2]);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect(r.stdout, contains('Contract: 0.6.0 -> 0.7.0'));
      expect(r.stdout, contains('+- brightness key'));
      expect(r.stdout, contains('MAY be breaking'));
      expect(_lock(), contains('firmware_commit=$_commit2'));
      expect(_lock(), contains('contract_version=0.7.0'));
      expect(_lock(), contains('firmware_repo=example/epager-firmware'));

      // The firmware checkout is untouched, so the check now fails until it is moved.
      expect(_git(_fw, ['rev-parse', 'HEAD']), _commit1);
      expect(_run('check_contracts').exitCode, 1);
      _git(_fw, ['checkout', '-q', _commit2]);
      expect(_run('check_contracts').exitCode, 0);
    });

    test('defaults to the firmware HEAD', () {
      _git(_fw, ['checkout', '-q', _commit2]);
      expect(_run('bump_contract', args: ['--yes']).exitCode, 0);
      expect(_lock(), contains('firmware_commit=$_commit2'));
    });

    test('does not change the lock without confirmation', () {
      final before = _lock();
      final r = _run('bump_contract', args: [_commit2]); // stdin is not a terminal
      expect(r.exitCode, 1);
      expect(r.stderr, contains('--yes'));
      expect(_lock(), before);
    });

    test('rejects an unknown ref', () {
      final before = _lock();
      expect(_run('bump_contract', args: ['--yes', 'no-such-ref']).exitCode, 1);
      expect(_lock(), before);
    });
  });
}
