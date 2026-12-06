import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../ble/board_link.dart';
import '../../l10n/app_localizations.dart';
import '../../platform_features.dart';
import '../../protocol/protocol.dart';
import '../../ui/labels.dart';
import '../../ui/widgets.dart';
import '../demo/demo_views.dart';
import '../devices/board_controller.dart';
import '../devices/board_management_screen.dart';
import '../forwarding/forwarding_screen.dart';
import '../forwarding/notification_platform.dart';

class StatusView extends ConsumerWidget {
  const StatusView({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final caps = controller.capabilities;
    final status = controller.status;
    final platform = ref.watch(platformFeaturesProvider);
    if (caps == null) {
      return ListView(
        children: [EmptyState(icon: Icons.link_off, body: l.notConnectedHint)],
      );
    }
    final battery = controller.battery;
    final canConfigure = controller.compatibility?.canConfigure ?? false;
    final manageWifi = canConfigure && caps.hasWifiList;
    final manageBonds = canConfigure && caps.has(Features.bonds);
    final bondedCount = status?.bondedCount;
    final stats = [
      if (status != null) ...[
        if (status.externalPower != ExternalPower.unknown)
          status.externalPower == ExternalPower.yes
              ? _Stat(Icons.power, l.externalPower, l.powerYes)
              : _Stat(Icons.power_off_outlined, l.externalPower, l.powerNo),
        if (!manageBonds && bondedCount != null)
          _Stat(Icons.smartphone, l.bondedCount, '$bondedCount'),
        if (caps.has(Features.ota)) _Stat(Icons.system_update, l.otaState, _ota(l, status)),
      ],
    ];
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        _BoardHero(
          capabilities: caps,
          battery: caps.has(Features.battery) || battery != null ? (battery,) : null,
          charging: status?.externalPower == ExternalPower.yes,
          displayKind: _displayKind(l, caps.display),
        ),
        if (manageWifi || manageBonds)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Card(
              child: Column(
                children: [
                  if (manageWifi)
                    ListTile(
                      leading: const Icon(Icons.wifi),
                      title: Text(l.wifiNetworks),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: controller.canWrite
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => WifiNetworksScreen(controller: controller),
                              ),
                            )
                          : null,
                    ),
                  if (manageBonds)
                    ListTile(
                      leading: const Icon(Icons.smartphone),
                      title: Text(l.bondedCount),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (bondedCount != null) Text('$bondedCount'),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      onTap: controller.canWrite
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => PairedPhonesScreen(controller: controller),
                              ),
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ),
        if (canConfigure)
          NotificationSourceCard(
            capabilities: caps,
            platform: platform,
            notifications: platform.canForwardNotifications
                ? ref.watch(notificationPlatformProvider)
                : null,
            onSetUp: platform.canForwardNotifications
                ? () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ForwardingScreen(
                        platform: ref.read(notificationPlatformProvider),
                        forwarder: ref.read(notificationForwarderProvider),
                        controller: controller,
                      ),
                    ),
                  )
                : null,
          ),
        if (controller.endpoint case DemoEndpoint(:final variant))
          DemoReceivedCard(
            board: ref.watch(demoBoardsProvider).of(variant),
            canForward: platform.canForwardNotifications,
          ),
        if (stats.isNotEmpty) _StatGrid(stats),
        SectionCard(
          title: l.statusAbout,
          children: [
            _InfoRow(Icons.memory, l.firmwareVersion, caps.firmwareVersion),
            _InfoRow(Icons.handshake_outlined, l.contractVersion, caps.contractVersion),
            if (status?.uptimeS != null)
              _InfoRow(Icons.timer_outlined, l.uptime, _duration(status!.uptimeS!)),
          ],
        ),
      ],
    );
  }

  static String _ota(AppLocalizations l, DeviceStatus s) => switch (s.otaState) {
    OtaState.pendingVerify => l.otaPendingVerify,
    OtaState.rolledBack => l.otaRolledBack,
    OtaState.updated => l.otaUpdated,
    _ => l.otaNone,
  };

  static String _displayKind(AppLocalizations l, DisplayInfo d) => switch (d.resolvedType) {
    DisplayType.epaperBw => l.displayEpaper,
    DisplayType.lcdColor => l.displayLcd,
    _ => l.unknown,
  };

  static String _duration(int seconds) {
    final d = Duration(seconds: seconds);
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    return h >= 24 ? '${d.inDays} d ${h.remainder(24)} h' : '$h:$m';
  }
}

/// Where the board's notifications come from on this platform. iOS: from iOS itself (ANCS), never
/// from this app. Android: forwarded by this app; the card follows the phone's forwarding setup and
/// is hidden once forwarding is fully on.
class NotificationSourceCard extends StatefulWidget {
  const NotificationSourceCard({
    super.key,
    required this.capabilities,
    required this.platform,
    this.notifications,
    this.onSetUp,
  });

  final Capabilities capabilities;
  final PlatformFeatures platform;

