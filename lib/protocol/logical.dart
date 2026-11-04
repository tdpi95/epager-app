// The contract's logical (JSON) form of a message, as used by the test vectors and the generated
// JSON schemas: {ver, type: NAME, req_id, fields}, bytes as lower-case hex. Useful for tests and
// debug output.
import 'dart:typed_data';

import 'bytes.dart';
import 'codec.dart';
import 'generated/registry.g.dart';
import 'spec.dart';

final Map<String, int> _typeByName = {for (final m in messageSpecs.values) m.name: m.id};

Map<String, Object?> toLogical(Message message) => {
  'ver': message.ver,
  'type': message.name,
  'req_id': message.reqId,
  'fields': _fieldsToLogical(message.fields),
};

Map<String, Object?> _fieldsToLogical(Map<String, Object> fields) =>
    fields.map((name, value) => MapEntry(name, _valueToLogical(value)));

Object? _valueToLogical(Object value) => switch (value) {
  Uint8List() => toHex(value),
  List() => value.map((v) => _valueToLogical(v as Object)).toList(),
  Map() => _fieldsToLogical(value.cast<String, Object>()),
  _ => value,
};

Message messageFromLogical(Map<String, Object?> logical) {
  final typeName = logical['type'] as String;
  final type = _typeByName[typeName];
  if (type == null) throw ArgumentError('unknown message type $typeName');
  final fields = (logical['fields'] as Map? ?? const {}).cast<String, Object?>();
  return Message(
    type,
    ver: logical['ver'] as int? ?? protoMajor,
    reqId: logical['req_id'] as int? ?? 0,
    fields: _fieldsFromLogical(fields, messageSpecs[type]!.fields),
  );
}

Map<String, Object> _fieldsFromLogical(Map<String, Object?> fields, List<FieldSpec> specs) {
  final out = <String, Object>{};
  fields.forEach((name, value) {
    final spec = specs.where((s) => s.name == name).firstOrNull;
    if (spec == null) throw ArgumentError('unknown field $name');
    if (value == null) return;
    out[name] = spec.repeated
        ? (value as List).map((v) => _valueFromLogical(v as Object, spec)).toList()
        : _valueFromLogical(value, spec);
  });
  return out;
}

Object _valueFromLogical(Object value, FieldSpec spec) => switch (spec.type) {
  WireType.bytes => fromHex(value as String),
  WireType.struct => _fieldsFromLogical(
    (value as Map).cast<String, Object?>(),
    structSpecs[spec.struct]!,
  ),
  _ => value,
};
