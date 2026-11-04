import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contracts.dart';

void main() {
  for (final c in casesOf(loadVectors('crc32.json'))) {
    test(c['name'] as String, () {
      final data = fromHex(c['hex'] as String);
      final expected = int.parse(c['crc32'] as String, radix: 16);
      expect(crc32(data), expected);

      // Incremental: every split point gives the same result.
      for (var cut = 0; cut <= data.length; cut += data.length ~/ 7 + 1) {
        expect(crc32Update(crc32(data.sublist(0, cut)), data.sublist(cut)), expected);
      }
    });
  }
}