  /// Reads the Android forwarding setup; only where this app forwards notifications.
  final NotificationPlatform? notifications;

  /// Opens forwarding setup; only where this app forwards notifications. Completes on return.
  final Future<void> Function()? onSetUp;

  @override
  State<NotificationSourceCard> createState() => _NotificationSourceCardState();
}

class _NotificationSourceCardState extends State<NotificationSourceCard>
    with WidgetsBindingObserver {
  AndroidOnboardingState? _setup;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(NotificationSourceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notifications != widget.notifications) unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Access is granted and revoked in system settings, outside the app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final notifications = widget.notifications;
    if (notifications == null) return;
    AndroidOnboardingState? setup;
    try {
      setup = await notifications.onboardingState();
    } catch (_) {
      setup = null; // unknown: show the setup hint
    }
    if (mounted) setState(() => _setup = setup);
  }

  Future<void> _openSetup() async {
    await widget.onSetUp?.call();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final capabilities = widget.capabilities;
    final platform = widget.platform;
    final forwards =
        !platform.osSharesNotifications &&
        capabilities.has(Features.androidNotifications) &&
        platform.canForwardNotifications;
    final setup = _setup;
    final access = setup?.notificationAccess ?? false;
    // Forwarding fully on: nothing to tell or fix, so no card.
    if (forwards && access && (setup?.serviceEnabled ?? false)) return const SizedBox.shrink();
    final (title, body) = platform.osSharesNotifications
        ? capabilities.has(Features.ancs)
              // TODO(hw-verify): H3, the exact iOS steps and wording for notification sharing.
              ? (l.notifIosTitle, l.notifIosBody)
              : (l.notifIosTitle, l.notifUnsupported)
        : !forwards
        ? (l.notifAndroidTitle, l.notifUnsupported)
        : access
        ? (l.notifAndroidTitle, l.notifAndroidAccessOnly)
        : (l.notifAndroidTitle, l.notifAndroidNotSetUp);
    return Padding(
      key: const ValueKey('notification-source'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconBadge(Icons.notifications_active_outlined, color: scheme.tertiary),
                  const SizedBox(width: 14),
                  Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                body,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (forwards && widget.onSetUp != null) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.tonal(onPressed: _openSetup, child: Text(l.forwardingSetUp)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Model, display and battery at a glance.
class _BoardHero extends StatelessWidget {
  const _BoardHero({
    required this.capabilities,
    required this.battery,
    required this.charging,
    required this.displayKind,
  });

  final Capabilities capabilities;

  /// Null: the board has no battery. A null percentage inside: battery level not known.
  final (int?,)? battery;
  final bool charging;
  final String displayKind;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = scheme.onPrimaryContainer;
    final display = capabilities.display;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.primaryContainer, scheme.tertiaryContainer],
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(boardIcon(capabilities.variant), size: 36, color: fg),
                  const SizedBox(height: 16),
                  Text(
                    enumLabel(l, 'variant', capabilities.variant),
                    style: theme.textTheme.headlineSmall?.copyWith(color: fg),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l.displayDesc(display.width, display.height, displayKind),
                    style: theme.textTheme.bodyMedium?.copyWith(color: fg.withValues(alpha: 0.8)),
                  ),
                ],
              ),
            ),
            if (battery case (final pct,)) _BatteryRing(percent: pct, charging: charging),
          ],
        ),
      ),
    );
  }
}

class _BatteryRing extends StatelessWidget {
  const _BatteryRing({required this.percent, required this.charging});

  final int? percent;
  final bool charging;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = scheme.onPrimaryContainer;
    final pct = percent;
    final low = pct != null && pct <= 15;
    return SizedBox.square(
      dimension: 104,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: pct == null ? 0 : pct / 100,
            strokeWidth: 8,
            strokeCap: StrokeCap.round,
            color: low ? scheme.error : scheme.primary,
            backgroundColor: fg.withValues(alpha: 0.12),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  pct == null ? '–' : '$pct %',
                  style: theme.textTheme.titleLarge?.copyWith(color: fg),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (charging) Icon(Icons.bolt, size: 14, color: fg),
                    Text(l.battery, style: theme.textTheme.labelSmall?.copyWith(color: fg)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat {
  const _Stat(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;
}

/// Live readings as tiles, two per row.
class _StatGrid extends StatelessWidget {
  const _StatGrid(this.stats);

  final List<_Stat> stats;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Column(
      children: [
        for (var i = 0; i < stats.length; i += 2)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _StatTile(stats[i])),
                  const SizedBox(width: 12),
                  Expanded(
                    child: i + 1 < stats.length ? _StatTile(stats[i + 1]) : const SizedBox(),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.stat);

  final _Stat stat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            IconBadge(stat.icon, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(stat.value, style: theme.textTheme.titleMedium),
                  Text(
                    stat.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(label),
    trailing: Text(
      value,
      style: Theme.of(context).textTheme.bodyLarge
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}
