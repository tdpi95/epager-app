// Shapes of the contract registry (contracts/registry.json, contracts/gatt.json). The values live in
// generated/registry.g.dart, written by tools/codegen/gen_registry.dart; never edit them by hand.

/// Wire types of protocol.md §2.3.
enum WireType {
  u8(1),
  u16(2),
  u32(4),
  i16(2),
  i32(4),
  boolean(1),
  str(null),
  id(null),
  text(null),
  bytes(null),
  struct(null);

  const WireType(this.fixedWidth);

  /// Exact value length for fixed-width types, null for variable-length ones.
  final int? fixedWidth;

  bool get isInteger => this == u8 || this == u16 || this == u32 || this == i16 || this == i32;
}

enum MessageKind { request, response, event, read, error }

/// Characteristic a message travels on (registry `channel`); `any` = Config, Notification or Transfer.
enum Channel { any, config, notification, transfer, status, capabilities }

class FieldSpec {
  const FieldSpec({
    required this.tag,
    required this.name,
    required this.type,
    this.required = false,
    this.repeated = false,
    this.minLen,
    this.maxLen,
    this.min,
    this.max,
    this.struct,
    this.enumName,
    this.bitmask,
  });

  final int tag;
  final String name;
  final WireType type;
  final bool required;
  final bool repeated;
  final int? minLen;
  final int? maxLen;
  final int? min;
  final int? max;

  /// Struct name in [structSpecs] when [type] is [WireType.struct].
  final String? struct;

  /// Enum name in [enumSpecs], or `status` for status codes.
  final String? enumName;
  final String? bitmask;
}

class MessageSpec {
  const MessageSpec({
    required this.id,
    required this.name,
    required this.kind,
    required this.channel,
    required this.fields,
  });

  final int id;
  final String name;
  final MessageKind kind;
  final Channel channel;
  final List<FieldSpec> fields;

  FieldSpec? fieldByTag(int tag) {
    for (final f in fields) {
      if (f.tag == tag) return f;
    }
    return null;
  }

  FieldSpec? fieldByName(String name) {
    for (final f in fields) {
      if (f.name == name) return f;
    }
    return null;
  }
}

class EnumSpec {
  const EnumSpec({required this.name, required this.fallback, required this.values});

  final String name;
  final int fallback;
  final Map<int, String> values;

  bool isKnown(int value) => values.containsKey(value);

  /// Value to act on: unknown values map to the documented fallback (protocol.md §2.3).
  int resolve(int value) => isKnown(value) ? value : fallback;

  String nameOf(int value) => values[resolve(value)]!;
}

enum ConfigType { u8, u16, i16, boolean, str, bytes }

class ConfigKeySpec {
  const ConfigKeySpec({
    required this.id,
    required this.name,
    required this.type,
    required this.defaultValue,
    required this.since,
    this.enumName,
    this.bitmask,
    this.min,
    this.max,
    this.maxLen,
    this.variants,
  });

  final int id;
  final String name;
  final ConfigType type;

  /// `int`, `bool` or `String`, matching [type].
  final Object defaultValue;
  final String since;
  final String? enumName;
  final String? bitmask;
  final int? min;
  final int? max;
  final int? maxLen;

  /// Variant names the key applies to; null = every variant.
  final List<String>? variants;

  bool appliesTo(String variant) => variants == null || variants!.contains(variant);
}
