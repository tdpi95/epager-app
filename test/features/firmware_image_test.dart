// The app's image check (ESP application image + Secure Boot V2 signature block).
import 'dart:typed_data';

import 'package:epager_app/features/ota/firmware_image.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/firmware_images.dart';

void main() {
  test('a signed image: kind, chip and the version from its app description', () {
    final info = checkFirmwareImage(buildFirmwareImage(version: '0.5.0-rc.1'));
    expect(info.kind, FirmwareImageKind.signed);
    expect(info.chipId, 9);
    expect(info.appVersion, '0.5.0-rc.1');
  });

  test('without a signature sector it is unsigned (still an image)', () {
    final info = checkFirmwareImage(buildFirmwareImage(signed: false));
    expect(info.kind, FirmwareImageKind.unsigned);
    expect(info.appVersion, '0.5.0');
  });

  test('a block with a wrong CRC or image digest does not count', () {
    expect(checkFirmwareImage(buildFirmwareImage(badCrc: true)).kind, FirmwareImageKind.unsigned);
    expect(
      checkFirmwareImage(buildFirmwareImage(badDigest: true)).kind,
      FirmwareImageKind.unsigned,
    );
  });

  test('a valid block in the second or third slot is enough', () {
    expect(checkFirmwareImage(buildFirmwareImage(sigBlock: 2)).kind, FirmwareImageKind.signed);
  });

  test('ECDSA blocks: SHA-256 digests are checked, SHA-384 ones rely on the CRC', () {
    expect(checkFirmwareImage(buildFirmwareImage(sigVersion: 0x03)).kind, FirmwareImageKind.signed);
    expect(
      checkFirmwareImage(buildFirmwareImage(sigVersion: 0x03, badDigest: true)).kind,
      FirmwareImageKind.unsigned,
    );
    expect(
      checkFirmwareImage(buildFirmwareImage(sigVersion: 0x03, sigHashType: 1, badDigest: true))
          .kind,
      FirmwareImageKind.signed,
    );
  });

  test('an unknown block version is not a signature', () {
    expect(
      checkFirmwareImage(buildFirmwareImage(sigVersion: 0x01)).kind,
      FirmwareImageKind.unsigned,
    );
  });

  test('not an application image', () {
    expect(checkFirmwareImage(Uint8List(0)).kind, FirmwareImageKind.invalid);
    final wrongMagic = buildFirmwareImage()..[0] = 0xE8;
    expect(checkFirmwareImage(wrongMagic).kind, FirmwareImageKind.invalid);
    final noSegments = buildFirmwareImage()..[1] = 0;
    expect(checkFirmwareImage(noSegments).kind, FirmwareImageKind.invalid);
  });

  test('segments running past the end of the file are invalid', () {
    final image = buildFirmwareImage(signed: false);
    expect(
      checkFirmwareImage(Uint8List.sublistView(image, 0, 24 + 8 + 256 + 8 + 100)).kind,
      FirmwareImageKind.invalid,
    );
  });

  test('an image without an app description has no version', () {
    final image = buildFirmwareImage()..[32] = 0;
    final info = checkFirmwareImage(image);
    expect(info.appVersion, isNull);
  });
}
