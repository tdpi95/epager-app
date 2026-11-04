/// CRC-32 (IEEE 802.3 / zlib: reflected, polynomial 0xEDB88320, init and xorout 0xFFFFFFFF),
/// protocol.md §7.5.
library;

final List<int> _table = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
}, growable: false);

/// Continues a CRC: `crc32Update(crc32(a), b) == crc32(a + b)`.
int crc32Update(int crc, List<int> data, [int start = 0, int? end]) {
  var c = crc ^ 0xFFFFFFFF;
  final stop = end ?? data.length;
  for (var i = start; i < stop; i++) {
    c = _table[(c ^ data[i]) & 0xFF] ^ (c >>> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

int crc32(List<int> data) => crc32Update(0, data);
