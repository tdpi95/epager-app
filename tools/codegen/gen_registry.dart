// Generates lib/protocol/generated/registry.g.dart from the pinned firmware contracts
// (contracts/registry.json, contracts/gatt.json, contracts/CONTRACT_VERSION).
//
// Usage: dart run tools/codegen/gen_registry.dart [--firmware DIR] [--out FILE] [--check]
//   --firmware  firmware checkout (default: $EPAGER_FIRMWARE_DIR or ../epager-firmware)
//   --out       output file (default: lib/protocol/generated/registry.g.dart)
//   --check     do not write; exit 1 if the output file differs from what would be generated
//
// The output is formatted with `dart format`. Unknown registry shapes (a new wire type, message kind,
// channel or config type) stop the generator: they need code changes, not just regeneration.
import 'dart:convert';
import 'dart:io';

const _defaultOut = 'lib/protocol/generated/registry.g.dart';

Future<void> main(List<String> args) async {
  final appRoot = File.fromUri(Platform.script).parent.parent.parent.path;
  var firmware = Platform.environment['EPAGER_FIRMWARE_DIR'] ?? '$appRoot/../epager-firmware';
  var out = '$appRoot/$_defaultOut';
  var check = false;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--firmware':
        firmware = args[++i];
      case '--out':
        out = args[++i];
      case '--check':
        check = true;
      default:
        stderr.writeln('gen_registry: unknown argument ${args[i]}');
        exit(2);
    }
  }

  final contracts = '$firmware/contracts';
  final registry = _readJson('$contracts/registry.json');
  final gatt = _readJson('$contracts/gatt.json');
  final version = File('$contracts/CONTRACT_VERSION').readAsStringSync().trim();
  final source = generate(registry, gatt, version);

  final tmp = Directory.systemTemp.createTempSync('gen_registry_');
  try {
    final tmpFile = File('${tmp.path}/registry.g.dart')..writeAsStringSync(source);
    await _format(tmpFile.path, appRoot);
    final formatted = tmpFile.readAsStringSync();
    final target = File(out);
    if (check) {
      if (!target.existsSync() || target.readAsStringSync() != formatted) {
        stderr.writeln(
          'gen_registry: $out is out of date; run dart run tools/codegen/gen_registry.dart',
        );
        exit(1);
      }
      stdout.writeln('gen_registry: $out is up to date (contract $version)');
    } else {
      target.parent.createSync(recursive: true);
      target.writeAsStringSync(formatted);
      stdout.writeln('gen_registry: wrote $out (contract $version)');
    }
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Map<String, dynamic> _readJson(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// Formats with the SDK's formatter, using this repo's analysis_options.yaml (page width).
Future<void> _format(String path, String appRoot) async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  final dart = flutterRoot != null ? '$flutterRoot/bin/dart' : 'dart';
  // The temporary file is outside the repo, so pass the repo's page width explicitly.
  final page = _pageWidth('$appRoot/analysis_options.yaml');
  final result = await Process.run(dart, ['format', '--page-width', '$page', path]);
  if (result.exitCode != 0) {
    throw StateError('dart format failed: ${result.stderr}');
  }
}

int _pageWidth(String analysisOptions) {
  final match = RegExp(r'page_width:\s*(\d+)').firstMatch(File(analysisOptions).readAsStringSync());
  return match == null ? 80 : int.parse(match.group(1)!);
}

// ---------------------------------------------------------------------------------------------

const _reserved = {
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'default',
  'do',
  'else',
  'enum',
  'export',
  'extends',
  'external',
  'false',
  'final',
  'finally',
  'for',
  'if',
  'implements',
  'import',
  'in',
  'is',
  'new',
  'null',
  'return',
  'super',
  'switch',
  'this',
  'throw',
  'true',
  'try',
  'var',
  'void',
  'while',
  'with',
  'yield',
};

String _camel(String name) {
  final parts = name.toLowerCase().split(RegExp(r'[._\-]')).where((p) => p.isNotEmpty).toList();
  final s = parts.first + parts.skip(1).map((p) => p[0].toUpperCase() + p.substring(1)).join();
  return _reserved.contains(s) ? '${s}_' : s;
}

String _pascal(String name) {
  final c = _camel(name).replaceAll('_', '');
  return c[0].toUpperCase() + c.substring(1);
}

String _str(String s) =>
    "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

String _hex(int v, [int width = 2]) => '0x${v.toRadixString(16).padLeft(width, '0')}';

const _wireTypes = {
  'u8': 'u8',
  'u16': 'u16',
  'u32': 'u32',
  'i16': 'i16',
  'i32': 'i32',
  'bool': 'boolean',
  'str': 'str',
  'id': 'id',
  'text': 'text',
  'bytes': 'bytes',
  'struct': 'struct',
};
const _configTypes = {
  'u8': 'u8',
  'u16': 'u16',
  'i16': 'i16',
  'bool': 'boolean',
  'str': 'str',
  'bytes': 'bytes',
};
const _kinds = {'request', 'response', 'event', 'read', 'error'};
const _channels = {'any', 'config', 'notification', 'transfer', 'status', 'capabilities'};

Never _unknown(String what, String value) =>
    throw StateError('unknown $what "$value" in the registry: update the codec first');

String _known(Map<String, String> table, String value, String what) =>
    table[value] ?? _unknown(what, value);

String generate(Map<String, dynamic> r, Map<String, dynamic> gatt, String contractVersion) {
  final b = StringBuffer()
    ..writeln('// GENERATED by tools/codegen/gen_registry.dart from epager-firmware contracts')
    ..writeln(
      '// (registry.json, gatt.json, CONTRACT_VERSION $contractVersion). Do not edit by hand.',
    )
    ..writeln('// ignore_for_file: constant_identifier_names')
    ..writeln()
    ..writeln("import '../spec.dart';")
    ..writeln()
    ..writeln('/// CONTRACT_VERSION this app was generated from.')
    ..writeln('const String contractVersion = ${_str(contractVersion)};')
    ..writeln()
    ..writeln('/// Protocol major version carried in every message header (`ver`).')
    ..writeln('const int protoMajor = ${r['proto_major']};')
    ..writeln();

  // Limits.
  b.writeln('abstract final class Limits {');
  (r['limits'] as Map<String, dynamic>).forEach((k, v) {
    b.writeln('  static const int ${_camel(k)} = $v;');
  });
  b
    ..writeln('}')
    ..writeln();

  // Status codes.
  final statuses = (r['status_codes'] as List).cast<Map<String, dynamic>>();
  b.writeln('abstract final class StatusCode {');
  for (final s in statuses) {
    b.writeln('  /// ${s['description']}');
    b.writeln('  static const int ${_camel(s['name'] as String)} = ${s['id']};');
  }
  b
    ..writeln('}')
    ..writeln()
    ..writeln('const Map<int, String> statusNames = {');
  for (final s in statuses) {
    b.writeln("  ${s['id']}: ${_str(s['name'] as String)},");
  }
  b
    ..writeln('};')
    ..writeln();

  // Message types.
  final messages = (r['messages'] as List).cast<Map<String, dynamic>>();
  b.writeln('abstract final class MsgType {');
  for (final m in messages) {
    b.writeln('  static const int ${_camel(m['name'] as String)} = ${_hex(m['id'] as int)};');
  }
  b
    ..writeln('}')
    ..writeln();

  // Enums.
  final enums = (r['enums'] as Map<String, dynamic>).cast<String, Map<String, dynamic>>();
  enums.forEach((name, e) {
    b.writeln('abstract final class ${_pascal(name)} {');
    for (final v in (e['values'] as List).cast<Map<String, dynamic>>()) {
      b.writeln('  static const int ${_camel(v['name'] as String)} = ${v['value']};');
    }
    b
      ..writeln('}')
      ..writeln();
  });
  b.writeln('const Map<String, EnumSpec> enumSpecs = {');
  enums.forEach((name, e) {
    final values = (e['values'] as List)
        .cast<Map<String, dynamic>>()
        .map((v) => "${v['value']}: ${_str(v['name'] as String)}")
        .join(', ');
    b.writeln(
      "  ${_str(name)}: EnumSpec(name: ${_str(name)}, fallback: ${e['fallback']}, values: {$values}),",
    );
  });
  b
    ..writeln('};')
    ..writeln();

  // Bitmasks.
  final bitmasks = (r['bitmasks'] as Map<String, dynamic>).cast<String, List<dynamic>>();
  bitmasks.forEach((name, bits) {
    b.writeln('abstract final class ${_pascal(name)} {');
    for (final bit in bits.cast<Map<String, dynamic>>()) {
      b.writeln('  static const int ${_camel(bit['name'] as String)} = 1 << ${bit['bit']};');
    }
    b
      ..writeln('}')
      ..writeln();
  });
  b.writeln('/// Bit number → name, per bitmask.');
  b.writeln('const Map<String, Map<int, String>> bitmaskSpecs = {');
  bitmasks.forEach((name, bits) {
    final entries = bits
        .cast<Map<String, dynamic>>()
        .map((bit) => "${bit['bit']}: ${_str(bit['name'] as String)}")
        .join(', ');
    b.writeln('  ${_str(name)}: {$entries},');
  });
  b
    ..writeln('};')
    ..writeln();

  // Structs and messages.
  String field(Map<String, dynamic> f) {
    final parts = <String>[
      'tag: ${f['tag']}',
      'name: ${_str(f['name'] as String)}',
      'type: WireType.${_known(_wireTypes, f['type'] as String, 'wire type')}',
      if (f['required'] == true) 'required: true',
      if (f['repeated'] == true) 'repeated: true',
      if (f['min_len'] != null) 'minLen: ${f['min_len']}',
      if (f['max_len'] != null) 'maxLen: ${f['max_len']}',
      if (f['min'] != null) 'min: ${f['min']}',
      if (f['max'] != null) 'max: ${f['max']}',
      if (f['struct'] != null) 'struct: ${_str(f['struct'] as String)}',
      if (f['enum'] != null) 'enumName: ${_str(f['enum'] as String)}',
      if (f['bitmask'] != null) 'bitmask: ${_str(f['bitmask'] as String)}',
    ];
    return 'FieldSpec(${parts.join(', ')})';
  }

  final structs = (r['structs'] as Map<String, dynamic>).cast<String, Map<String, dynamic>>();
  b.writeln('const Map<String, List<FieldSpec>> structSpecs = {');
  structs.forEach((name, s) {
    b.writeln('  ${_str(name)}: [');
    for (final f in (s['fields'] as List).cast<Map<String, dynamic>>()) {
      b.writeln('    ${field(f)},');
    }
    b.writeln('  ],');
  });
  b
    ..writeln('};')
    ..writeln();

  b.writeln('const Map<int, MessageSpec> messageSpecs = {');
  for (final m in messages) {
    final kind = m['kind'] as String;
    final channel = m['channel'] as String;
    if (!_kinds.contains(kind)) _unknown('message kind', kind);
    if (!_channels.contains(channel)) _unknown('channel', channel);
    b
      ..writeln('  ${_hex(m['id'] as int)}: MessageSpec(')
      ..writeln('    id: ${_hex(m['id'] as int)},')
      ..writeln('    name: ${_str(m['name'] as String)},')
      ..writeln('    kind: MessageKind.$kind,')
      ..writeln('    channel: Channel.$channel,')
      ..writeln('    fields: [');
    for (final f in (m['fields'] as List).cast<Map<String, dynamic>>()) {
      b.writeln('      ${field(f)},');
    }
    b
      ..writeln('    ],')
      ..writeln('  ),');
  }
  b
    ..writeln('};')
    ..writeln();

  // Config keys.
  final keys = (r['config_keys'] as List).cast<Map<String, dynamic>>();
  b.writeln('abstract final class ConfigKey {');
  for (final k in keys) {
    b.writeln('  /// ${k['description']}');
    b.writeln('  static const int ${_camel(k['name'] as String)} = ${k['id']};');
  }
  b
    ..writeln('}')
    ..writeln()
    ..writeln('const Map<int, ConfigKeySpec> configKeySpecs = {');
  for (final k in keys) {
    final type = _known(_configTypes, k['type'] as String, 'config type');
    final def = k['default'];
    final defSrc = def is String ? _str(def) : '$def';
    final variants = k['variants'] as List?;
    final parts = <String>[
      'id: ${k['id']}',
      'name: ${_str(k['name'] as String)}',
      'type: ConfigType.$type',
      'defaultValue: $defSrc',
      'since: ${_str(k['since'] as String)}',
      if (k['enum'] != null) 'enumName: ${_str(k['enum'] as String)}',
      if (k['bitmask'] != null) 'bitmask: ${_str(k['bitmask'] as String)}',
      if (k['min'] != null) 'min: ${k['min']}',
      if (k['max'] != null) 'max: ${k['max']}',
      if (k['max_len'] != null) 'maxLen: ${k['max_len']}',
      if (variants != null) 'variants: [${variants.map((v) => _str(v as String)).join(', ')}]',
    ];
    b.writeln('  ${k['id']}: ConfigKeySpec(${parts.join(', ')}),');
  }
  b
    ..writeln('};')
    ..writeln();

  // GATT.
  final limits = r['limits'] as Map<String, dynamic>;
  final service = gatt['service'] as Map<String, dynamic>;
  String uuid16(String hex) =>
      '0000${hex.substring(2).toLowerCase().padLeft(4, '0')}-0000-1000-8000-00805f9b34fb';
  final standard = (gatt['standard_services'] as List).cast<Map<String, dynamic>>();
  final ancs = gatt['ancs'] as Map<String, dynamic>;

  b
    ..writeln(
      '/// 128-bit UUIDs (lower case). Standard 16-bit UUIDs are expanded with the Bluetooth base.',
    )
    ..writeln('abstract final class GattUuid {')
    ..writeln(
      '  static const String service = ${_str((service['uuid'] as String).toLowerCase())};',
    );
  for (final s in standard) {
    b.writeln(
      '  static const String ${_camel(s['name'] as String)}Service = ${_str(uuid16(s['uuid16'] as String))};',
    );
    for (final c in (s['characteristics'] as List).cast<Map<String, dynamic>>()) {
      b.writeln(
        '  static const String ${_camel(c['name'] as String)} = ${_str(uuid16(c['uuid16'] as String))};',
      );
    }
  }
  b
    ..writeln(
      '  static const String ancsService = ${_str((ancs['service'] as String).toLowerCase())};',
    )
    ..writeln('}')
    ..writeln()
    ..writeln(
      '/// Characteristics the app talks to; `charId` is the TCP transport id (protocol.md §10).',
    )
    ..writeln('enum BoardChar {');
  final chars = <String>[];
  for (final c in (service['characteristics'] as List).cast<Map<String, dynamic>>()) {
    final max = limits[c['max_message_limit']];
    chars.add(
      '  ${_camel(c['name'] as String)}(charId: ${c['char_id']}, '
      'uuid: ${_str((c['uuid'] as String).toLowerCase())}, maxMessage: $max)',
    );
  }
  for (final s in standard) {
    for (final c in (s['characteristics'] as List).cast<Map<String, dynamic>>()) {
      if (c['char_id'] == null) continue;
      chars.add(
        '  ${_camel(c['name'] as String)}(charId: ${c['char_id']}, '
        'uuid: ${_str(uuid16(c['uuid16'] as String))}, maxMessage: 1)',
      );
    }
  }
  b
    ..writeln('${chars.join(',\n')};')
    ..writeln()
    ..writeln(
      '  const BoardChar({required this.charId, required this.uuid, required this.maxMessage});',
    )
    ..writeln()
    ..writeln('  final int charId;')
    ..writeln('  final String uuid;')
    ..writeln()
    ..writeln('  /// Largest reassembled message (registry limits); 1 byte for Battery Level.')
    ..writeln('  final int maxMessage;')
    ..writeln('}');

  return b.toString();
}
