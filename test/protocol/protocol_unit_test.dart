// Behaviour the contract vectors do not cover: encoder refusals, enum fallbacks in typed views,
// compatibility rules, UTF-8 helpers and segment round trips.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

Message _decode(List<int> bytes) => (decodeMessage(bytes) as Decoded).message;

Uint8List _capabilities({required int variant, int features = 0, String version = '0.6.0'}) =>
    encodeMessage(
      Message(
        MsgType.capabilities,
        fields: {
          'contract_version': version,
          'device_name': 'ePager-1A2B',
          'board_id': 'test_board',
          'variant': variant,
          'firmware_version': '0.1.0',
          'display': {
            'type': 7,
            'width': 240,
            'height': 280,
            'color_depth': 16,
            'refresh_class': 2,
          },
          'features': features,
          'transports': 1,
          'asset_support': [
            {
              'asset_type': AssetType.appIcon,
              'format': AssetFormat.mono1,
              'max_size': 88,
              'width': 24,
              'height': 24,
            },
            {'asset_type': AssetType.background, 'format': AssetFormat.rgb565, 'max_size': 134416},
          ],
        },
      ),
    );

void main() {
  group('encodeMessage refuses what the board would reject', () {
    test('unknown field name', () {
      expect(
        () => encodeMessage(Message(MsgType.ping, fields: {'nope': 1})),
        throwsA(isA<ProtocolEncodeException>()),
      );
    });

    test('integer that does not fit the wire type', () {
      expect(
        () => encodeMessage(Message(MsgType.xferStatus, fields: {'handle': 256})),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.outOfRange),
        ),
      );
    });

    test('value outside the registry min/max', () {
      expect(
        () => encodeMessage(Message(MsgType.timeSync, fields: {'utc_s': 0, 'tz_offset_min': 841})),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.outOfRange),
        ),
      );
    });

    test('text longer than max_len (the app must truncate first)', () {
      final post = Message(
        MsgType.notifPost,
        fields: {'key': 'k', 'app_id': 'a', 'body': 'x' * 1025},
      );
      expect(
        () => encodeMessage(post),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.tooLarge),
        ),
      );
    });

    test('missing required field', () {
      expect(
        () => encodeMessage(Message(MsgType.notifPost, fields: {'key': 'k'})),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.missingField),
        ),
      );
    });

    test('invalid id', () {
      expect(
        () => encodeMessage(Message(MsgType.assetDelete, fields: {'asset_type': 2, 'id': 'Night'})),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.invalidId),
        ),
      );
    });

    test('repeated field given as a single value', () {
      expect(
        () => encodeMessage(Message(MsgType.configGet, fields: {'key': 1})),
        throwsA(isA<ProtocolEncodeException>()),
      );
    });
  });

  group('forward compatibility', () {
    test('unknown enum values are kept raw and resolved to the fallback in views', () {
      final caps = Capabilities.parse(_capabilities(variant: 9));
      expect(caps.variant, 9);
      expect(caps.variantName, 'unknown');
      expect(caps.display.resolvedType, DisplayType.unknown);
    });

    test('unknown feature bits are ignored', () {
      final caps = Capabilities.parse(
        _capabilities(variant: Variant.lcd, features: 1 << 30 | Features.touch),
      );
      expect(caps.has(Features.touch), isTrue);
      expect(caps.has(Features.ancs), isFalse);
    });

    test('asset support with and without a fixed size', () {
      final caps = Capabilities.parse(_capabilities(variant: Variant.paper));
      final icon = caps.supportFor(AssetType.appIcon).single;
      expect((icon.width, icon.height, icon.maxSize), (24, 24, 88));
      expect(caps.supportFor(AssetType.background).single.width, isNull);
      expect(caps.supportFor(AssetType.font), isEmpty);
    });

    test('no clock faces and no builtin_face before 0.15.0/0.16.0', () {
      final caps = Capabilities.parse(_capabilities(variant: Variant.paper));
      expect(caps.hasClockFaces, isFalse);
      expect(caps.builtinFaces, isEmpty);
    });

    test('builtin_face: the built-in faces in the board order (since 0.16.0)', () {
      final m = _decode(_capabilities(variant: Variant.lcd));
      final bytes = encodeMessage(
        Message(
          MsgType.capabilities,
          fields: {
            ...m.fields,
            'asset_support': [
              {'asset_type': AssetType.clockFace, 'format': AssetFormat.clockFaceV1, 'max_size': 1},
            ],
            'builtin_face': ['epager.night', 'epager.big'],
          },
        ),
      );
      final caps = Capabilities.parse(bytes);
      expect(caps.hasClockFaces, isTrue);
      expect(caps.builtinFaces, ['epager.night', 'epager.big']);
    });

    test('Capabilities.parse rejects other messages', () {
      expect(() => Capabilities.parse(encodeMessage(Message(MsgType.ping))), throwsFormatException);
    });

    test('DeviceStatus: 255 = no battery reading, unknown states fall back', () {
      final status = DeviceStatus.fromMessage(
        _decode(
          encodeMessage(
            Message(MsgType.deviceStatus, fields: {'battery_pct': 255, 'ota_state': 42}),
          ),
        ),
      );
      expect(status.batteryPct, isNull);
      expect(status.otaState, OtaState.none);
      expect(status.externalPower, ExternalPower.unknown);
    });

    test('unknown status codes stay numbers', () {
      final m = _decode(fromHex('00930100010100c8'));
      expect(m.status, 200);
      expect(statusNames[m.status], isNull);
    });
  });

  group('compatibility (compatibility.md)', () {
    test('same major is compatible; newer minor is flagged', () {
      expect(checkCompatibility('0.6.0', appVersion: '0.6.0').canConfigure, isTrue);
      final newer = checkCompatibility('0.7.1', appVersion: '0.6.0');
      expect(newer.canConfigure, isTrue);
      expect(newer.boardIsNewer, isTrue);
      expect(checkCompatibility('0.5.9', appVersion: '0.6.0').boardIsNewer, isFalse);
    });

    test('different major allows firmware update only', () {
      expect(
        checkCompatibility('0.9.0', appVersion: '1.0.0').status,
        CompatibilityStatus.updateFirmware,
      );
      expect(
        checkCompatibility('2.0.0', appVersion: '1.3.0').status,
        CompatibilityStatus.updateApp,
      );
      expect(checkCompatibility('2.0.0', appVersion: '1.3.0').canConfigure, isFalse);
    });

    test('pre-release and build metadata are accepted; garbage is not', () {
      expect(checkCompatibility('0.6.1-rc.1+abc', appVersion: '0.6.0').canConfigure, isTrue);
      expect(checkCompatibility('banana').status, CompatibilityStatus.unknown);
      expect(checkCompatibility('banana').canConfigure, isFalse);
    });

    test('the app is built against the pinned contract', () {
      expect(checkCompatibility(contractVersion).canConfigure, isTrue);
    });
  });

  group('UTF-8', () {
    test('truncation never splits a code point', () {
      const text = 'Xin chào 👋 bạn';
      final full = utf8.encode(text);
      for (var max = 0; max <= full.length + 2; max++) {
        final cut = truncateUtf8(text, max);
        expect(cut.length, lessThanOrEqualTo(max));
        expect(isValidUtf8(cut), isTrue, reason: 'max $max');
        expect(text.startsWith(utf8.decode(cut)), isTrue);
      }
      expect(truncateUtf8(text, 1000), full);
    });

    test('accepts valid multi-byte sequences', () {
      expect(isValidUtf8(utf8.encode('ệ 😀 \u{10FFFF} \u{800}')), isTrue);
    });
  });

  group('segments', () {
    test('max segment from the MTU, capped at 512', () {
      expect(maxSegmentForMtu(23), 20);
      expect(maxSegmentForMtu(247), 244);
      expect(maxSegmentForMtu(517), 512);
    });

    test('split then reassemble gives the message back at any segment size', () {
      final random = Random(1);
      for (final size in [1, 2, 19, 20, 63 * 64, 2048]) {
        final message = Uint8List.fromList(List.generate(size, (_) => random.nextInt(256)));
        for (final max in [2, 3, 20, 185, 512]) {
          final r = Reassembler(4096);
          final events = [for (final s in splitMessage(message, max)) ...r.add(s)];
          expect(events.single, isA<ReassembledMessage>(), reason: 'size $size, max $max');
          expect((events.single as ReassembledMessage).bytes, message);
        }
      }
    });
  });

  group('config values', () {
    test('typed round trip for every key default', () {
      for (final spec in configKeySpecs.values) {
        final bytes = encodeConfigValue(spec, spec.defaultValue);
        expect(decodeConfigValue(spec, bytes), spec.defaultValue, reason: spec.name);
      }
    });

    test('encoding refuses invalid values with the board status', () {
      final orientation = configKeySpecs[ConfigKey.displayOrientation]!;
      final language = configKeySpecs[ConfigKey.uiLanguage]!;
      final theme = configKeySpecs[ConfigKey.uiThemeId]!;
      expect(
        () => encodeConfigValue(orientation, 4),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.outOfRange),
        ),
      );
      expect(
        () => encodeConfigValue(language, 7),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.outOfRange),
        ),
      );
      expect(
        () => encodeConfigValue(theme, 'a' * 33),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.tooLarge),
        ),
      );
      expect(() => encodeConfigValue(orientation, true), throwsA(isA<ProtocolEncodeException>()));
    });

    test('bytes values are lower-case hex; bad hex and too many bytes are refused', () {
      final opts = configKeySpecs[ConfigKey.uiClockFaceOpts]!;
      expect(toHex(encodeConfigValue(opts, '010002')), '010002');
      expect(decodeConfigValue(opts, fromHex('0a0b')), '0a0b');
      expect(() => encodeConfigValue(opts, 'xyz'), throwsA(isA<ProtocolEncodeException>()));
      expect(() => encodeConfigValue(opts, 'abc'), throwsA(isA<ProtocolEncodeException>()));
      expect(
        () => encodeConfigValue(opts, '00' * (opts.maxLen! + 1)),
        throwsA(
          isA<ProtocolEncodeException>().having((e) => e.status, 'status', StatusCode.tooLarge),
        ),
      );
    });
  });

  group('logical form', () {
    test('round trip through toLogical/messageFromLogical', () {
      final m = Message(
        MsgType.configSet,
        reqId: 9,
        fields: {
          'expected_revision': 3,
          'entry': [
            {
              'key': ConfigKey.quietEnabled,
              'value': Uint8List.fromList([1]),
            },
          ],
        },
      );
      final bytes = encodeMessage(m);
      expect(toHex(encodeMessage(messageFromLogical(toLogical(_decode(bytes))))), toHex(bytes));
    });
  });
}
