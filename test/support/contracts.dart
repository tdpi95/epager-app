// Access to the pinned firmware contracts for tests. The firmware checkout is required: these
// tests fail (never skip) without it, so CI cannot pass by accident.
import 'dart:convert';
import 'dart:io';

/// `$EPAGER_FIRMWARE_DIR`, default `../epager-firmware` (flutter test runs in the package root).
String get firmwareDir {
  final dir = Platform.environment['EPAGER_FIRMWARE_DIR'] ?? '../epager-firmware';
  if (!Directory('$dir/contracts').existsSync()) {
    throw StateError('firmware contracts not found at $dir/contracts (set EPAGER_FIRMWARE_DIR)');
  }
  return dir;
}

String get vectorsDir => '$firmwareDir/contracts/test-vectors';

/// Key/value pairs of contracts.lock.
Map<String, String> readLock() {
  final out = <String, String>{};
  for (final line in File('contracts.lock').readAsLinesSync()) {
    final i = line.indexOf('=');
    if (line.startsWith('#') || i < 0) continue;
    out[line.substring(0, i)] = line.substring(i + 1).trim();
  }
  return out;
}

/// A vector file, checked to belong to the pinned contract version.
Map<String, dynamic> loadVectors(String fileName) {
  final json = jsonDecode(File('$vectorsDir/$fileName').readAsStringSync()) as Map<String, dynamic>;
  final pinned = readLock()['contract_version'];
  if (json['contract_version'] != pinned) {
    throw StateError(
      '$fileName is contract ${json['contract_version']}, contracts.lock pins $pinned',
    );
  }
  return json;
}

List<Map<String, dynamic>> casesOf(Map<String, dynamic> json, [String key = 'cases']) =>
    (json[key] as List).cast<Map<String, dynamic>>();

/// The `dart` executable of the running SDK.
String get dartExecutable {
  final root = Platform.environment['FLUTTER_ROOT'];
  return root != null ? '$root/bin/dart' : 'dart';
}
