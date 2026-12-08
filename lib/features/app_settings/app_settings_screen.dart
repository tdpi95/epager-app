import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/widgets.dart';
import 'app_settings.dart';

class AppSettingsScreen extends ConsumerWidget {
  const AppSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final settings = ref.watch(appSettingsProvider);

    Future<void> update({AppLanguage? language, ThemeMode? themeMode}) async {
      try {
        await ref.read(appSettingsProvider.notifier).save(language: language, themeMode: themeMode);
      } catch (_) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).appSettingsSaveFailed)));
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.appSettingsTitle)),
      body: SafeArea(
        child: settings.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => ListView(
            children: [
              NoteCard(
                icon: Icons.error_outline,
                text: l.appSettingsLoadFailed,
                action: TextButton(
                  onPressed: () => ref.invalidate(appSettingsProvider),
                  child: Text(l.appSettingsRetry),
                ),
              ),
            ],
          ),
          data: (settings) => ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              RadioGroup<AppLanguage>(
                groupValue: settings.language,
                onChanged: (language) => update(language: language),
                child: SectionCard(
                  title: l.appSettingsLanguage,
                  children: [
                    for (final language in AppLanguage.values)
                      RadioListTile<AppLanguage>(
                        value: language,
                        enabled: !settings.saving,
                        title: Text(switch (language) {
                          AppLanguage.system => l.appSettingsSystem,
                          AppLanguage.en => 'English',
                          AppLanguage.vi => 'Tiếng Việt',
                        }),
                      ),
                  ],
                ),
              ),
              RadioGroup<ThemeMode>(
                groupValue: settings.themeMode,
                onChanged: (themeMode) => update(themeMode: themeMode),
                child: SectionCard(
                  title: l.appSettingsTheme,
                  children: [
                    for (final mode in ThemeMode.values)
                      RadioListTile<ThemeMode>(
                        value: mode,
                        enabled: !settings.saving,
                        title: Text(switch (mode) {
                          ThemeMode.system => l.appSettingsSystem,
                          ThemeMode.light => l.appSettingsLight,
                          ThemeMode.dark => l.appSettingsDark,
                        }),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
