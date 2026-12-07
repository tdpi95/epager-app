// Settings built at runtime (PLAN §2 "Capabilities-driven UI"): only keys the board returned in
// CONFIG_GET and this app's registry knows get an editor, gated by Capabilities feature bits.
// Pure Dart; labels are added by the UI.
import '../../protocol/protocol.dart';
import '../clock_faces/face_options.dart';

enum SettingsSectionId { clockFace, notifications, quietHours, display, weather, general, other }

sealed class SettingEditor {
  const SettingEditor();
}

class ToggleEditor extends SettingEditor {
  const ToggleEditor();
}

/// One of [options]; labelled by [enumName] values, or by the key (e.g. orientation in degrees).
class ChoiceEditor extends SettingEditor {
  const ChoiceEditor(this.options, {this.enumName});

  final List<int> options;
  final String? enumName;
}

/// A set of bits of the registry bitmask [bitmask].
class BitmaskEditor extends SettingEditor {
  const BitmaskEditor(this.bitmask, this.bits);

  final String bitmask;

  /// Bit numbers this app knows, ascending.
  final List<int> bits;
}

class NumberEditor extends SettingEditor {
  const NumberEditor(this.min, this.max);

  final int min;
  final int max;
}

/// A percentage on a slider, [min]..[max].
class PercentEditor extends SettingEditor {
  const PercentEditor(this.min, this.max);

  final int min;
  final int max;
}

/// A time span in seconds, one of [options] (ascending); 0 = never. The board's current value is
/// offered too when it is none of them, so the selection is always shown.
class DurationEditor extends SettingEditor {
  const DurationEditor(this.options);

  final List<int> options;
}

/// Minutes after local midnight.
class TimeOfDayEditor extends SettingEditor {
  const TimeOfDayEditor();
}

class TextEditor extends SettingEditor {
  const TextEditor(this.maxLen);

  final int? maxLen;
}

/// `ui.clock_face_id`: one of [faces], ids in display order; `""` is the built-in Classic face.
/// [board] is the variant name and [options] the stored option values of the face in use
/// (`ui.clock_face_opts`), which pick its preview.
class ClockFaceEditor extends SettingEditor {
  const ClockFaceEditor(this.faces, {required this.board, this.options = const {}});

  final List<String> faces;
  final String board;
  final Map<int, int> options;
}

class SettingItem {
  const SettingItem({required this.spec, required this.value, required this.editor});

  final ConfigKeySpec spec;
  final Object value;
  final SettingEditor editor;

  int get key => spec.id;
}

class SettingsSection {
  const SettingsSection(this.id, this.items);

  final SettingsSectionId id;
  final List<SettingItem> items;
}

typedef _Rule = ({
  SettingsSectionId section,
  SettingEditor? editor,
  bool Function(Capabilities caps)? when,
});

bool _showsNotifications(Capabilities c) =>
    c.has(Features.ancs) || c.has(Features.androidNotifications);

bool _showsWeather(Capabilities c) => c.has(Features.weather);

/// Presentation of the keys this app knows, in display order. A key with no rule (added to the
/// registry after this app was written) gets a generic editor in "other". `editor: null` hides it.
final Map<int, _Rule> _rules = {
  ConfigKey.notifDefaultAppPolicy: (
    section: SettingsSectionId.notifications,
    editor: null,
    when: _showsNotifications,
  ),
  ConfigKey.notifCategoryMask: (
    section: SettingsSectionId.notifications,
    editor: null,
    when: _showsNotifications,
  ),
  ConfigKey.notifMinPriority: (
    section: SettingsSectionId.notifications,
    editor: null,
    when: _showsNotifications,
  ),
  ConfigKey.notifShowSilent: (
    section: SettingsSectionId.notifications,
    editor: null,
    when: _showsNotifications,
  ),
  ConfigKey.displayShowBody: (
    section: SettingsSectionId.notifications,
    editor: null,
    when: _showsNotifications,
  ),
  ConfigKey.displayMaskNumbers: (
    section: SettingsSectionId.notifications,
    editor: null,
    when: _showsNotifications,
  ),
  ConfigKey.quietEnabled: (
    section: SettingsSectionId.quietHours,
    editor: null,
    when: _showsNotifications,
  ),
  ConfigKey.quietStartMin: (
    section: SettingsSectionId.quietHours,
    editor: const TimeOfDayEditor(),
    when: _showsNotifications,
  ),
  ConfigKey.quietEndMin: (
    section: SettingsSectionId.quietHours,
    editor: const TimeOfDayEditor(),
    when: _showsNotifications,
  ),
  ConfigKey.quietRadioOff: (
    section: SettingsSectionId.quietHours,
    editor: null,
    when: _showsNotifications,
  ),
  ConfigKey.displayOrientation: (
    section: SettingsSectionId.display,
    editor: const ChoiceEditor([0, 1, 2, 3]),
    when: null,
  ),
  ConfigKey.displayFullRefreshEvery: (section: SettingsSectionId.display, editor: null, when: null),
  // Backlight (LCD): only boards with a backlight return these keys (protocol.md §5).
  ConfigKey.displayBrightness: (section: SettingsSectionId.display, editor: null, when: null),
  ConfigKey.displayIdleDimS: (
    section: SettingsSectionId.display,
    editor: const DurationEditor(_idleSpans),
    when: null,
  ),
  ConfigKey.displayIdleOffS: (
    section: SettingsSectionId.display,
    editor: const DurationEditor(_idleSpans),
    when: null,
  ),
  ConfigKey.weatherEnabled: (section: SettingsSectionId.weather, editor: null, when: _showsWeather),
  ConfigKey.weatherCity: (section: SettingsSectionId.weather, editor: null, when: _showsWeather),
  ConfigKey.weatherIntervalMin: (
    section: SettingsSectionId.weather,
    editor: null,
    when: _showsWeather,
  ),
  ConfigKey.uiLanguage: (section: SettingsSectionId.general, editor: null, when: null),
  ConfigKey.uiClock24h: (section: SettingsSectionId.general, editor: null, when: null),
  // A board without the climate feature stores the unit but shows no temperature (protocol.md §5).
  ConfigKey.uiTempUnit: (
    section: SettingsSectionId.general,
    editor: null,
    when: (c) => c.has(Features.climate),
  ),
  ConfigKey.updateAutoCheck: (section: SettingsSectionId.general, editor: null, when: null),
};

