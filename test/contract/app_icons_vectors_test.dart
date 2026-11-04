import 'dart:convert';

import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/contracts.dart';

void main() {
  final vectors = loadVectors('app_icons.json');

  group('ids', () {
    for (final c in casesOf(vectors, 'ids')) {
      test(c['name'] as String, () {
        final appId = c['app_id'] as String;
        expect(toHex(utf8.encode(appId)), c['app_id_hex']);
        expect(appIconId(appId), c['icon_id']);
      });
    }
  });

  group('icons', () {
    for (final c in casesOf(vectors, 'icons')) {
      test(c['name'] as String, () {
        final rows = (c['rows'] as List).cast<String>();
        final width = c['width'] as int;
        final height = c['height'] as int;
        expect(rows.length, height);
        final payload = packMono1(width, height, (x, y) => rows[y][x] == '#');
        final file = buildAssetFile(
          assetType: AssetType.appIcon,
          format: AssetFormat.mono1,
          width: width,
          height: height,
          payload: payload,
        );
        expect(toHex(file), c['hex']);
      });
    }
  });

  group('rgb565a8 icons', () {
    for (final c in casesOf(vectors, 'rgb565a8_icons')) {
      test(c['name'] as String, () {
        final rows = (c['pixels'] as List).map((r) => (r as List).cast<String>()).toList();
        final width = c['width'] as int;
        final height = c['height'] as int;
        expect(rows.length, height);
        (int, int, int, int) pixel(int x, int y) {
          final v = int.parse(rows[y][x], radix: 16);
          return ((v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF);
        }

        final file = buildAssetFile(
          assetType: AssetType.appIcon,
          format: AssetFormat.rgb565a8,
          width: width,
          height: height,
          payload: packRgb565a8(width, height, pixel),
        );
        expect(toHex(file), c['hex']);
      });
    }
  });
}
