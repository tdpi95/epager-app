// Building blocks shared by the screens: grouped sections, icon badges, empty states and a compact
// choice menu.
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../protocol/protocol.dart';

/// Limit backdrop sampling to the bar and keep its controls sharp.
class FrostedBar extends StatelessWidget {
  const FrostedBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14), child: child),
  );
}

Widget frostedHeader(BuildContext context) => FrostedBar(
  child: ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.76),
    child: const SizedBox.expand(),
  ),
);

EdgeInsets tabListPadding(BuildContext context) {
  final insets = MediaQuery.paddingOf(context);
  return EdgeInsets.only(top: insets.top + 8, bottom: insets.bottom + 24);
}

/// A titled group of rows. Each row sits on its own card; the group's outer corners are round and
/// the inner ones nearly square, so the rows read as one block.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.children});

  final String? title;

  /// Shown at the end of the title line (a count, a progress hint, a menu).
  final Widget? trailing;
  final List<Widget> children;

  static const _outer = Radius.circular(20);
  static const _inner = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = children;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null || trailing != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title ?? '',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          for (var i = 0; i < rows.length; i++)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 2),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(
                    top: i == 0 ? _outer : _inner,
                    bottom: i == rows.length - 1 ? _outer : _inner,
                  ),
                ),
                child: rows[i],
              ),
            ),
        ],
      ),
    );
  }
}

/// An icon on a soft tinted square, used as the leading part of rows and tiles.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.color, this.size = 40});

  final IconData icon;

  /// Accent colour; the background is a light tint of it. Defaults to the primary colour.
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(icon, color: accent, size: size * 0.55),
    );
  }
}

/// A short tinted note with an icon (privacy notes, warnings, errors).
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.icon,
    required this.text,
    this.background,
    this.foreground,
    this.action,
    this.maxLines,
  });

  final IconData icon;
  final String text;
  final Color? background;
  final Color? foreground;
  final Widget? action;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = foreground ?? scheme.onSecondaryContainer;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Material(
        color: background ?? scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Icon(icon, color: fg),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  text,
                  maxLines: maxLines,
                  overflow: maxLines == null ? null : TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: fg),
                ),
              ),
              if (action != null) ...[const SizedBox(width: 8), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Large icon with a short explanation, for lists that have nothing to show yet.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, this.title, required this.body, this.action});

  final IconData icon;
  final String? title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
            child: Icon(icon, size: 44, color: scheme.onPrimaryContainer),
          ),
          const SizedBox(height: 20),
          if (title != null) ...[
            Text(title!, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
          ],
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );
  }
}

/// A pill showing the current choice; tapping it opens a menu of [options] under the pill. [extra]
/// adds more menu entries after a divider (e.g. "Forget").
class ChoiceMenu<T> extends StatelessWidget {
  const ChoiceMenu({
    super.key,
    required this.value,
    required this.options,
    required this.label,
    required this.onChanged,
    this.background,
    this.foreground,
    this.extra = const [],
  });

  final T? value;
  final List<T> options;
  final String Function(T) label;

  /// Null disables the menu.
  final ValueChanged<T>? onChanged;
  final Color? background;
  final Color? foreground;
  final List<ChoiceMenuAction> extra;

  // A popup menu (not MenuAnchor): it lines up with the pill's nearer screen edge, so a pill at
  // the end of a row opens a menu right-aligned under it instead of one pushed to the screen edge.
  Future<void> _open(BuildContext pill) async {
    final button = pill.findRenderObject()! as RenderBox;
    final overlay = Navigator.of(pill).overlay!.context.findRenderObject()! as RenderBox;
    const gap = Offset(0, 4);
    final under = Rect.fromPoints(
      button.localToGlobal(button.size.bottomLeft(gap), ancestor: overlay),
      button.localToGlobal(button.size.bottomRight(gap), ancestor: overlay),
    );
    final current = value;
    final picked = await showMenu<VoidCallback>(
      context: pill,
      position: RelativeRect.fromRect(under, Offset.zero & overlay.size),
      items: [
        for (final option in options)
          PopupMenuItem(
            padding: _menuItemPadding,
            value: () {
              if (option != current) onChanged?.call(option);
            },
            child: _MenuRow(
              icon: option == current ? Icons.check : null,
              label: label(option),
              selected: option == current,
            ),
          ),
        if (extra.isNotEmpty) ...[
          const PopupMenuDivider(),
          for (final action in extra)
            PopupMenuItem(
              padding: _menuItemPadding,
              value: action.onPressed,
              enabled: action.onPressed != null,
              child: _MenuRow(icon: action.icon, label: action.label),
            ),
        ],
      ],
    );
    picked?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onChanged != null;
    final fg = foreground ?? scheme.onSecondaryContainer;
    final current = value;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: background ?? scheme.secondaryContainer,
        shape: const StadiumBorder(),
        child: Builder(
          builder: (pill) => InkWell(
            customBorder: const StadiumBorder(),
            onTap: enabled ? () => _open(pill) : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(
                      current == null ? '–' : label(current),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(color: fg),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.expand_more, size: 18, color: fg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _menuItemPadding = EdgeInsets.symmetric(horizontal: 6);

/// One [ChoiceMenu] row; the selected choice sits on a tinted, rounded highlight.
class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.selected = false});

  final IconData? icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onSecondaryContainer : null;
    return SizedBox(
      width: double.infinity, // the highlight spans the menu's width
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: selected
            ? BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: const BorderRadius.all(Radius.circular(10)),
              )
            : null,
        child: Row(
          children: [
            SizedBox(width: 18, child: icon == null ? null : Icon(icon, size: 18, color: fg)),
            const SizedBox(width: 10),
            Text(
              label,
              style: selected ? TextStyle(color: fg, fontWeight: FontWeight.w600) : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// A [ChoiceMenu] entry that is not a choice, such as "Forget".
class ChoiceMenuAction {
  const ChoiceMenuAction({required this.icon, required this.label, this.onPressed});

  final IconData icon;
  final String label;

  /// Null disables the entry.
  final VoidCallback? onPressed;
}

/// Icon for a board model.
IconData boardIcon(int? variant) => switch (variant) {
  Variant.paper => Icons.sticky_note_2_outlined,
  Variant.lcd => Icons.tv_outlined,
  _ => Icons.developer_board,
};
