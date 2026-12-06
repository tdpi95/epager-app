// Fakes for the OTA flow: a firmware source serving one image, and the phone's battery.
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:epager_app/features/assets/asset_transfer.dart';
import 'package:epager_app/features/ota/firmware_source.dart';
import 'package:epager_app/features/ota/phone_battery.dart';
import 'package:epager_app/protocol/protocol.dart';

class FakeSource implements FirmwareSource {
  FakeSource(this.image, {this.version = '0.5.0', this.boardId = 'test_board'});

  Uint8List image;
  String version;
  String boardId;
  FirmwareFetchException? fetchError;
  final List<bool> fetches = [];

  Map<String, Object?> get manifest => {
    'manifest_version': 1,
    'version': version,
    'contract_version': contractVersion,
    'images': [
      {
        'board_id': boardId,
        'variant': 'paper',
        'file': 'epager-$boardId-$version.bin',
        'size': image.length,
        'sha256': sha256.convert(image).toString(),
      },
    ],
    'notes_url': 'https://example.com/notes',
  };

  @override
  Future<Object?> fetchManifest({required bool includePrereleases}) async {
    fetches.add(includePrereleases);
    if (fetchError case final e?) throw e;
    return manifest;
  }

  @override
  Future<Uint8List> download(
    ReleaseManifest manifest,
    ReleaseImage image, {
    TransferProgress? onProgress,
  }) async {
    onProgress?.call(this.image.length, this.image.length);
    return this.image;
  }
}

class FakeBattery implements PhoneBattery {
  PhoneBatteryReading reading = const PhoneBatteryReading(level: 80);

  @override
  Future<PhoneBatteryReading> read() async => reading;
}
