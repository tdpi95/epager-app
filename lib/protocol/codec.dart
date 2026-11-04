// Message header + TLV body, protocol.md §2.2-2.4. Table-driven from the generated registry.
//
// Field values: integers → int, bool → bool, str/id/text → String, bytes → Uint8List,
// struct → Map<String, Object>, repeated fields → List<Object> (even with one element).
// Enum values are kept as received; typed views apply the registry fallbacks.
import 'dart:convert';
import 'dart:typed_data';

import 'bytes.dart';
import 'generated/registry.g.dart';
import 'spec.dart';

const int headerLength = 4;
const int _idMaxLen = 32;
const int _idMinLen = 1;
final RegExp _idChars = RegExp(r'^[a-z0-9._-]+$');

class Message {
  Message(this.type, {this.reqId = 0, Map<String, Object>? fields, this.ver = protoMajor})
    : fields = fields ?? <String, Object>{};

  final int ver;
  final int type;
  final int reqId;
  final Map<String, Object> fields;

  /// Null for a type this app does not know (never produced by [decodeMessage]).
  MessageSpec? get spec => messageSpecs[type];

  String get name => spec?.name ?? 'UNKNOWN(0x${type.toRadixString(16)})';

  /// `status` of a response or ERROR, null when absent.
  int? get status => fields['status'] as int?;

  @override
  String toString() => 'Message($name, req_id $reqId, fields: ${fields.keys.join(', ')})';
}

sealed class DecodeResult {
  const DecodeResult();
}

class Decoded extends DecodeResult {
  const Decoded(this.message);
  final Message message;
}

/// A message that failed validation: [status] is the first error in §2.4 order. [type] and
/// [reqId] are set when the 4-byte header was present.
class DecodeFailure extends DecodeResult {
  const DecodeFailure(this.status, {this.type, this.reqId});
  final int status;
  final int? type;
  final int? reqId;

  @override
  String toString() => 'DecodeFailure(${statusNames[status] ?? status})';
}

class _Fail implements Exception {
  const _Fail(this.status);
  final int status;
}

DecodeResult decodeMessage(List<int> bytes) {
  if (bytes.length < headerLength) return const DecodeFailure(StatusCode.malformed);
  final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  final ver = data[0];
  final type = data[1];
  final reqId = data[2] | (data[3] << 8);
  if (ver != protoMajor) {
    return DecodeFailure(StatusCode.unsupportedVersion, type: type, reqId: reqId);
  }
  final spec = messageSpecs[type];
  if (spec == null) return DecodeFailure(StatusCode.unknownMessage, type: type, reqId: reqId);
  try {
    final fields = _decodeBody(data, headerLength, data.length, spec.fields);
    return Decoded(Message(type, reqId: reqId, fields: fields, ver: ver));
  } on _Fail catch (e) {
    return DecodeFailure(e.status, type: type, reqId: reqId);
  }
}

Map<String, Object> _decodeBody(Uint8List data, int start, int end, List<FieldSpec> specs) {
  final out = <String, Object>{};
  var pos = start;
  while (pos < end) {
    if (end - pos < 3) throw const _Fail(StatusCode.malformed);
    final tag = data[pos];
    final len = data[pos + 1] | (data[pos + 2] << 8);
    pos += 3;
    if (tag == 0 || len > end - pos) throw const _Fail(StatusCode.malformed);
    final valueStart = pos;
    pos += len;
    FieldSpec? spec;
    for (final s in specs) {
      if (s.tag == tag) spec = s;
    }
    if (spec == null) continue; // unknown tag: forward compatibility
    if (!spec.repeated && out.containsKey(spec.name)) throw const _Fail(StatusCode.malformed);
    final value = _decodeValue(data, valueStart, len, spec);
    if (spec.repeated) {
      (out.putIfAbsent(spec.name, () => <Object>[]) as List<Object>).add(value);
    } else {
      out[spec.name] = value;
    }
  }
  for (final s in specs) {
    if (s.required && !out.containsKey(s.name)) throw const _Fail(StatusCode.missingField);
  }
  return out;
}

Object _decodeValue(Uint8List data, int start, int len, FieldSpec f) {
  final type = f.type;
  final width = type.fixedWidth;
  if (width != null && len != width) throw const _Fail(StatusCode.malformed);
  final view = ByteData.sublistView(data, start, start + len);
  switch (type) {
    case WireType.boolean:
      final b = data[start];
      if (b > 1) throw const _Fail(StatusCode.malformed);
      return b == 1;
    case WireType.u8 || WireType.u16 || WireType.u32 || WireType.i16 || WireType.i32:
      final v = switch (type) {
        WireType.u8 => view.getUint8(0),
        WireType.u16 => view.getUint16(0, Endian.little),
        WireType.u32 => view.getUint32(0, Endian.little),
        WireType.i16 => view.getInt16(0, Endian.little),
        _ => view.getInt32(0, Endian.little),
      };
      if ((f.min != null && v < f.min!) || (f.max != null && v > f.max!)) {
        throw const _Fail(StatusCode.outOfRange);
      }
      return v;
    case WireType.str || WireType.id || WireType.text || WireType.bytes:
      final maxLen = f.maxLen ?? (type == WireType.id ? _idMaxLen : null);
      final minLen = f.minLen ?? (type == WireType.id ? _idMinLen : 0);
      if (maxLen != null && len > maxLen) throw const _Fail(StatusCode.tooLarge);
      if (len < minLen) throw const _Fail(StatusCode.malformed);
      final raw = Uint8List.sublistView(data, start, start + len);
      if (type == WireType.bytes) return Uint8List.fromList(raw);
      if (type == WireType.text) return utf8.decode(raw, allowMalformed: true);
      if (!isValidUtf8(raw)) throw const _Fail(StatusCode.invalidUtf8);
      final s = utf8.decode(raw);
      if (type == WireType.id && (!_idChars.hasMatch(s) || s.startsWith('.'))) {
        throw const _Fail(StatusCode.invalidId);
      }
      return s;
    case WireType.struct:
      return _decodeBody(data, start, start + len, structSpecs[f.struct]!);
  }
}

