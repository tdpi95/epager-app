import 'package:flutter/material.dart';

import 'features/devices/devices_screen.dart';
import 'l10n/app_localizations.dart';
import 'ui/app_theme.dart';

class EpagerApp extends StatelessWidget {
  const EpagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const DevicesScreen(),
    );
  }
}
