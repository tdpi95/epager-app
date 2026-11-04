import 'dart:convert';
import 'dart:typed_data';

/// Lower-case hex, the logical form of `bytes` fields in the contract vectors.
String toHex(List<int> bytes) {
  final b = StringBuffer();
  for (final v in bytes) {
    b.write(v.toRadixString(16).padLeft(2, '0'));
  }
  return b.toString();
}

Uint8List fromHex(String hex) {
  if (hex.length.isOdd) throw FormatException('odd-length hex string', hex);
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(2 * i, 2 * i + 2), radix: 16);
  }
  return out;
}

/// Strict UTF-8 check (RFC 3629): rejects overlong forms, surrogates, code points above U+10FFFF
/// and truncated sequences. Used for `str` and `id` fields (protocol.md §2.3).
bool isValidUtf8(List<int> bytes) {
  var i = 0;
  while (i < bytes.length) {
    final b0 = bytes[i];
    if (b0 < 0x80) {
      i++;
      continue;
    }
    int need;
    int lo = 0x80, hi = 0xBF; // allowed range of the second byte
    if (b0 >= 0xC2 && b0 <= 0xDF) {
      need = 1;
    } else if (b0 >= 0xE0 && b0 <= 0xEF) {
      need = 2;
      if (b0 == 0xE0) lo = 0xA0; // overlong
      if (b0 == 0xED) hi = 0x9F; // surrogates
    } else if (b0 >= 0xF0 && b0 <= 0xF4) {
      need = 3;
      if (b0 == 0xF0) lo = 0x90; // overlong
      if (b0 == 0xF4) hi = 0x8F; // above U+10FFFF
    } else {
      return false; // continuation byte, C0/C1 or F5..FF as a lead byte
    }
    if (i + need >= bytes.length) return false; // truncated sequence
    final b1 = bytes[i + 1];
    if (b1 < lo || b1 > hi) return false;
    for (var k = 2; k <= need; k++) {
      final bk = bytes[i + k];
      if (bk < 0x80 || bk > 0xBF) return false;
    }
    i += need + 1;
  }
  return true;
}

/// UTF-8 bytes of [text] cut to at most [maxBytes] on a code point boundary (protocol.md §6.1:
/// the app truncates `text` fields to their `max_len` before sending).
Uint8List truncateUtf8(String text, int maxBytes) {
  final bytes = utf8.encode(text);
  if (bytes.length <= maxBytes) return bytes;
  var end = maxBytes;
  // Step back over continuation bytes so the cut lands before a lead byte.
  while (end > 0 && (bytes[end] & 0xC0) == 0x80) {
    end--;
  }
  return Uint8List.sublistView(bytes, 0, end);
}
