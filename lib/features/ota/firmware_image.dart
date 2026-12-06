// The app's first gate before sending a firmware image (AGENTS.md "OTA"): is the file an ESP-IDF
// application image, and does it carry a Secure Boot V2 signature block? The board verifies the
// signature itself (protocol.md §7.4); this check only catches the wrong file early.
//
// Layouts from ESP-IDF v6.0 (`esp_app_format.h`, `esp32s3/rom/secure_boot.h`, espsecure's
// `validate_signature_block`), checked against the firmware's own signed and unsigned builds.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../protocol/protocol.dart';

enum FirmwareImageKind {
  /// An application image with a valid Secure Boot V2 signature block.
  signed,

  /// An application image without one: the board would refuse it (SIGNATURE_INVALID).
  unsigned,

  /// Not an ESP application image at all (wrong file, truncated, corrupt).
  invalid,
}

class FirmwareImageInfo {
  const FirmwareImageInfo(this.kind, {this.chipId, this.appVersion});

  final FirmwareImageKind kind;

  /// `esp_chip_id_t` from the image header (ESP32-S3 = 9), null when [kind] is invalid.
  final int? chipId;

  /// `esp_app_desc_t.version` (the firmware's `version.txt`), null when the image has no app
  /// description.
  final String? appVersion;
}

const _imageMagic = 0xE9;
const _headerLength = 24;
const _segmentHeaderLength = 8;
const _maxSegments = 16;
const _appDescMagic = 0xABCD5432;
const _sectorSize = 4096;
const _sigBlockSize = 1216;
const _sigBlockCrcOffset = 1196;
const _sigBlockMagic = 0xE7;
const _sigVersionRsa = 0x02;
const _sigVersionEcdsa = 0x03;
const _maxSigBlocks = 3;

FirmwareImageInfo checkFirmwareImage(Uint8List file) {
  if (file.length < _headerLength || file[0] != _imageMagic) {
    return const FirmwareImageInfo(FirmwareImageKind.invalid);
  }
  final data = ByteData.sublistView(file);
  final segments = file[1];
  if (segments == 0 || segments > _maxSegments) {
    return const FirmwareImageInfo(FirmwareImageKind.invalid);
  }
  // The segments must fit in the file (before a signature sector, if there is one).
  var end = _headerLength;
  for (var i = 0; i < segments; i++) {
    if (end + _segmentHeaderLength > file.length) {
      return const FirmwareImageInfo(FirmwareImageKind.invalid);
    }
    end += _segmentHeaderLength + data.getUint32(end + 4, Endian.little);
    if (end > file.length) return const FirmwareImageInfo(FirmwareImageKind.invalid);
  }
  final chipId = data.getUint16(12, Endian.little);
  final kind = _hasSignatureBlock(file, end)
      ? FirmwareImageKind.signed
      : FirmwareImageKind.unsigned;
  return FirmwareImageInfo(kind, chipId: chipId, appVersion: _appVersion(file, data));
}

/// espsecure: the file is a whole number of 4096-byte sectors and the last one is the signature
/// sector; a block is valid when its magic, version and CRC match, and its image digest is the
/// SHA-256 of everything before the sector (RSA and ECDSA-SHA-256 blocks).
bool _hasSignatureBlock(Uint8List file, int segmentsEnd) {
  if (file.length % _sectorSize != 0 || file.length - _sectorSize < segmentsEnd) return false;
  final sectorStart = file.length - _sectorSize;
  List<int>? digest;
  for (var n = 0; n < _maxSigBlocks; n++) {
    final block = Uint8List.sublistView(
      file,
      sectorStart + n * _sigBlockSize,
      sectorStart + (n + 1) * _sigBlockSize,
    );
    if (block[0] != _sigBlockMagic) continue;
    if (block[1] != _sigVersionRsa && block[1] != _sigVersionEcdsa) continue;
    final crc = ByteData.sublistView(block).getUint32(_sigBlockCrcOffset, Endian.little);
    if (crc != crc32(Uint8List.sublistView(block, 0, _sigBlockCrcOffset))) continue;
    // ECDSA blocks may use SHA-384 (byte 2 = 1); the board checks those, the app trusts the CRC.
    if (block[1] == _sigVersionEcdsa && block[2] != 0) return true;
    digest ??= sha256.convert(Uint8List.sublistView(file, 0, sectorStart)).bytes;
    if (_equal(Uint8List.sublistView(block, 4, 36), digest)) return true;
  }
  return false;
}

/// `esp_app_desc_t` starts the first segment: magic word, secure_version, 8 reserved bytes, then
/// `version` (32 bytes, NUL-terminated).
String? _appVersion(Uint8List file, ByteData data) {
  const descStart = _headerLength + _segmentHeaderLength;
  const versionStart = descStart + 16;
  if (file.length < versionStart + 32) return null;
  if (data.getUint32(descStart, Endian.little) != _appDescMagic) return null;
  final raw = Uint8List.sublistView(file, versionStart, versionStart + 32);
  final nul = raw.indexOf(0);
  return utf8.decode(nul < 0 ? raw : raw.sublist(0, nul), allowMalformed: true);
}

bool _equal(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
