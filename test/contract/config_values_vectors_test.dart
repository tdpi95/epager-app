import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contracts.dart';

void main() {
  final cases = casesOf(loadVectors('config_values.json'));

  for (final c in cases) {
    test(c['name'] as String, () {
      final key = c['key'] as int;
      final bytes = fromHex(c['value_hex'] as String);
      final status = checkConfigValue(key, bytes, variant: c['variant'] as String);
      expect(statusNames[status], c['expect']);

      if (c['expect'] == 'OK') {
        final spec = configKeySpecs[key]!;
        expect(decodeConfigValue(spec, bytes), c['value']);
        expect(toHex(encodeConfigValue(spec, c['value'] as Object)), c['value_hex']);
        if ((c['name'] as String).startsWith('default_')) expect(spec.defaultValue, c['value']);
      }
    });
  }
}
