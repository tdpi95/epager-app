// Demo board UI: the entry on the boards screen, the "simulated" banner, and what the board received.
import 'package:flutter/material.dart';

import '../../ble/board_link.dart';
import '../../l10n/app_localizations.dart';
import '../../protocol/protocol.dart';
import '../../ui/widgets.dart';
import 'demo_board.dart';

String demoBoardName(AppLocalizations l, int variant) =>
    variant == Variant.lcd ? l.demoBoardLcd : l.demoBoardPaper;

/// "Try without a board": one entry per demo variant.
class DemoBoardsSection extends StatelessWidget {
  const DemoBoardsSection({super.key, required this.onOpen});

  final void Function(DemoEndpoint endpoint, String name) onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return SectionCard(
      title: l.demoSectionTitle,
      children: [
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(
            l.demoSectionHint,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        for (final variant in DemoBoards.variants)
          ListTile(
            key: ValueKey('demo-board-$variant'),
            leading: IconBadge(
              variant == Variant.lcd ? Icons.tv_outlined : Icons.crop_square,
              color: scheme.tertiary,
            ),
            title: Text(demoBoardName(l, variant)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onOpen(DemoEndpoint(variant), demoBoardName(l, variant)),
          ),
      ],
    );
  }
}

/// The first item in a demo tab. The gap lets the list catch up without covering the banner.
class ScrollingDemoBanner extends StatelessWidget {
  const ScrollingDemoBanner({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const DemoBanner();
    const gap = 20.0;
    final position = Scrollable.of(context).position;
    return Padding(
      padding: const EdgeInsets.only(bottom: gap),
      child: ListenableBuilder(
        listenable: position,
        child: const DemoBanner(),
        builder: (context, child) => Transform.translate(
          offset: Offset(0, (position.pixels * 0.5).clamp(0.0, gap)),
          child: child,
        ),
      ),
    );
  }
}

class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return NoteCard(
      key: const ValueKey('demo-banner'),
      icon: Icons.science_outlined,
      text: AppLocalizations.of(context).demoBanner,
      background: scheme.tertiaryContainer,
      foreground: scheme.onTertiaryContainer,
      maxLines: 3,
    );
  }
}

/// The last notification the demo board got and whether its filters showed it.
class DemoReceivedCard extends StatelessWidget {
  const DemoReceivedCard({super.key, required this.board, required this.canForward});

  final DemoBoard board;

  /// This phone forwards notifications (Android); iOS boards get them from iOS instead.
  final bool canForward;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return ListenableBuilder(
      listenable: Listenable.merge([board.lastReceived, board.shownCount]),
      builder: (context, _) {
        final last = board.lastReceived.value;
        return SectionCard(
          key: const ValueKey('demo-received'),
          title: l.demoReceivedTitle,
          children: [
            if (last == null)
              ListTile(
                leading: const Icon(Icons.inbox_outlined),
                title: Text(
                  canForward ? l.demoNothingYetAndroid : l.demoNothingYetIos,
                  style: muted,
                ),
              )
            else
              ListTile(
                leading: Icon(
                  last.shown ? Icons.mark_chat_read_outlined : Icons.visibility_off_outlined,
                ),
                title: Text(
                  last.title.isEmpty ? last.appName : '${last.appName} · ${last.title}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(_outcome(l, last.hiddenBy)),
              ),
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: Text(l.demoShownCount(board.shownCount.value)),
            ),
          ],
        );
      },
    );
  }

  static String _outcome(AppLocalizations l, DemoHiddenReason? reason) => switch (reason) {
    null => l.demoShown,
    DemoHiddenReason.appPolicy => l.demoHiddenAppPolicy,
    DemoHiddenReason.category => l.demoHiddenCategory,
    DemoHiddenReason.priority => l.demoHiddenPriority,
    DemoHiddenReason.silent => l.demoHiddenSilent,
    DemoHiddenReason.quietHours => l.demoHiddenQuietHours,
  };
}
