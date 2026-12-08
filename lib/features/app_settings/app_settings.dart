import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage {
  system(null),
  en(Locale('en')),
  vi(Locale('vi'));

  const AppLanguage(this.locale);

  final Locale? locale;
}

typedef AppSettings = ({AppLanguage language, ThemeMode themeMode, bool saving});

final appSettingsPreferencesProvider = Provider<SharedPreferencesAsync>(
  (_) => SharedPreferencesAsync(),
);

final appSettingsProvider = AsyncNotifierProvider<AppSettingsController, AppSettings>(
  AppSettingsController.new,
  retry: (_, _) => null,
);

class AppSettingsController extends AsyncNotifier<AppSettings> {
  static const _key = 'app_settings';

  @override
  Future<AppSettings> build() async {
    final preferences = ref.watch(appSettingsPreferencesProvider);
    final values = await preferences.getStringList(_key);
    final (language, theme) = switch (values) {
      [final language, final theme] => (language, theme),
      _ => (null, null),
    };
    return (
      language: AppLanguage.values.firstWhere(
        (value) => value.name == language,
        orElse: () => AppLanguage.system,
      ),
      themeMode: ThemeMode.values.firstWhere(
        (value) => value.name == theme,
        orElse: () => ThemeMode.system,
      ),
      saving: false,
    );
  }

  Future<void> save({AppLanguage? language, ThemeMode? themeMode}) async {
    final previous = state.requireValue;
    if (previous.saving) return;
    final next = (
      language: language ?? previous.language,
      themeMode: themeMode ?? previous.themeMode,
      saving: false,
    );
    if (previous == next) return;

    final preferences = ref.read(appSettingsPreferencesProvider);
    state = AsyncData((language: previous.language, themeMode: previous.themeMode, saving: true));
    var applied = previous;
    try {
      await preferences.setStringList(_key, [next.language.name, next.themeMode.name]);
      applied = next;
    } finally {
      if (ref.mounted) state = AsyncData(applied);
    }
  }
}
