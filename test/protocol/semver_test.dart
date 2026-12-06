import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SemVer v(String s) => SemVer.tryParse(s)!;

  test('precedence follows semver 2.0', () {
    const ordered = [
      '1.0.0-alpha',
      '1.0.0-alpha.1',
      '1.0.0-alpha.beta',
      '1.0.0-beta',
      '1.0.0-beta.2',
      '1.0.0-beta.11',
      '1.0.0-rc.1',
      '1.0.0',
      '1.0.1',
      '1.2.0',
      '1.10.0',
      '2.0.0',
    ];
    for (var i = 0; i + 1 < ordered.length; i++) {
      expect(
        v(ordered[i]) < v(ordered[i + 1]),
        isTrue,
        reason: '${ordered[i]} < ${ordered[i + 1]}',
      );
      expect(v(ordered[i + 1]) > v(ordered[i]), isTrue);
    }
  });

  test('build metadata is ignored', () {
    expect(v('0.2.0+dirty').compareTo(v('0.2.0')), 0);
    expect(v('0.2.0+dirty').toString(), '0.2.0');
  });

  test('rejects malformed versions', () {
    for (final s in ['dev', '1.0', '01.0.0', '1.0.0-', '1.0.0-01', 'v1.0.0', '']) {
      expect(SemVer.tryParse(s), isNull, reason: s);
    }
  });
}
