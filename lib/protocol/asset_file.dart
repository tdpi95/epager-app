// Asset container and contract-level packing (contracts/asset-formats.md). Image conversion
// (scaling, dithering) is app code and lives with the assets feature.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bytes.dart';

const int assetHeaderLength = 16;
const int assetHeaderVersion = 1;
const List<int> _magic = [0x45, 0x53, 0x50, 0x41]; // "ESPA"

/// A complete asset file: the 16-byte little-endian header followed by [payload].
Uint8List buildAssetFile({
  required int assetType,
  required int format,
  required int width,
  required int height,
  required List<int> payload,
}) {
  final file = Uint8List(assetHeaderLength + payload.length);
  final d = ByteData.sublistView(file);
  file.setRange(0, 4, _magic);
  d
    ..setUint8(4, assetHeaderVersion)
    ..setUint8(5, assetType)
    ..setUint8(6, format)
    ..setUint8(7, 0) // flags: must be 0 in this version
    ..setUint16(8, width, Endian.little)
    ..setUint16(10, height, Endian.little)
    ..setUint32(12, payload.length, Endian.little);
  file.setRange(assetHeaderLength, file.length, payload);
  return file;
}

/// `mono1` payload: rows top to bottom, `ceil(width / 8)` bytes per row, MSB = leftmost pixel,
/// bit 1 = white, bit 0 = black, row padding bits 0.
Uint8List packMono1(int width, int height, bool Function(int x, int y) isBlack) {
  final stride = (width + 7) ~/ 8;
  final out = Uint8List(stride * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (!isBlack(x, y)) out[y * stride + x ~/ 8] |= 0x80 >> (x % 8);
    }
  }
  return out;
}

/// `rgb565a8` payload (asset-formats.md): an RGB565 plane (little-endian, top 5/6/5 bits of each
/// 8-bit channel) then an alpha plane, both rows top to bottom with no padding. [pixelAt] returns
/// `(r, g, b, a)` for the pixel at (x, y); the colour of a fully transparent pixel is ignored by
/// the board.
Uint8List packRgb565a8(int width, int height, (int, int, int, int) Function(int x, int y) pixelAt) {
  final count = width * height;
  final out = Uint8List(count * 3);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final (r, g, b, a) = pixelAt(x, y);
      final i = y * width + x;
      final rgb = ((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3);
      out[i * 2] = rgb & 0xFF;
      out[i * 2 + 1] = rgb >> 8;
      out[count * 2 + i] = a;
    }
  }
  return out;
}

/// Asset id of an app's notification icon: lower-case hex of the first 16 bytes of
/// SHA-256(UTF-8 app id), with the app id exactly as the board reports it (no case folding).
String appIconId(String appId) => toHex(sha256.convert(utf8.encode(appId)).bytes.sublist(0, 16));