/// Keys never shown as generic settings: the time zone is set by TIME_SYNC on every connection;
/// theme and font and background ids select uploaded assets (pickers with the asset UI, M9; the
/// background one only when Capabilities lists `asset_support` for `background`). The clock-face id
/// has its own editor ([clockFaceChoices]); its option bytes (a `bytes` value no generic editor can edit)
/// wait for the face options editor.
const Set<int> _hidden = {
  ConfigKey.timeTzOffsetMin,
  ConfigKey.uiThemeId,
  ConfigKey.uiFontId,
  ConfigKey.uiBackgroundId,
  ConfigKey.uiClockFaceId,
  ConfigKey.uiClockFaceOpts,
};

/// Idle times offered for the backlight, in seconds; 0 = never.
const List<int> _idleSpans = [0, 10, 15, 30, 60, 120, 300, 600, 1800];

SettingEditor _genericEditor(ConfigKeySpec spec) {
  if (spec.type == ConfigType.boolean) return const ToggleEditor();
  if (spec.enumName != null) {
    final values = enumSpecs[spec.enumName]!.values.keys.toList()..sort();
    return ChoiceEditor(values, enumName: spec.enumName);
  }
  if (spec.bitmask != null) {
    return BitmaskEditor(spec.bitmask!, bitmaskSpecs[spec.bitmask]!.keys.toList()..sort());
  }
  if (spec.type == ConfigType.str) return TextEditor(spec.maxLen);
  final (lo, hi) = switch (spec.type) {
    ConfigType.u8 => (0, 0xFF),
    ConfigType.u16 => (0, 0xFFFF),
    _ => (-0x8000, 0x7FFF),
  };
  return NumberEditor(spec.min ?? lo, spec.max ?? hi);
}

SettingEditor _ruleDefault(ConfigKeySpec spec) => spec.id == ConfigKey.displayBrightness
    ? PercentEditor(spec.min ?? 0, spec.max ?? 100)
    : _genericEditor(spec);

/// The faces offered for `ui.clock_face_id`: Classic, the built-in faces the board lists, and the
/// current value when it is none of those (an installed face; the gallery comes later), so the
/// selection is always shown.
List<String> clockFaceChoices(Capabilities caps, Object current) => [
  '',
  ...caps.builtinFaces.where((id) => id.isNotEmpty),
  if (current is String && current.isNotEmpty && !caps.builtinFaces.contains(current)) current,
];

/// Sections in display order; empty sections are left out. [values] are the board's typed values.
List<SettingsSection> buildSettingsSchema(Capabilities caps, Map<int, Object> values) {
  final bySection = <SettingsSectionId, List<SettingItem>>{};
  void add(SettingsSectionId section, ConfigKeySpec spec, SettingEditor editor) =>
      (bySection[section] ??= []).add(
        SettingItem(spec: spec, value: values[spec.id]!, editor: editor),
      );

  final faceSpec = configKeySpecs[ConfigKey.uiClockFaceId];
  final face = values[ConfigKey.uiClockFaceId];
  if (faceSpec != null && face != null && caps.hasClockFaces) {
    add(
      SettingsSectionId.clockFace,
      faceSpec,
      ClockFaceEditor(
        clockFaceChoices(caps, face),
        board: caps.variantName,
        options: switch (values[ConfigKey.uiClockFaceOpts]) {
          final String hex => decodeFaceOptions(hex),
          _ => const {},
        },
      ),
    );
  }

  for (final MapEntry(key: key, value: rule) in _rules.entries) {
    final spec = configKeySpecs[key];
    if (spec == null || !values.containsKey(key)) continue;
    if (rule.when != null && !rule.when!(caps)) continue;
    if (rule.editor case DurationEditor(:final options)) {
      final current = values[key];
      add(
        rule.section,
        spec,
        DurationEditor(
          current is int && !options.contains(current) ? ([...options, current]..sort()) : options,
        ),
      );
      continue;
    }
    add(rule.section, spec, rule.editor ?? _ruleDefault(spec));
  }
  final rest = values.keys.where((k) => !_rules.containsKey(k) && !_hidden.contains(k)).toList()
    ..sort();
  for (final key in rest) {
    final spec = configKeySpecs[key];
    if (spec != null) add(SettingsSectionId.other, spec, _genericEditor(spec));
  }
  return [
    for (final id in SettingsSectionId.values)
      if (bySection[id] case final items?) SettingsSection(id, items),
  ];
}
