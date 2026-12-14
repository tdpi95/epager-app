import 'dart:async';

import 'package:flutter/material.dart';

import '../../ble/board_link.dart';
import '../../l10n/app_localizations.dart';
import '../../protocol/protocol.dart';
import '../../ui/widgets.dart';
import '../apps/apps_view.dart';
import '../ota/ota_screen.dart';
import '../settings/settings_view.dart';
import '../status/status_view.dart';
import 'board_controller.dart';

/// One board: owns its [BoardController] (connects when shown, disconnects when closed).
class DeviceScreen extends StatefulWidget {
  const DeviceScreen({
    super.key,
    required this.controller,
    required this.fallbackName,
    this.nickname,
    this.onConnected,
    this.disposeController = true,
  });

  final BoardController controller;
  final String fallbackName;

  /// Optional user-chosen name stored by the app; it does not rename the BLE peripheral.
  final String? nickname;

  /// Called after each successful connection (e.g. to remember the board).
  final void Function(Capabilities caps)? onConnected;
  final bool disposeController;

  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> {
  BoardController get _c => widget.controller;
  ConnectionPhase? _lastPhase;
  int _tab = 0;

  // Fixed banners need their own space below the toolbar.
  bool get _hasBanner {
    final compatibility = _c.compatibility;
    return (_c.phase != ConnectionPhase.connected && _c.phase != ConnectionPhase.connecting) ||
        (compatibility != null &&
            (compatibility.status != CompatibilityStatus.compatible || compatibility.boardIsNewer));
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    unawaited(_c.connect());
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    if (widget.disposeController) _c.dispose();
    super.dispose();
  }

  void _onChange() {
    final phase = _c.phase;
    if (phase == ConnectionPhase.connected && _lastPhase != ConnectionPhase.connected) {
      final caps = _c.capabilities;
      if (caps != null) widget.onConnected?.call(caps);
    }
    _lastPhase = phase;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) => Scaffold(
        extendBody: true,
        extendBodyBehindAppBar: !_hasBanner,
        appBar: AppBar(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0),
          flexibleSpace: frostedHeader(context),
          title: _DeviceTitle(
            name: widget.nickname ?? _c.capabilities?.deviceName ?? widget.fallbackName,
            phase: _c.phase,
          ),
          bottom: _c.phase == ConnectionPhase.connecting
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              : null,
        ),
        body: Column(
          children: [
            ConnectionBar(controller: _c),
            CompatibilityBanner(
              compatibility: _c.compatibility,
              onUpdateFirmware: canOfferOta(_c) ? () => openOtaScreen(context, _c) : null,
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: KeyedSubtree(
                  key: ValueKey(_tab),
                  child: switch (_tab) {
                    0 => StatusView(controller: _c),
                    1 => SettingsView(controller: _c),
                    _ => AppsView(controller: _c),
                  },
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: FrostedBar(
          child: NavigationBar(
            backgroundColor:
                (NavigationBarTheme.of(context).backgroundColor ??
                        Theme.of(context).colorScheme.surfaceContainer)
                    .withValues(alpha: 0.78),
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.space_dashboard_outlined),
                selectedIcon: const Icon(Icons.space_dashboard),
                label: l.tabStatus,
              ),
              NavigationDestination(
                icon: const Icon(Icons.tune_outlined),
                selectedIcon: const Icon(Icons.tune),
                label: l.tabSettings,
              ),
              NavigationDestination(
                icon: const Icon(Icons.apps_outlined),
                selectedIcon: const Icon(Icons.apps),
                label: l.tabApps,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Board name with a small connection status line under it.
class _DeviceTitle extends StatelessWidget {
  const _DeviceTitle({required this.name, required this.phase});

  final String name;
  final ConnectionPhase phase;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Disconnected and failed are explained by the ConnectionBar below the app bar.
    final (status, color) = switch (phase) {
      ConnectionPhase.connected => (l.phaseConnected, Colors.green.shade600),
      ConnectionPhase.connecting => (l.phaseConnecting, scheme.primary),
      _ => (null, scheme.error),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (status != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                status,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
      ],
    );
  }
}

class ConnectionBar extends StatelessWidget {
  const ConnectionBar({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final phase = controller.phase;
    // Connecting shows as a progress line and status in the app bar.
    if (phase == ConnectionPhase.connected || phase == ConnectionPhase.connecting) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    if (controller.selfForgotten) {
      return NoteCard(
        icon: Icons.link_off,
        text: controller.needsBluetoothForget ? l.bondRemoveInSettings : l.bondThisForgotten,
        background: scheme.secondaryContainer,
        foreground: scheme.onSecondaryContainer,
        maxLines: 6,
      );
    }
    if (controller.quietHoursRadioOff) {
      final end = controller.config[ConfigKey.quietEndMin]! as int;
      final time = MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay(hour: end ~/ 60, minute: end % 60),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
      return NoteCard(
        key: const ValueKey('quiet-radio-off'),
        icon: Icons.bedtime_outlined,
        text: l.quietRadioOffNote(time),
        background: scheme.secondaryContainer,
        foreground: scheme.onSecondaryContainer,
        maxLines: 3,
        action: TextButton(onPressed: controller.connect, child: Text(l.reconnect)),
      );
    }
    final error = controller.lastError;
    final text = switch (phase) {
      ConnectionPhase.failed when error is PairedPhoneDroppedException =>
        l.connectPairedPhoneDropped,
      ConnectionPhase.failed when error is PairingFailedException => l.connectPairingFailed,
      ConnectionPhase.failed when error != null => l.connectError('$error'),
      ConnectionPhase.failed => l.phaseFailed,
      _ => l.phaseDisconnected,
    };
    return NoteCard(
      icon: Icons.link_off,
      text: text,
      background: scheme.errorContainer,
      foreground: scheme.onErrorContainer,
      maxLines: error is PairedPhoneDroppedException || error is PairingFailedException ? 6 : 3,
      action: TextButton(onPressed: controller.connect, child: Text(l.reconnect)),
    );
  }
}

/// "Update firmware" / "update app" when the contract major differs (protocol.md §4).
class CompatibilityBanner extends StatelessWidget {
  const CompatibilityBanner({super.key, required this.compatibility, this.onUpdateFirmware});

  final Compatibility? compatibility;

  /// Opens the firmware update; shown when the board's firmware is the older side.
  final VoidCallback? onUpdateFirmware;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final compat = compatibility;
    if (compat == null) return const SizedBox.shrink();
    final (text, warning) = switch (compat.status) {
      CompatibilityStatus.updateFirmware => (l.compatUpdateFirmware(compat.boardVersion), true),
      CompatibilityStatus.updateApp => (l.compatUpdateApp(compat.boardVersion), true),
      CompatibilityStatus.unknown => (l.compatUnknown, true),
      CompatibilityStatus.compatible when compat.boardIsNewer => (l.compatBoardNewer, false),
      CompatibilityStatus.compatible => (null, false),
    };
    if (text == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return NoteCard(
      key: const ValueKey('compat-banner'),
      icon: warning ? Icons.system_update : Icons.info_outline,
      text: text,
      background: warning ? scheme.errorContainer : scheme.secondaryContainer,
      foreground: warning ? scheme.onErrorContainer : scheme.onSecondaryContainer,
      action: compat.status == CompatibilityStatus.updateFirmware && onUpdateFirmware != null
          ? TextButton(onPressed: onUpdateFirmware, child: Text(l.otaUpdateFirmwareAction))
          : null,
    );
  }
}
