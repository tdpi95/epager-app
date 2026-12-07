import 'package:epager_app/features/settings/settings_schema.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/memory_board.dart';

Capabilities caps({int variant = Variant.paper, int? features, List<String>? faces}) =>
    Capabilities.parse(
      features == null
          ? capabilitiesValue(variant: variant, builtinFaces: faces)
          : capabilitiesValue(variant: variant, features: features, builtinFaces: faces),
    );

Map<SettingsSectionId, List<int>> keysBySection(List<SettingsSection> s) => {
  for (final section in s) section.id: [for (final i in section.items) i.key],
};

void main() {
  test('Paper: every known key in its section, hidden keys left out', () {
    final schema = buildSettingsSchema(caps(), defaultConfig('paper'));
    expect(keysBySection(schema), {
      SettingsSectionId.notifications: [
        ConfigKey.notifDefaultAppPolicy,
        ConfigKey.notifCategoryMask,
        ConfigKey.notifMinPriority,
        ConfigKey.notifShowSilent,
        ConfigKey.displayShowBody,
        ConfigKey.displayMaskNumbers,
      ],
      SettingsSectionId.quietHours: [
        ConfigKey.quietEnabled,
        ConfigKey.quietStartMin,
        ConfigKey.quietEndMin,
        ConfigKey.quietRadioOff,
      ],
      SettingsSectionId.display: [ConfigKey.displayOrientation, ConfigKey.displayFullRefreshEvery],
      SettingsSectionId.general: [
        ConfigKey.uiLanguage,
        ConfigKey.uiClock24h,
        ConfigKey.uiTempUnit,
        ConfigKey.updateAutoCheck,
      ],
    });
  });

  test('editors follow the registry types', () {
    final items = {
      for (final s in buildSettingsSchema(caps(), defaultConfig('paper')))
        for (final i in s.items) i.key: i.editor,
    };
    expect(items[ConfigKey.notifShowSilent], isA<ToggleEditor>());
    expect(
      items[ConfigKey.notifMinPriority],
      isA<ChoiceEditor>().having((e) => e.enumName, 'enum', 'priority').having(
        (e) => e.options,
        'options',
        [0, 1, 2, 3],
      ),
    );
    expect(
      items[ConfigKey.notifCategoryMask],
      isA<BitmaskEditor>().having((e) => e.bits, 'bits', List.generate(12, (i) => i)),
    );
    expect(items[ConfigKey.quietStartMin], isA<TimeOfDayEditor>());
    expect(
      items[ConfigKey.displayFullRefreshEvery],
      isA<NumberEditor>().having((e) => e.min, 'min', 1).having((e) => e.max, 'max', 100),
    );
    expect(
      items[ConfigKey.displayOrientation],
      isA<ChoiceEditor>().having((e) => e.options, 'options', [0, 1, 2, 3]),
    );
  });

  test('LCD: no Paper-only key because the board does not return it', () {
    final schema = buildSettingsSchema(caps(variant: Variant.lcd), defaultConfig('lcd'));
    final keys = keysBySection(schema).values.expand((k) => k);
    expect(keys, isNot(contains(ConfigKey.displayFullRefreshEvery)));
    expect(keys, contains(ConfigKey.displayOrientation));
  });

  test('LCD backlight: brightness slider and idle times in Display, none in "other"', () {
    final schema = buildSettingsSchema(caps(variant: Variant.lcd), defaultConfig('lcd'));
    final sections = keysBySection(schema);
    expect(sections[SettingsSectionId.display], [
      ConfigKey.displayOrientation,
      ConfigKey.displayBrightness,
      ConfigKey.displayIdleDimS,
      ConfigKey.displayIdleOffS,
    ]);
    expect(sections.keys, isNot(contains(SettingsSectionId.other)));
    final items = {
      for (final s in schema)
        for (final i in s.items) i.key: i.editor,
    };
    expect(
      items[ConfigKey.displayBrightness],
      isA<PercentEditor>().having((e) => e.min, 'min', 0).having((e) => e.max, 'max', 100),
    );
    expect(
      items[ConfigKey.displayIdleOffS],
      isA<DurationEditor>().having((e) => e.options, 'options', contains(0)),
    );
  });

  test('LCD backlight: an idle time outside the offered ones is offered too', () {
    final values = {...defaultConfig('lcd'), ConfigKey.displayIdleDimS: 45};
    final editor = buildSettingsSchema(
      caps(variant: Variant.lcd),
      values,
    ).expand((s) => s.items).firstWhere((i) => i.key == ConfigKey.displayIdleDimS).editor;
    expect(
      editor,
      isA<DurationEditor>().having((e) => e.options, 'options', [
        0,
        10,
        15,
        30,
        45,
        60,
        120,
        300,
        600,
        1800,
      ]),
    );
  });

  test('feature bits gate sections', () {
    final noNotifications = buildSettingsSchema(
      caps(features: Features.climate),
      defaultConfig('paper'),
    );
    expect(keysBySection(noNotifications).keys, [
      SettingsSectionId.display,
      SettingsSectionId.general,
    ]);
    final noClimate = buildSettingsSchema(caps(features: Features.ancs), defaultConfig('paper'));
    expect(
      keysBySection(noClimate)[SettingsSectionId.general],
      isNot(contains(ConfigKey.uiTempUnit)),
    );
  });

  test('weather keys are shown only when the board advertises weather', () {
    final values = defaultConfig('paper');
    final withoutWeather = keysBySection(buildSettingsSchema(caps(features: 0), values));
    expect(withoutWeather.keys, isNot(contains(SettingsSectionId.weather)));

    final withWeather = keysBySection(
      buildSettingsSchema(caps(features: Features.weather), values),
    );
    expect(withWeather[SettingsSectionId.weather], [
      ConfigKey.weatherEnabled,
      ConfigKey.weatherCity,
      ConfigKey.weatherIntervalMin,
    ]);
  });

  test('clock face: Classic and the built-in faces the board lists, in its order', () {
    final schema = buildSettingsSchema(
      caps(faces: ['epager.night', 'epager.big']),
      defaultConfig('paper'),
    );
    expect(schema.first.id, SettingsSectionId.clockFace);
    final item = schema.first.items.single;
    expect(item.key, ConfigKey.uiClockFaceId);
    expect(
      item.editor,
      isA<ClockFaceEditor>()
          .having((e) => e.faces, 'faces', ['', 'epager.night', 'epager.big'])
          .having((e) => e.board, 'board', 'paper'),
    );
  });

  test('clock face: an installed face in use is offered too, so the selection shows', () {
    final values = {...defaultConfig('paper'), ConfigKey.uiClockFaceId: 'gallery.retro'};
    final editor =
        buildSettingsSchema(caps(faces: ['epager.big']), values).first.items.single.editor
            as ClockFaceEditor;
    expect(editor.faces, ['', 'epager.big', 'gallery.retro']);
  });

  test('clock face: Classic only on a board that lists no built-in face (before 0.16.0)', () {
    final editor =
        buildSettingsSchema(caps(faces: []), defaultConfig('paper')).first.items.single.editor
            as ClockFaceEditor;
    expect(editor.faces, ['']);
  });

  test('clock face: hidden without clock_face asset support or the key', () {
    expect(
      keysBySection(buildSettingsSchema(caps(), defaultConfig('paper'))).keys,
      isNot(contains(SettingsSectionId.clockFace)),
    );
    final older = buildSettingsSchema(
      caps(faces: ['epager.big']),
      defaultConfig('paper', contract: '0.14.0'),
    );
    expect(keysBySection(older).keys, isNot(contains(SettingsSectionId.clockFace)));
  });

  test('only keys the board returned are shown (older minor)', () {
    final schema = buildSettingsSchema(caps(), defaultConfig('paper', contract: '0.5.0'));
    expect(keysBySection(schema)[SettingsSectionId.general], [ConfigKey.uiLanguage]);
  });
}
