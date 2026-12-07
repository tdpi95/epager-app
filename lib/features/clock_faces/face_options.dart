// Clock-face options (asset-formats.md "Options") and the `ui.clock_face_opts` value (protocol.md §5):
// `(option id, value)` byte pairs, lower-case hex in logical form.
import '../../protocol/protocol.dart';
import 'builtin_faces.g.dart';
import 'face_previews.g.dart';

/// One entry of a `choice` or `colour` option. [colour] is `0xRRGGBB` for a colour option.
class FaceChoice {
  const FaceChoice({required this.en, required this.vi, this.colour});

  final String en;
  final String vi;
  final int? colour;
}

class FaceOption {
  const FaceOption({
    required this.id,
    required this.type,
    required this.en,
    required this.vi,
    required this.defaultValue,
    this.choices = const [],
  });

  final int id;

  /// A [FaceOptionType] value (registry `face_option_type`).
  final int type;
  final String en;
  final String vi;
  final int defaultValue;
  final List<FaceChoice> choices;

  int get max => type == FaceOptionType.toggle ? 1 : choices.length - 1;

  /// The value in effect: the stored one, or the default when none is stored or it is out of range
  /// (as the board does).
  int valueIn(Map<int, int> stored) {
    final v = stored[id];
    return v != null && v <= max ? v : defaultValue;
  }
}

/// The options of built-in face [faceId] that [board] (a `variant` name) draws; empty for Classic and
/// for faces this app has no source of (they are shown with no options, protocol.md §5).
List<FaceOption> faceOptionsFor(String faceId, String board) =>
    builtinFaceOptions[faceId]?[board] ?? const [];

/// The preview asset of face [faceId] on [board] drawn with the [stored] option values (the values in
/// effect, as [FaceOption.valueIn]), or its default-options preview when that combination was not
/// rendered; null for a face with no preview. [previews] is for tests.
String? facePreviewAsset(
  String board,
  String faceId,
  Map<int, int> stored, {
  Map<String, Map<String, Map<String, String>>> previews = clockFacePreviews,
}) {
  final byKey = previews[board]?[faceId];
  if (byKey == null || byKey.isEmpty) return null;
  final options = [...faceOptionsFor(faceId, board)]..sort((a, b) => a.id.compareTo(b.id));
  final key = options.map((o) => '${o.id}-${o.valueIn(stored)}').join('_');
  return byKey[key] ?? byKey.values.first; // the generator lists the default options first
}

/// The stored values of a `ui.clock_face_opts` value, by option id. A trailing odd byte is ignored.
Map<int, int> decodeFaceOptions(String hex) {
  final out = <int, int>{};
  for (var i = 0; i + 4 <= hex.length; i += 4) {
    final id = int.tryParse(hex.substring(i, i + 2), radix: 16);
    final value = int.tryParse(hex.substring(i + 2, i + 4), radix: 16);
    if (id != null && value != null) out[id] = value;
  }
  return out;
}

/// [hex] with option [id] set to [value]: the other pairs are kept in order (also ids this app does
/// not know) and this one goes last, within the key's 32 bytes, as the firmware's own option change
/// does.
String setFaceOption(String hex, int id, int value) {
  final pairs = <String>[];
  for (var i = 0; i + 4 <= hex.length; i += 4) {
    final pair = hex.substring(i, i + 4).toLowerCase();
    if (int.tryParse(pair.substring(0, 2), radix: 16) != id) pairs.add(pair);
  }
  const maxPairs = 16;
  final kept = pairs.take(maxPairs - 1);
  String byte(int v) => v.toRadixString(16).padLeft(2, '0');
  return [...kept, '${byte(id)}${byte(value)}'].join();
}
