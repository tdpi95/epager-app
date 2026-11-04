// Renders an app's icon image into the board's `app_icon` asset file (asset-formats.md): scaled to
// fit the entry's width x height keeping the aspect ratio, centred, then packed as `mono1` (alpha
// threshold, no dithering; none for an icon that is not a single-colour silhouette) or `rgb565a8`
// (area-averaged, alpha kept). Pure Dart, no platform code.
import 'dart:math' as math;
import 'dart:typed_data';

import '../../protocol/protocol.dart';

/// 8-bit RGBA pixels (not premultiplied), rows top to bottom.
class RgbaImage {
  RgbaImage(this.width, this.height, this.rgba)
    : assert(rgba.length == width * height * 4, 'rgba must hold width * height pixels');

  final int width;
  final int height;
  final Uint8List rgba;
}

/// Where the image of an app icon comes from (asset-formats.md "Rendering").
enum AppIconKind {
  /// Android notification small icon: a silhouette defined by its alpha channel (`mono1`).
  smallIcon,

  /// The app's launcher icon with its alpha kept (`rgb565a8`).
  launcher,
}

/// The source the contract recommends for [format], or null for a format this app cannot render.
AppIconKind? iconKindForFormat(int format) => switch (format) {
  AssetFormat.mono1 => AppIconKind.smallIcon,
  AssetFormat.rgb565a8 => AppIconKind.launcher,
  _ => null,
};

/// The complete `app_icon` asset file for [source], in the format and size of [support]; null when
/// the format is unknown, the board sent no size, the file would exceed `max_size`, or a `mono1`
/// source has more than one colour.
Uint8List? renderAppIconFile(RgbaImage source, AssetSupport support) {
  final width = support.width;
  final height = support.height;
  if (width == null || height == null || width < 1 || height < 1) return null;
  if (source.width < 1 || source.height < 1) return null;

  final layout = _FitLayout(source, width, height);
  final Uint8List payload;
  switch (support.format) {
    case AssetFormat.mono1:
      if (!_isSilhouette(source)) return null;
      payload = packMono1(width, height, (x, y) => layout.sample(x, y).alpha >= 0.5);
    case AssetFormat.rgb565a8:
      payload = packRgb565a8(width, height, (x, y) => layout.sample(x, y).rgba8());
    default:
      return null;
  }
  final file = buildAssetFile(
    assetType: AssetType.appIcon,
    format: support.format,
    width: width,
    height: height,
    payload: payload,
  );
  return file.length > support.maxSize ? null : file;
}

/// True when the opaque pixels of [source] are one colour (as a notification small icon should be:
/// a silhouette defined by alpha). A coloured picture would come out as a black blob or as noise
/// on a 1-bit display, so such an icon is not sent and the board keeps its category icon.
bool _isSilhouette(RgbaImage source) {
  final opaque = <int>[]; // pixel offsets
  for (var i = 0; i < source.rgba.length; i += 4) {
    if (source.rgba[i + 3] >= 128) opaque.add(i);
  }
  if (opaque.isEmpty) return false;
  // Per-channel median as the reference colour; a few stray pixels (edge blending) are tolerated.
  int median(int channel) {
    final values = [for (final i in opaque) source.rgba[i + channel]]..sort();
    return values[values.length ~/ 2];
  }

  final ref = [median(0), median(1), median(2)];
  var different = 0;
  for (final i in opaque) {
    for (var c = 0; c < 3; c++) {
      if ((source.rgba[i + c] - ref[c]).abs() > _colourTolerance) {
        different++;
        break;
      }
    }
  }
  return different <= opaque.length * _differentShare;
}

/// Largest per-channel difference (0..255) still counted as the same colour.
const _colourTolerance = 40;

/// Share of opaque pixels that may differ from the main colour (edge blending, compression noise).
const _differentShare = 0.03;

class _Sample {
  const _Sample(this.alpha, this.r, this.g, this.b);

  static const transparent = _Sample(0, 0, 0, 0);

  /// Coverage-weighted mean alpha, 0..1.
  final double alpha;

  /// Mean colour, un-premultiplied, 0..255.
  final double r, g, b;

  (int, int, int, int) rgba8() => (
    r.round().clamp(0, 255),
    g.round().clamp(0, 255),
    b.round().clamp(0, 255),
    (alpha * 255).round(),
  );
}

/// Maps target pixels to the source area they cover once the source is fitted and centred.
class _FitLayout {
  _FitLayout(this.source, int width, int height) {
    final scale = math.min(width / source.width, height / source.height);
    drawnWidth = math.max(1, (source.width * scale).round());
    drawnHeight = math.max(1, (source.height * scale).round());
    offsetX = (width - drawnWidth) ~/ 2;
    offsetY = (height - drawnHeight) ~/ 2;
  }

  final RgbaImage source;
  late final int drawnWidth, drawnHeight, offsetX, offsetY;

  _Sample sample(int x, int y) {
    final dx = x - offsetX;
    final dy = y - offsetY;
    if (dx < 0 || dy < 0 || dx >= drawnWidth || dy >= drawnHeight) return _Sample.transparent;
    // The drawn size is rounded, so map by the drawn size rather than by `scale`.
    final sx0 = dx * source.width / drawnWidth;
    final sx1 = (dx + 1) * source.width / drawnWidth;
    final sy0 = dy * source.height / drawnHeight;
    final sy1 = (dy + 1) * source.height / drawnHeight;
    return _areaAverage(sx0, sy0, sx1, sy1);
  }

  /// Mean over the source rectangle with fractional edge coverage; colour weighted by alpha.
  _Sample _areaAverage(double x0, double y0, double x1, double y1) {
    var weight = 0.0, alpha = 0.0, r = 0.0, g = 0.0, b = 0.0;
    for (var sy = y0.floor(); sy < y1.ceil() && sy < source.height; sy++) {
      final wy = math.min(y1, sy + 1) - math.max(y0, sy);
      for (var sx = x0.floor(); sx < x1.ceil() && sx < source.width; sx++) {
        final w = wy * (math.min(x1, sx + 1) - math.max(x0, sx));
        final i = (sy * source.width + sx) * 4;
        final a = source.rgba[i + 3] / 255 * w;
        weight += w;
        alpha += a;
        r += source.rgba[i] * a;
        g += source.rgba[i + 1] * a;
        b += source.rgba[i + 2] * a;
      }
    }
    if (weight == 0 || alpha == 0) return _Sample.transparent;
    return _Sample(alpha / weight, r / alpha, g / alpha, b / alpha);
  }
}
