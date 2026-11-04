import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contracts.dart';

void main() {
  final vectors = loadVectors('segments.json');

  group('split', () {
    for (final c in casesOf(vectors, 'split')) {
      test(c['name'] as String, () {
        final segments = splitMessage(fromHex(c['message'] as String), c['max_segment'] as int);
        expect(segments.map(toHex).toList(), c['segments']);
      });
    }
  });

  group('reassemble', () {
    for (final c in casesOf(vectors, 'reassemble')) {
      test(c['name'] as String, () {
        final r = Reassembler(c['max_message'] as int);
        final events = [
          for (final s in (c['segments'] as List).cast<String>()) ...r.add(fromHex(s)),
        ];
        final actual = [
          for (final e in events)
            switch (e) {
              ReassembledMessage(:final bytes) => {'message': toHex(bytes)},
              ReassemblyError(:final status) => {'error': statusNames[status]},
            },
        ];
        expect(actual, equals(c['events']));
      });
    }
  });
}
