// Config values (protocol.md §5): `config_entry.value` is the key's value encoded with its type.
import 'dart:convert';
import 'dart:typed_data';

import 'bytes.dart';
import 'codec.dart';
import 'generated/registry.g.dart';
import 'spec.dart';

int? _width(ConfigType type) => switch (type) {
  ConfigType.u8 || ConfigType.boolean => 1,
  ConfigType.u16 || ConfigType.i16 => 2,
  ConfigType.str || ConfigType.bytes => null,
};

/// The status a board of [variant] gives [value] written to [key] in `CONFIG_SET`: `OK`,
/// `UNKNOWN_KEY`, `TYPE_MISMATCH`, `OUT_OF_RANGE`, `TOO_LARGE` or `INVALID_UTF8`.
int checkConfigValue(int key, List<int> value, {required String variant}) {
  final spec = configKeySpecs[key];
  if (spec == null || !spec.appliesTo(variant)) return StatusCode.unknownKey;
  return checkConfigValueForSpec(spec, value);
}

int checkConfigValueForSpec(ConfigKeySpec spec, List<int> value) {
  final width = _width(spec.type);
  if (width != null && value.length != width) return StatusCode.typeMismatch;
  if (spec.type == ConfigType.str || spec.type == ConfigType.bytes) {
    if (spec.maxLen != null && value.length > spec.maxLen!) return StatusCode.tooLarge;
    if (spec.type == ConfigType.bytes) return StatusCode.ok;
    return isValidUtf8(value) ? StatusCode.ok : StatusCode.invalidUtf8;
  }
  final v = _readInt(spec.type, value);
  if (spec.type == ConfigType.boolean) return v <= 1 ? StatusCode.ok : StatusCode.outOfRange;
  final enumSpec = spec.enumName == null ? null : enumSpecs[spec.enumName];
  if (enumSpec != null && !enumSpec.isKnown(v)) return StatusCode.outOfRange;
  if ((spec.min != null && v < spec.min!) || (spec.max != null && v > spec.max!)) {
    return StatusCode.outOfRange;
  }
  return StatusCode.ok;
}

int _readInt(ConfigType type, List<int> value) {
  final d = ByteData.sublistView(Uint8List.fromList(value));
  return switch (type) {
    ConfigType.u8 || ConfigType.boolean => d.getUint8(0),
    ConfigType.u16 => d.getUint16(0, Endian.little),
    ConfigType.i16 => d.getInt16(0, Endian.little),
    ConfigType.str || ConfigType.bytes => throw StateError('not an integer type'),
  };
}

/// Typed value (`int`, `bool` or `String`; a `bytes` value is its lower-case hex, the logical form)
/// of a valid encoded [value]; throws [FormatException] if [checkConfigValueForSpec] would not return `OK`.
Object decodeConfigValue(ConfigKeySpec spec, List<int> value) {
  final status = checkConfigValueForSpec(spec, value);
  if (status != StatusCode.ok) {
    throw FormatException('invalid value for ${spec.name}: ${statusNames[status]}');
  }
  return switch (spec.type) {
    ConfigType.str => utf8.decode(value),
    ConfigType.bytes => toHex(value),
    ConfigType.boolean => value[0] == 1,
    _ => _readInt(spec.type, value),
  };
}

/// Encodes a typed value; throws [ProtocolEncodeException] (with the board's status) if invalid.
Uint8List encodeConfigValue(ConfigKeySpec spec, Object value) {
  final Uint8List bytes;
  switch (spec.type) {
    case ConfigType.str:
      if (value is! String) throw ProtocolEncodeException('${spec.name} needs a String');
      bytes = utf8.encode(value);
    case ConfigType.bytes:
      if (value is! String) throw ProtocolEncodeException('${spec.name} needs a hex String');
      try {
        bytes = fromHex(value);
      } on FormatException {
        throw ProtocolEncodeException('${spec.name}: not a hex string');
      }
    case ConfigType.boolean:
      if (value is! bool) throw ProtocolEncodeException('${spec.name} needs a bool');
      bytes = Uint8List.fromList([value ? 1 : 0]);
    case ConfigType.u8 || ConfigType.u16 || ConfigType.i16:
      if (value is! int) throw ProtocolEncodeException('${spec.name} needs an int');
      final (lo, hi) = switch (spec.type) {
        ConfigType.u8 => (0, 0xFF),
        ConfigType.u16 => (0, 0xFFFF),
        _ => (-0x8000, 0x7FFF),
      };
      if (value < lo || value > hi) {
        throw ProtocolEncodeException(
          '${spec.name}: $value out of range',
          status: StatusCode.outOfRange,
        );
      }
      final d = ByteData(_width(spec.type)!);
      switch (spec.type) {
        case ConfigType.u8:
          d.setUint8(0, value);
        case ConfigType.u16:
          d.setUint16(0, value, Endian.little);
        default:
          d.setInt16(0, value, Endian.little);
      }
      bytes = d.buffer.asUint8List();
  }
  final status = checkConfigValueForSpec(spec, bytes);
  if (status != StatusCode.ok) {
    throw ProtocolEncodeException('${spec.name}: ${statusNames[status]}', status: status);
  }
  return bytes;
}
