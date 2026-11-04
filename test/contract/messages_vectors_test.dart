import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contracts.dart';

final Map<String, int> _statusByName = statusNames.map((k, v) => MapEntry(v, k));

void main() {
  final cases = casesOf(loadVectors('messages.json'));

  test('vector file is not empty', () => expect(cases.length, greaterThan(100)));

  for (final c in cases) {
    test(c['name'] as String, () {
      final result = decodeMessage(fromHex(c['hex'] as String));
      final expected = c['expect'] as String;
      if (expected != 'OK') {
        expect(result, isA<DecodeFailure>());
        expect(statusNames[(result as DecodeFailure).status], expected);
        expect(_statusByName[expected], isNotNull);
        return;
      }
      expect(result, isA<Decoded>(), reason: '$result');
      final message = (result as Decoded).message;
      final logical = c['logical'] as Map<String, dynamic>?;
      if (logical != null) expect(toLogical(message), equals(logical));
      if (c['decode_only'] != true) {
        expect(toHex(encodeMessage(messageFromLogical(logical!))), c['hex']);
      }
    });
  }
}
