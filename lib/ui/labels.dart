// User-facing names and icons of registry values. Anything this app does not know falls back to
// the registry name, so a newer board still shows something sensible.
import 'package:flutter/material.dart';

import '../features/clock_faces/builtin_faces.g.dart';
import '../l10n/app_localizations.dart';
import '../protocol/protocol.dart';

String wifiStatusLabel(AppLocalizations l, int? state) => switch (state) {
  WifiState.unconfigured => l.wifiUnconfigured,
  WifiState.idle => l.wifiIdle,
  WifiState.connecting => l.wifiConnecting,
  WifiState.connected => l.wifiConnected,
  WifiState.authFailed => l.wifiAuthFailed,
  WifiState.notFound => l.wifiNotFound,
  WifiState.noInternet => l.wifiNoInternet,
  _ => l.wifiStatusUnavailable,
};

String configKeyLabel(AppLocalizations l, ConfigKeySpec spec) => switch (spec.id) {
  ConfigKey.notifDefaultAppPolicy => l.keyDefaultAppPolicy,
  ConfigKey.notifCategoryMask => l.keyCategoryMask,
  ConfigKey.notifMinPriority => l.keyMinPriority,
  ConfigKey.notifShowSilent => l.keyShowSilent,
  ConfigKey.displayShowBody => l.keyShowBody,
  ConfigKey.displayMaskNumbers => l.keyMaskNumbers,
  ConfigKey.quietEnabled => l.keyQuietEnabled,
  ConfigKey.quietStartMin => l.keyQuietStart,
  ConfigKey.quietEndMin => l.keyQuietEnd,
  ConfigKey.quietRadioOff => l.keyQuietRadioOff,
  ConfigKey.uiClockFaceId => l.keyClockFace,
  ConfigKey.displayOrientation => l.keyOrientation,
  ConfigKey.displayFullRefreshEvery => l.keyFullRefreshEvery,
  ConfigKey.displayBrightness => l.keyBrightness,
  ConfigKey.displayIdleDimS => l.keyIdleDim,
  ConfigKey.displayIdleOffS => l.keyIdleOff,
  ConfigKey.weatherEnabled => l.keyWeatherEnabled,
  ConfigKey.weatherCity => l.keyWeatherCity,
  ConfigKey.weatherIntervalMin => l.keyWeatherInterval,
  ConfigKey.uiLanguage => l.keyLanguage,
  ConfigKey.uiClock24h => l.keyClock24h,
  ConfigKey.uiTempUnit => l.keyTempUnit,
  ConfigKey.updateAutoCheck => l.keyUpdateAutoCheck,
  _ => spec.name,
};

String? configKeyHint(AppLocalizations l, ConfigKeySpec spec) => switch (spec.id) {
  ConfigKey.displayShowBody => l.keyShowBodyHint,
  ConfigKey.displayMaskNumbers => l.keyMaskNumbersHint,
  ConfigKey.displayIdleDimS => l.keyIdleDimHint,
  ConfigKey.displayIdleOffS => l.keyIdleOffHint,
  ConfigKey.quietEnabled => l.keyQuietEnabledHint,
  ConfigKey.quietRadioOff => l.keyQuietRadioOffHint,
  ConfigKey.weatherCity => l.keyWeatherCityHint,
  ConfigKey.updateAutoCheck => l.keyUpdateAutoCheckHint,
  _ => null,
};

