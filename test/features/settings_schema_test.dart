import 'package:epager_app/features/settings/settings_schema.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/memory_board.dart';

Capabilities caps({int variant = Variant.paper, int? features}) => Capabilities.parse(
  features == null
      ? capabilitiesValue(variant: variant)
      : capabilitiesValue(variant: variant, features: features),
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

  test('only keys the board returned are shown (older minor)', () {
    final schema = buildSettingsSchema(caps(), defaultConfig('paper', contract: '0.5.0'));
    expect(keysBySection(schema)[SettingsSectionId.general], [ConfigKey.uiLanguage]);
  });
}
