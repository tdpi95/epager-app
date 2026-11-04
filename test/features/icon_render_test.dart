import 'dart:typed_data';

import 'package:epager_app/features/apps/icon_render.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_icon_source.dart';

AssetSupport _support(int format, {int size = 24, int maxSize = 4096, int? h}) =>
    AssetSupport.fromFields({
      'asset_type': AssetType.appIcon,
      'format': format,
      'max_size': maxSize,
      'width': size,
      'height': h ?? size,
    });

/// Rows of '#' (black) and '.' of a decoded `mono1` icon file.
List<String> _rows(Uint8List file, int width, int height) {
  final stride = (width + 7) ~/ 8;
  return [
    for (var y = 0; y < height; y++)
      [
        for (var x = 0; x < width; x++)
          (file[assetHeaderLength + y * stride + x ~/ 8] & (0x80 >> (x % 8))) == 0 ? '#' : '.',
      ].join(),
  ];
}

RgbaImage _solid(int w, int h, List<int> rgba) =>
    RgbaImage(w, h, Uint8List.fromList([for (var i = 0; i < w * h; i++) ...rgba]));

void main() {
  group('mono1', () {
    test('header and size follow the board entry (Paper: 24x24, 88-byte file)', () {
      final file = renderAppIconFile(disc(48), _support(AssetFormat.mono1, maxSize: 88))!;
      expect(file.length, 88);
      final d = ByteData.sublistView(file);
      expect(String.fromCharCodes(file.sublist(0, 4)), 'ESPA');
      expect(file[5], AssetType.appIcon);
      expect(file[6], AssetFormat.mono1);
      expect((d.getUint16(8, Endian.little), d.getUint16(10, Endian.little)), (24, 24));
      expect(d.getUint32(12, Endian.little), 72);
    });

    test('opaque pixels are black, transparent are white (bit 1), no dithering', () {
      final file = renderAppIconFile(disc(48), _support(AssetFormat.mono1))!;
      final rows = _rows(file, 24, 24);
      expect(rows[12][12], '#'); // centre
      expect(rows[0][0], '.'); // corner of the square, outside the disc
      expect(rows.join().contains('.'), isTrue);
      expect(rows.join().contains('#'), isTrue);
    });

    test('the colour is ignored: only alpha decides', () {
      final white = renderAppIconFile(
        _solid(8, 8, [255, 255, 255, 255]),
        _support(AssetFormat.mono1),
      )!;
      final red = renderAppIconFile(_solid(8, 8, [255, 0, 0, 255]), _support(AssetFormat.mono1))!;
      expect(white, red);
      expect(_rows(white, 24, 24).every((r) => r == '#' * 24), isTrue);
    });

    test('alpha at 50 % or more is black; an icon with nothing at 50 % is skipped', () {
      final half = renderAppIconFile(_solid(4, 4, [0, 0, 0, 128]), _support(AssetFormat.mono1))!;
      expect(_rows(half, 24, 24).every((r) => r == '#' * 24), isTrue);
      expect(renderAppIconFile(_solid(4, 4, [0, 0, 0, 127]), _support(AssetFormat.mono1)), isNull);
    });

    test('an icon with more than one colour is skipped', () {
      // Blue disc with a white plus.
      final image = disc(48, r: 20, g: 60, b: 200);
      for (var y = 0; y < 48; y++) {
        for (var x = 0; x < 48; x++) {
          final inDisc = (x - 23.5) * (x - 23.5) + (y - 23.5) * (y - 23.5) < 18 * 18;
          if (inDisc && ((x - 23.5).abs() < 4 || (y - 23.5).abs() < 4)) {
            image.rgba.setRange((y * 48 + x) * 4, (y * 48 + x) * 4 + 3, [255, 255, 255]);
          }
        }
      }
      expect(renderAppIconFile(image, _support(AssetFormat.mono1)), isNull);
    });

    test('a few stray pixels of another colour do not make a silhouette multi-colour', () {
      final image = disc(48);
      image.rgba.setRange((24 * 48 + 24) * 4, (24 * 48 + 24) * 4 + 3, [0, 0, 0]);
      expect(renderAppIconFile(image, _support(AssetFormat.mono1)), isNotNull);
    });

    test('a fully transparent icon is skipped', () {
      expect(
        renderAppIconFile(_solid(8, 8, [255, 255, 255, 0]), _support(AssetFormat.mono1)),
        isNull,
      );
    });

    test('keeps the aspect ratio and centres a non-square image', () {
      // 48x24 opaque on a 24x24 target: fitted to 24x12, centred vertically (rows 6..17).
      final file = renderAppIconFile(_solid(48, 24, [0, 0, 0, 255]), _support(AssetFormat.mono1))!;
      final rows = _rows(file, 24, 24);
      for (var y = 0; y < 24; y++) {
        expect(rows[y], y >= 6 && y < 18 ? '#' * 24 : '.' * 24, reason: 'row $y');
      }
    });

    test('a target that is not a multiple of 8 pads rows with 0 bits', () {
      final file = renderAppIconFile(
        _solid(4, 4, [0, 0, 0, 255]),
        _support(AssetFormat.mono1, size: 10),
      )!;
      // 10 px -> 2 bytes per row, 10 rows; the 6 padding bits stay 0.
      expect(file.length, assetHeaderLength + 20);
      expect(file[assetHeaderLength + 1] & 0x3F, 0);
    });
  });

  group('rgb565a8', () {
    test('RGB565 plane then alpha plane; transparent stays transparent', () {
      final image = _solid(2, 2, [255, 0, 0, 255]);
      final file = renderAppIconFile(image, _support(AssetFormat.rgb565a8, size: 4))!;
      expect(file.length, assetHeaderLength + 3 * 16);
      final payload = file.sublist(assetHeaderLength);
      // Red 0xF800, little-endian, for every pixel; alpha 255 everywhere.
      expect(payload.sublist(0, 32), [
        for (var i = 0; i < 16; i++) ...[0x00, 0xF8],
      ]);
      expect(payload.sublist(32), List.filled(16, 255));
    });

    test('colour is area-averaged weighted by alpha, so transparent pixels do not darken it', () {
      // Left half opaque green, right half transparent black; reduced 2:1 into one pixel.
      final image = RgbaImage(2, 1, Uint8List.fromList([0, 255, 0, 255, 0, 0, 0, 0]));
      final file = renderAppIconFile(image, _support(AssetFormat.rgb565a8, size: 1, h: 1))!;
      final payload = file.sublist(assetHeaderLength);
      expect(payload[2], 128); // alpha 50 %
      final rgb = payload[0] | (payload[1] << 8);
      expect(rgb, 0x07E0); // full green, not darkened by the transparent half
    });
  });

  group('refusals', () {
    test('an unknown format, a board without a size, or a file over max_size give null', () {
      final image = disc(24);
      expect(renderAppIconFile(image, _support(AssetFormat.rgb565)), isNull);
      expect(
        renderAppIconFile(
          image,
          AssetSupport.fromFields({
            'asset_type': AssetType.appIcon,
            'format': AssetFormat.mono1,
            'max_size': 88,
          }),
        ),
        isNull,
      );
      expect(renderAppIconFile(image, _support(AssetFormat.mono1, maxSize: 87)), isNull);
    });

    test('a source recommended for each format', () {
      expect(iconKindForFormat(AssetFormat.mono1), AppIconKind.smallIcon);
      expect(iconKindForFormat(AssetFormat.rgb565a8), AppIconKind.launcher);
      expect(iconKindForFormat(AssetFormat.rgb565), isNull);
    });
  });
}
