import 'dart:typed_data';

import 'package:epager_app/features/apps/app_icons.dart';
import 'package:epager_app/features/apps/icon_render.dart';

/// A filled disc of [size] x [size] pixels: opaque inside, transparent outside.
RgbaImage disc(int size, {int r = 255, int g = 255, int b = 255}) {
  final rgba = Uint8List(size * size * 4);
  final c = (size - 1) / 2;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final inside = (x - c) * (x - c) + (y - c) * (y - c) <= c * c;
      rgba.setRange((y * size + x) * 4, (y * size + x) * 4 + 4, [r, g, b, inside ? 255 : 0]);
    }
  }
  return RgbaImage(size, size, rgba);
}

/// Icons for the apps in [icons]; every other app has none. Records what was asked for.
class FakeAppIconSource implements AppIconSource {
  FakeAppIconSource(this.icons);

  final Map<String, RgbaImage> icons;
  final List<(String, AppIconKind)> requests = [];

  @override
  Future<RgbaImage?> load(String appId, AppIconKind kind) async {
    requests.add((appId, kind));
    return icons[appId];
  }
}
