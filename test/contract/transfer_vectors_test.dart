// transfer.json, app side: every request encodes byte-exact and every board message decodes to its
// logical form. As a cross-check of CRC-32 and SHA-256, the file bytes sent in each scenario are
// rebuilt from the chunks and must match XFER_BEGIN's crc32/sha256 whenever XFER_FINISH succeeds.
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contracts.dart';

Message _roundTrip(Map<String, dynamic> step) {
  final hex = step['hex'] as String;
  final logical = step['logical'] as Map<String, dynamic>;
  expect(toHex(encodeMessage(messageFromLogical(logical))), hex);
  final decoded = decodeMessage(fromHex(hex));
  expect(decoded, isA<Decoded>(), reason: '$decoded');
  final message = (decoded as Decoded).message;
  expect(toLogical(message), equals(logical));
  return message;
}

class _File {
  _File(int size, this.crc, this.sha) : bytes = Uint8List(size);
  final Uint8List bytes;
  final int crc;
  final String sha;
}

void main() {
  final vectors = loadVectors('transfer.json');
  final scenarios = casesOf(vectors, 'scenarios');
  var verifiedFinishes = 0;

  test('vector file is not empty', () => expect(scenarios.length, greaterThan(20)));

  for (final s in scenarios) {
    test(s['name'] as String, () {
      final files = <String, _File>{};
      final handles = <int, _File>{};
      _File? begun;

      for (final step in (s['steps'] as List).cast<Map<String, dynamic>>()) {
        if (step['op'] != 'request') continue; // disconnect, reboot, set_battery: board side
        final request = _roundTrip(step);
        final answers = [
          for (final e in (step['expect'] as List)) _roundTrip(e as Map<String, dynamic>),
        ];
        final f = request.fields;

        switch (request.type) {
          case MsgType.xferBegin:
            final sha = toHex(f['sha256']! as Uint8List);
            final key =
                '${f['kind']}/${f['asset_type']}/${f['id']}/${f['size']}/${f['crc32']}/$sha';
            begun = files.putIfAbsent(key, () => _File(f['size']! as int, f['crc32']! as int, sha));
            final rsp = answers.single;
            if (rsp.status == StatusCode.ok) handles[rsp.fields['handle']! as int] = begun;
          case MsgType.xferChunk:
            final file = handles[f['handle']];
            final data = f['data']! as Uint8List;
            final offset = f['offset']! as int;
            final rejected = answers.any((a) => a.status != StatusCode.ok);
            if (file != null && !rejected && offset + data.length <= file.bytes.length) {
              file.bytes.setRange(offset, offset + data.length, data);
            }
          case MsgType.xferFinish:
            final file = handles[f['handle']];
            if (file != null && answers.single.status == StatusCode.ok) {
              expect(crc32(file.bytes), file.crc, reason: 'crc32 of the sent file');
              expect(
                sha256.convert(file.bytes).toString(),
                file.sha,
                reason: 'sha256 of the sent file',
              );
              verifiedFinishes++;
            }
        }
      }
      expect(begun == null || files.isNotEmpty, isTrue);
    });
  }

  tearDownAll(() => expect(verifiedFinishes, greaterThan(5), reason: 'integrity cross-check ran'));
}
