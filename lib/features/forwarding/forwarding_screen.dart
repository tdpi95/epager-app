import 'dart:async';

import 'package:flutter/material.dart';

import '../../ble/board_link.dart';
import '../../l10n/app_localizations.dart';
import '../../session/board_requests.dart';
import '../../ui/widgets.dart';
import '../devices/board_controller.dart';
import 'notification_forwarder.dart';
import 'notification_platform.dart';

class ForwardingScreen extends StatefulWidget {
  const ForwardingScreen({
    super.key,
    required this.platform,
    required this.forwarder,
    this.controller,
  });

  final NotificationPlatform platform;
  final NotificationForwarder forwarder;
  final BoardController? controller;

  @override
  State<ForwardingScreen> createState() => _ForwardingScreenState();
}

class _ForwardingScreenState extends State<ForwardingScreen> with WidgetsBindingObserver {
  AndroidOnboardingState? _state;
  bool _busy = false;
  bool _associationFailed = false;
  Object? _error;

  String? get _deviceAddress => switch (widget.controller?.endpoint) {
    BleEndpoint(:final deviceId) => deviceId,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      await _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    try {
      final state = await widget.platform.onboardingState(deviceAddress: _deviceAddress);
      if (mounted) setState(() => _state = state);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Title and text of the test notification; the fields start with the default test text.
  Future<({String title, String body})?> _askTestContent() {
    final l = AppLocalizations.of(context);
    final title = TextEditingController(text: NotificationForwarder.defaultTestTitle);
    final body = TextEditingController(text: NotificationForwarder.defaultTestBody);
    return showDialog<({String title, String body})>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.forwardingSendTest),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              autofocus: true,
              decoration: InputDecoration(labelText: l.forwardingTestTitle),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: body,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(labelText: l.forwardingTestBody),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(context, (title: title.text, body: body.text)),
            child: Text(l.forwardingSend),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final state = _state;
    final controller = widget.controller;
    final address = _deviceAddress;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0),
        flexibleSpace: frostedHeader(context),
        title: Text(l.forwardingTitle),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          widget.forwarder,
          if (widget.controller != null) widget.controller!,
        ]),
        builder: (context, _) {
          final connected = controller?.phase == ConnectionPhase.connected;
          final steps = [
            _Step(
              title: l.forwardingBluetooth,
              subtitle: l.forwardingBluetoothBody,
              done: connected,
              onTap: null,
            ),
            _Step(
              title: l.forwardingNotificationAccess,
              subtitle: l.forwardingNotificationAccessBody,
              done: state?.notificationAccess ?? false,
              reopenable: true, // the system screen is where access is turned off and on again
              onTap: _busy ? null : () => _run(widget.platform.openNotificationAccess),
            ),
            _Step(
              title: l.forwardingServiceNotification,
              subtitle: l.forwardingServiceNotificationBody,
              done: state?.postNotifications ?? false,
              onTap: _busy
                  ? null
                  : () => _run(() async {
                      await widget.platform.requestPostNotifications();
                    }),
            ),
            _Step(
              title: l.forwardingCompanion,
              subtitle: address == null
                  ? l.forwardingCompanionSelectBoard
                  : _associationFailed && !(state?.companionAssociated ?? false)
                  ? l.forwardingCompanionRetry
                  : l.forwardingCompanionBody,
              done: state?.companionAssociated ?? false,
              onTap: _busy || address == null
                  ? null
                  : () => _run(() async {
                      setState(() => _associationFailed = false);
                      final associated = await widget.platform.associateCompanion(address);
                      if (mounted) setState(() => _associationFailed = !associated);
                    }),
            ),
            _Step(
              title: l.forwardingBattery,
              subtitle: l.forwardingBatteryBody,
              done: state?.ignoringBatteryOptimizations ?? false,
              optionalLabel: l.optional,
              reopenable: true,
              onTap: _busy ? null : () => _run(widget.platform.openBatterySettings),
            ),
          ];
          final done = steps.where((s) => s.done).length;
          return ListView(
            padding: tabListPadding(context),
            children: [
              NoteCard(icon: Icons.lock_outline, text: l.forwardingPrivacy),
              SectionCard(
                title: l.forwardingSetup,
                trailing: Text(
                  l.forwardingStepsDone(done, steps.length),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                children: [
                  for (var i = 0; i < steps.length; i++) _StepTile(number: i + 1, step: steps[i]),
                ],
              ),
              SectionCard(
                title: l.forwardingSectionService,
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.sync),
                    title: Text(l.forwardingBackground),
                    subtitle: Text(l.forwardingBackgroundBody),
                    value: state?.serviceEnabled ?? false,
                    onChanged: _busy || state == null
                        ? null
                        : (enabled) => _run(() async {
                            if (!enabled) await controller?.disconnect();
                            await widget.platform.setServiceEnabled(enabled);
                            if (enabled) await controller?.connect();
                          }),
                  ),
                  ListTile(
                    leading: Icon(
                      connected ? Icons.link : Icons.link_off,
                      color: connected ? scheme.primary : null,
                    ),
                    title: Text(l.forwardingConnection),
                    subtitle: Text(connected ? l.phaseConnected : l.phaseDisconnected),
                  ),
                  ListTile(
                    leading: const Icon(Icons.notification_add_outlined),
                    title: Text(l.forwardingSendTest),
                    subtitle: widget.forwarder.lastShown == null
                        ? null
                        : Text(
                            widget.forwarder.lastShown!
                                ? l.forwardingTestShown
                                : l.forwardingTestFiltered,
                          ),
                    trailing: const Icon(Icons.send_outlined),
                    enabled: connected,
                    onTap: !connected || _busy
                        ? null
                        : () async {
                            final content = await _askTestContent();
                            if (content == null) return;
                            await _run(() async {
                              await widget.forwarder.sendTestNotification(
                                title: content.title,
                                body: content.body,
                              );
                            });
                          },
                  ),
                ],
              ),
              if (_error != null)
                NoteCard(
                  icon: Icons.error_outline,
                  text: l.forwardingError,
                  background: scheme.errorContainer,
                  foreground: scheme.onErrorContainer,
                ),
              if (controller?.apps case final apps? when apps.isNotEmpty) ...[
                SectionCard(
                  title: l.forwardingSectionApps,
                  children: [
                    for (final app in apps) _AppTile(app: app, forwarder: widget.forwarder),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    l.forwardingAppsHint,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Step {
  const _Step({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.onTap,
    this.optionalLabel,
    this.reopenable = false,
  });

  final String title;
  final String subtitle;
  final bool done;
  final VoidCallback? onTap;
  final String? optionalLabel;

  /// Stays tappable once done, to open the system settings again.
  final bool reopenable;
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.number, required this.step});

  final int number;
  final _Step step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final onTap = step.done && !step.reopenable ? null : step.onTap;
    return ListTile(
      leading: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: step.done ? scheme.primary : null,
          border: step.done ? null : Border.all(color: scheme.outline, width: 1.5),
        ),
        child: step.done
            ? Icon(Icons.check, size: 18, color: scheme.onPrimary)
            : Text('$number', style: theme.textTheme.labelLarge),
      ),
      title: Row(
        children: [
          Flexible(child: Text(step.title)),
          if (step.optionalLabel != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(step.optionalLabel!, style: theme.textTheme.labelSmall),
            ),
          ],
        ],
      ),
      subtitle: Text(step.subtitle),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// One app: the switch forwards it at all; the icon masks its long numbers before sending.
class _AppTile extends StatelessWidget {
  const _AppTile({required this.app, required this.forwarder});

  final AppEntry app;
  final NotificationForwarder forwarder;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final masked = forwarder.maskedApps.contains(app.appId);
    return SwitchListTile(
      title: Text(app.name ?? app.appId),
      subtitle: masked ? Text(l.forwardingMaskNumbersOn) : null,
      secondary: IconButton(
        tooltip: l.forwardingMaskNumbers,
        isSelected: masked,
        icon: const Icon(Icons.visibility_outlined),
        selectedIcon: const Icon(Icons.visibility_off),
        onPressed: () => forwarder.setAppMasked(app.appId, !masked),
      ),
      value: !forwarder.blockedApps.contains(app.appId),
      onChanged: (enabled) => forwarder.setAppEnabled(app.appId, enabled),
    );
  }
}