IconData configKeyIcon(ConfigKeySpec spec) => switch (spec.id) {
  ConfigKey.notifDefaultAppPolicy => Icons.apps,
  ConfigKey.notifCategoryMask => Icons.category_outlined,
  ConfigKey.notifMinPriority => Icons.low_priority,
  ConfigKey.notifShowSilent => Icons.notifications_paused_outlined,
  ConfigKey.displayShowBody => Icons.notes,
  ConfigKey.displayMaskNumbers => Icons.password,
  ConfigKey.quietEnabled => Icons.bedtime_outlined,
  ConfigKey.quietStartMin => Icons.nights_stay_outlined,
  ConfigKey.quietEndMin => Icons.wb_twilight,
  ConfigKey.quietRadioOff => Icons.bluetooth_disabled,
  ConfigKey.uiClockFaceId => Icons.watch_outlined,
  ConfigKey.displayOrientation => Icons.screen_rotation_outlined,
  ConfigKey.displayFullRefreshEvery => Icons.refresh,
  ConfigKey.displayBrightness => Icons.brightness_6_outlined,
  ConfigKey.displayIdleDimS => Icons.brightness_low,
  ConfigKey.displayIdleOffS => Icons.mobile_off_outlined,
  ConfigKey.weatherEnabled => Icons.wb_cloudy_outlined,
  ConfigKey.weatherCity => Icons.location_on_outlined,
  ConfigKey.weatherIntervalMin => Icons.update,
  ConfigKey.uiLanguage => Icons.translate,
  ConfigKey.uiClock24h => Icons.schedule,
  ConfigKey.uiTempUnit => Icons.thermostat,
  ConfigKey.updateAutoCheck => Icons.system_update_outlined,
  _ => Icons.tune,
};

/// Name of the clock face [id]: Classic for `""`, a built-in face's name from the face sources this
/// app ships (protocol.md §5), else the id itself.
String clockFaceLabel(AppLocalizations l, String id) {
  if (id.isEmpty) return l.clockFaceClassic;
  final names = builtinFaceNames[id];
  if (names == null) return id;
  return l.localeName.startsWith('vi') ? names.vi : names.en;
}

/// Label of [value] of the registry enum [enumName].
String enumLabel(AppLocalizations l, String enumName, int value) {
  final name = enumSpecs[enumName]?.values[value];
  final label = switch ((enumName, name)) {
    ('default_policy', 'allow') => l.defaultPolicyAllow,
    ('default_policy', 'block') => l.defaultPolicyBlock,
    ('app_policy', 'default') => l.appPolicyDefault,
    ('app_policy', 'allow') => l.appPolicyAllow,
    ('app_policy', 'block') => l.appPolicyBlock,
    ('priority', 'low') => l.priorityLow,
    ('priority', 'normal') => l.priorityNormal,
    ('priority', 'high') => l.priorityHigh,
    ('priority', 'urgent') => l.priorityUrgent,
    // Language names are shown in their own language.
    ('language', 'en') => 'English',
    ('language', 'vi') => 'Tiếng Việt',
    ('temp_unit', 'celsius') => l.tempCelsius,
    ('temp_unit', 'fahrenheit') => l.tempFahrenheit,
    ('variant', 'paper') => l.variantPaper,
    ('variant', 'lcd') => l.variantLcd,
    ('variant', _) => l.variantUnknown,
    _ => null,
  };
  return label ?? name ?? '$value';
}

/// Label of bit [bit] of the registry bitmask [bitmask].
String bitLabel(AppLocalizations l, String bitmask, int bit) {
  final name = bitmaskSpecs[bitmask]?[bit];
  if (bitmask == 'category_mask') {
    final label = switch (name) {
      'other' => l.categoryOther,
      'incoming_call' => l.categoryIncomingCall,
      'missed_call' => l.categoryMissedCall,
      'voicemail' => l.categoryVoicemail,
      'social' => l.categorySocial,
      'schedule' => l.categorySchedule,
      'email' => l.categoryEmail,
      'news' => l.categoryNews,
      'health_and_fitness' => l.categoryHealthAndFitness,
      'business_and_finance' => l.categoryBusinessAndFinance,
      'location' => l.categoryLocation,
      'entertainment' => l.categoryEntertainment,
      _ => null,
    };
    if (label != null) return label;
  }
  return name ?? 'bit $bit';
}

String statusLabel(int status) => statusNames[status] ?? 'status $status';