// ---------------------------------------------------------------------------------------------

/// The app tried to encode something the contract does not allow.
class ProtocolEncodeException implements Exception {
  ProtocolEncodeException(this.message, {this.status});
  final String message;

  /// Contract status the board would answer with, when known.
  final int? status;

  @override
  String toString() => 'ProtocolEncodeException: $message';
}

/// Encodes [message] (fields in ascending tag order) and validates the result with the decoder,
/// so the app never sends what the board would reject at §2.4.
Uint8List encodeMessage(Message message) {
  final spec = message.spec;
  if (spec == null) throw ProtocolEncodeException('unknown message type ${message.type}');
  if (message.reqId < 0 || message.reqId > 0xFFFF) {
    throw ProtocolEncodeException('req_id out of range: ${message.reqId}');
  }
  final out = BytesBuilder(copy: false)
    ..add([message.ver, message.type, message.reqId & 0xFF, message.reqId >> 8]);
  _encodeBody(out, message.fields, spec.fields, spec.name);
  final bytes = out.takeBytes();
  final check = decodeMessage(bytes);
  if (check is DecodeFailure) {
    throw ProtocolEncodeException(
      '${spec.name} is invalid: ${statusNames[check.status]}',
      status: check.status,
    );
  }
  return bytes;
}

void _encodeBody(
  BytesBuilder out,
  Map<String, Object> fields,
  List<FieldSpec> specs,
  String where,
) {
  for (final name in fields.keys) {
    if (!specs.any((s) => s.name == name)) {
      throw ProtocolEncodeException('$where has no field "$name"');
    }
  }
  final sorted = [...specs]..sort((a, b) => a.tag.compareTo(b.tag));
  for (final f in sorted) {
    final value = fields[f.name];
    if (value == null) continue;
    final values = f.repeated
        ? (value is List
              ? value.cast<Object>()
              : throw ProtocolEncodeException('$where.${f.name} must be a list'))
        : [value];
    for (final v in values) {
      final encoded = _encodeValue(v, f, '$where.${f.name}');
      if (encoded.length > 0xFFFF) throw ProtocolEncodeException('$where.${f.name} is too long');
      out
        ..addByte(f.tag)
        ..addByte(encoded.length & 0xFF)
        ..addByte(encoded.length >> 8)
        ..add(encoded);
    }
  }
}

Uint8List _encodeValue(Object v, FieldSpec f, String where) {
  Never wrong(String expected) => throw ProtocolEncodeException('$where must be $expected');
  switch (f.type) {
    case WireType.boolean:
      return Uint8List.fromList([if (v is bool) (v ? 1 : 0) else wrong('a bool')]);
    case WireType.u8 || WireType.u16 || WireType.u32 || WireType.i16 || WireType.i32:
      if (v is! int) wrong('an int');
      final (lo, hi) = switch (f.type) {
        WireType.u8 => (0, 0xFF),
        WireType.u16 => (0, 0xFFFF),
        WireType.u32 => (0, 0xFFFFFFFF),
        WireType.i16 => (-0x8000, 0x7FFF),
        _ => (-0x80000000, 0x7FFFFFFF),
      };
      if (v < lo || v > hi) {
        throw ProtocolEncodeException(
          '$where: $v does not fit ${f.type.name}',
          status: StatusCode.outOfRange,
        );
      }
      final d = ByteData(f.type.fixedWidth!);
      switch (f.type) {
        case WireType.u8:
          d.setUint8(0, v);
        case WireType.u16:
          d.setUint16(0, v, Endian.little);
        case WireType.u32:
          d.setUint32(0, v, Endian.little);
        case WireType.i16:
          d.setInt16(0, v, Endian.little);
        default:
          d.setInt32(0, v, Endian.little);
      }
      return d.buffer.asUint8List();
    case WireType.str || WireType.id || WireType.text:
      return v is String ? utf8.encode(v) : wrong('a String');
    case WireType.bytes:
      return v is List<int> ? Uint8List.fromList(v) : wrong('bytes');
    case WireType.struct:
      if (v is! Map) wrong('a map');
      final inner = BytesBuilder(copy: false);
      _encodeBody(inner, v.cast<String, Object>(), structSpecs[f.struct]!, where);
      return inner.takeBytes();
  }
}
