// Synthetic ESP-IDF application images for the image check and OTA tests: header, segments (the
// first one starts with esp_app_desc_t), 0xFF padding to a 4096-byte boundary and, when signed, a
// Secure Boot V2 signature sector whose block has a valid CRC and image digest (the RSA key and
// signature bytes are zeros: the app does not verify them, the board does).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:epager_app/protocol/protocol.dart';

const sectorSize = 4096;

Uint8List buildFirmwareImage({
  String version = '0.5.0',
  int payload = 6000,
  bool signed = true,
  int chipId = 9,
  int sigBlock = 0,
  int sigVersion = 0x02,
  int sigHashType = 0,
  bool badCrc = false,
  bool badDigest = false,
}) {
  final out = BytesBuilder();
  final header = ByteData(24)
    ..setUint8(0, 0xE9)
    ..setUint8(1, 2) // segments
    ..setUint8(2, 2)
    ..setUint8(3, 0x2F)
    ..setUint32(4, 0x40375000, Endian.little)
    ..setUint8(8, 0xEE)
    ..setUint16(12, chipId, Endian.little)
    ..setUint16(17, 0xFFFF, Endian.little);
  out.add(header.buffer.asUint8List());

  // Segment 1: esp_app_desc_t (256 bytes).
  final desc = ByteData(256)..setUint32(0, 0xABCD5432, Endian.little);
  final v = utf8.encode(version);
  for (var i = 0; i < v.length && i < 31; i++) {
    desc.setUint8(16 + i, v[i]);
  }
  out
    ..add(_segmentHeader(0x3C000020, 256))
    ..add(desc.buffer.asUint8List())
    // Segment 2: some code-like bytes.
    ..add(_segmentHeader(0x42000020, payload))
    ..add([for (var i = 0; i < payload; i++) (i * 31 + 7) & 0xFF]);
  while (out.length % sectorSize != 0) {
    out.addByte(0xFF);
  }
  final image = out.takeBytes();
  if (!signed) return image;

  final block = Uint8List(1216);
  block
    ..[0] = 0xE7
    ..[1] = sigVersion
    ..[2] = sigHashType;
  final digest = sha256.convert(image).bytes;
  block.setRange(4, 36, digest);
  if (badDigest) block[4] ^= 0xFF;
  final crc = crc32(Uint8List.sublistView(block, 0, 1196)) ^ (badCrc ? 1 : 0);
  ByteData.sublistView(block).setUint32(1196, crc, Endian.little);
  final sector = Uint8List(sectorSize)..fillRange(0, sectorSize, 0xFF);
  sector.setRange(sigBlock * 1216, (sigBlock + 1) * 1216, block);
  return Uint8List.fromList([...image, ...sector]);
}

List<int> _segmentHeader(int address, int length) =>
    (ByteData(8)
          ..setUint32(0, address, Endian.little)
          ..setUint32(4, length, Endian.little))
        .buffer
        .asUint8List();
