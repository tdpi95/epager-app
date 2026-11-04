// Building blocks shared by the screens: grouped sections, icon badges, empty states and a compact
// choice menu.
import 'package:flutter/material.dart';

import '../protocol/protocol.dart';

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

/// A pill showing the current choice; tapping it opens a menu of [options]. [extra] adds more
/// menu entries after a divider (e.g. "Forget").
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
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onChanged != null;
    final fg = foreground ?? scheme.onSecondaryContainer;
    final current = value;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        for (final option in options)
          MenuItemButton(
            leadingIcon: SizedBox(
              width: 24,
              child: option == current ? Icon(Icons.check, color: scheme.primary) : null,
            ),
            onPressed: !enabled
                ? null
                : () {
                    if (option != current) onChanged!(option);
                  },
            child: Text(label(option)),
          ),
        if (extra.isNotEmpty) ...[const Divider(), ...extra],
      ],
      builder: (context, controller, _) => Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Material(
          color: background ?? scheme.secondaryContainer,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: enabled
                ? () => controller.isOpen ? controller.close() : controller.open()
                : null,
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

/// Icon for a board model.
IconData boardIcon(int? variant) => switch (variant) {
  Variant.paper => Icons.sticky_note_2_outlined,
  Variant.lcd => Icons.tv_outlined,
  _ => Icons.developer_board,
};
