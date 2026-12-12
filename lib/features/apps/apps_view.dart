import 'dart:async';

import 'package:flutter/material.dart';

import '../../ble/board_link.dart';
import '../../l10n/app_localizations.dart';
import '../../protocol/protocol.dart';
import '../../session/board_requests.dart';
import '../../session/board_session.dart';
import '../../ui/labels.dart';
import '../../ui/widgets.dart';
import '../demo/demo_views.dart';
import '../devices/board_controller.dart';

/// The board's seen apps with their allow/block/default policy (protocol.md §5).
class AppsView extends StatefulWidget {
  const AppsView({super.key, required this.controller});

  final BoardController controller;

  @override
  State<AppsView> createState() => _AppsViewState();
}

class _AppsViewState extends State<AppsView> {
  static const List<int> _policies = [AppPolicy.default_, AppPolicy.allow, AppPolicy.block];

  String _query = '';

  BoardController get controller => widget.controller;

  static String _title(AppEntry app) => app.name?.isNotEmpty ?? false ? app.name! : app.appId;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final apps = controller.apps;
    if (apps == null) {
      return ListView(
        children: [EmptyState(icon: Icons.link_off, body: l.notConnectedHint)],
      );
    }
    final enabled = controller.canWrite;
    final query = _query.trim().toLowerCase();
    final shown = [
      for (final app in apps)
        if (query.isEmpty ||
            _title(app).toLowerCase().contains(query) ||
            app.appId.toLowerCase().contains(query))
          app,
    ]..sort((a, b) => _title(a).toLowerCase().compareTo(_title(b).toLowerCase()));
    return RefreshIndicator(
      edgeOffset: MediaQuery.paddingOf(context).top,
      onRefresh: controller.refreshApps,
      child: ListView(
        padding: tabListPadding(context),
        children: [
          if (controller.endpoint is DemoEndpoint) const ScrollingDemoBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.appsHint,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                PopupMenuButton<void>(
                  enabled: enabled && apps.isNotEmpty,
                  itemBuilder: (_) => [
                    if (controller.supportsAppIcons)
                      PopupMenuItem(
                        enabled: !controller.syncingAppIcons,
                        onTap: () => unawaited(controller.syncAppIcons()),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.image_outlined),
                          title: Text(l.appsSendIcons),
                        ),
                      ),
                    PopupMenuItem(
                      onTap: () => _forgetAll(context),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.delete_sweep_outlined),
                        title: Text(l.appsForgetAll),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (apps.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SearchBar(
                hintText: l.appsSearch,
                leading: const Icon(Icons.search),
                elevation: const WidgetStatePropertyAll(0),
                backgroundColor: WidgetStatePropertyAll(theme.cardTheme.color),
                padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
          if (controller.iconError != null && !controller.syncingAppIcons)
            NoteCard(
              key: const ValueKey('icons-error'),
              icon: Icons.error_outline,
              text: l.appsIconsFailed(_reason(controller.iconError!)),
              background: scheme.errorContainer,
              foreground: scheme.onErrorContainer,
            ),
          if (controller.syncingAppIcons)
            NoteCard(
              key: const ValueKey('icons-syncing'),
              icon: Icons.sync,
              text: l.appsSendingIcons,
            ),
          if (apps.isEmpty)
            EmptyState(icon: Icons.apps_outlined, body: l.appsEmpty)
          else if (shown.isEmpty)
            EmptyState(icon: Icons.search_off, body: l.appsNoMatch)
          else
            SectionCard(
              children: [
                for (final app in shown)
                  ListTile(
                    key: ValueKey('app-${app.appId}'),
                    leading: _AppAvatar(
                      name: _title(app),
                      onBoard: controller.supportsAppIcons
                          ? controller.hasAppIcon(app.appId)
                          : null,
                    ),
                    title: Text(_title(app), maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [
                        if (app.name?.isNotEmpty ?? false) app.appId,
                        if (app.source == NotifSource.android) l.appSourceAndroid,
                        if (app.source == NotifSource.ancs) l.appSourceIos,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _policyMenu(context, app, enabled),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _policyMenu(BuildContext context, AppEntry app, bool enabled) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (app.policy) {
      AppPolicy.allow => (scheme.primaryContainer, scheme.onPrimaryContainer),
      AppPolicy.block => (scheme.errorContainer, scheme.onErrorContainer),
      _ => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return ChoiceMenu<int>(
      value: app.policy,
      options: _policies,
      label: (p) => enumLabel(l, 'app_policy', p),
      background: background,
      foreground: foreground,
      onChanged: enabled ? (p) => _run(context, controller.setAppPolicy(app.appId, p)) : null,
      extra: [
        ChoiceMenuAction(
          icon: Icons.delete_outline,
          label: l.forget,
          onPressed: enabled ? () => _run(context, controller.forgetApps([app.appId])) : null,
        ),
      ],
    );
  }

  static String _reason(Object e) => e is BoardStatusException
      ? '${statusLabel(e.status)}, ${e.messageName}'
      : e.runtimeType.toString();

  Future<void> _forgetAll(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.appsForgetAllConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l.forget)),
        ],
      ),
    );
    if (confirmed == true && context.mounted) await _run(context, controller.forgetApps());
  }

  Future<void> _run(BuildContext context, Future<WriteOutcome> write) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    if (await write == WriteOutcome.ok) return;
    final status = controller.lastWriteStatus;
    messenger.showSnackBar(
      SnackBar(
        content: Text(status == null ? l.writeFailedLink : l.writeFailed(statusLabel(status))),
      ),
    );
  }
}

/// First letter of the app's name; a small badge tells whether its icon is on the board (null:
/// this phone cannot send icons, no badge).
class _AppAvatar extends StatelessWidget {
  const _AppAvatar({required this.name, required this.onBoard});

  final String name;
  final bool? onBoard;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final letter = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return SizedBox.square(
      dimension: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Text(
              letter,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: scheme.onSecondaryContainer),
            ),
          ),
          if (onBoard != null)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color ?? scheme.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  onBoard! ? Icons.image_outlined : Icons.hide_image_outlined,
                  size: 14,
                  color: onBoard! ? scheme.primary : scheme.outline,
                  semanticLabel: onBoard! ? l.appIconOnBoard : l.appIconMissing,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
