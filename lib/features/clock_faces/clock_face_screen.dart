import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../protocol/protocol.dart';
import '../../ui/labels.dart';
import '../../ui/widgets.dart';
import '../devices/board_controller.dart';
import '../settings/settings_schema.dart';
import '../settings/settings_view.dart';
import 'face_options.dart';

/// Picks `ui.clock_face_id` from previews: Classic, the board's built-in faces and the face in use.
/// Tapping a face uses it at once (the board restores that face's own options) and, if it has
/// options, opens them (`ui.clock_face_opts`) in a sheet, each written as soon as it is changed;
/// tapping the face in use opens its options again.
class ClockFaceScreen extends StatefulWidget {
  const ClockFaceScreen({super.key, required this.controller});

  final BoardController controller;

  @override
  State<ClockFaceScreen> createState() => _ClockFaceScreenState();
}

const _gap = 12.0;
const _maxTileWidth = 220.0;

class _ClockFaceScreenState extends State<ClockFaceScreen> {
  /// The face being written, until the board has answered.
  String? _pending;

  /// A write (face or option) is waiting for the board.
  bool _busy = false;

  Future<void> _select(String id) async {
    setState(() => _pending = id);
    final outcome = await _write(ConfigKey.uiClockFaceId, id);
    if (!mounted) return;
    setState(() => _pending = null);
    if (outcome == WriteOutcome.ok && _hasOptions(id)) _openOptions();
  }

  /// [id] is the face in use and has options this app can edit on this board.
  bool _hasOptions(String id) {
    final c = widget.controller;
    final caps = c.capabilities;
    return caps != null &&
        c.config[ConfigKey.uiClockFaceId] == id &&
        c.config[ConfigKey.uiClockFaceOpts] is String &&
        faceOptionsFor(id, caps.variantName).isNotEmpty;
  }

  Future<WriteOutcome> _write(int key, Object value) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    final outcome = await widget.controller.setConfig(key, value);
    if (mounted) setState(() => _busy = false);
    final text = writeOutcomeMessage(l, outcome, widget.controller.lastWriteStatus);
    if (text != null) messenger.showSnackBar(SnackBar(content: Text(text)));
    return outcome;
  }

  void _openOptions() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _FaceOptionsSheet(controller: widget.controller),
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.keyClockFace)),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final c = widget.controller;
          final caps = c.capabilities;
          final current = c.config[ConfigKey.uiClockFaceId];
          if (caps == null || current is! String || !caps.hasClockFaces) {
            return ListView(
              children: [EmptyState(icon: Icons.link_off, body: l.notConnectedHint)],
            );
          }
          final enabled = c.canWrite && !_busy;
          final faces = clockFaceChoices(caps, current);
          final storedOptions = c.config[ConfigKey.uiClockFaceOpts];
          final stored = storedOptions is String ? decodeFaceOptions(storedOptions) : <int, int>{};
          final aspectRatio = caps.display.width / caps.display.height;
          final board = caps.variantName;
          return CustomScrollView(
            key: const ValueKey('clock-face-grid'),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(_gap, _gap, _gap, 24),
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.crossAxisExtent;
                    final columns = ((width + _gap) / (_maxTileWidth + _gap)).ceil();
                    final tileWidth = (width - _gap * (columns - 1)) / columns;
                    // The card's padding, the preview at the panel's shape, and the name below it.
                    final nameHeight = MediaQuery.textScalerOf(context).scale(22);
                    final tileHeight = (tileWidth - 16) / aspectRatio + 16 + 8 + nameHeight;
                    return SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: _gap,
                        crossAxisSpacing: _gap,
                        mainAxisExtent: tileHeight,
                      ),
                      itemCount: faces.length,
                      itemBuilder: (context, i) {
                        final id = faces[i];
                        return _FaceCard(
                          key: ValueKey('clock-face-$id'),
                          id: id,
                          board: board,
                          // Only the face in use has stored options; the others show their defaults.
                          options: id == current ? stored : const {},
                          aspectRatio: aspectRatio,
                          selected: id == current,
                          hasOptions: faceOptionsFor(id, board).isNotEmpty,
                          writing: id == _pending,
                          onTap: id == current
                              ? (_hasOptions(id) ? _openOptions : null)
                              : (enabled ? () => _select(id) : null),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FaceCard extends StatelessWidget {
  const _FaceCard({
    super.key,
    required this.id,
    required this.board,
    required this.options,
    required this.aspectRatio,
    required this.selected,
    required this.hasOptions,
    required this.writing,
    required this.onTap,
  });

  final String id;
  final String board;
  final Map<int, int> options;
  final double aspectRatio;
  final bool selected;

  /// Tapping it opens the face's options (once it is in use).
  final bool hasOptions;
  final bool writing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = clockFaceLabel(l, id);
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 3 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: aspectRatio,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _Framed(
                            child: FacePreview(id: id, board: board, options: options),
                          ),
                          if (writing)
                            ColoredBox(
                              color: scheme.surface.withValues(alpha: 0.6),
                              child: const Center(child: CircularProgressIndicator()),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: selected ? scheme.primary : null,
                        ),
                      ),
                    ),
                    if (hasOptions)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Icon(Icons.tune, size: 18, color: scheme.onSurfaceVariant),
                      ),
                    if (selected)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Icon(Icons.check_circle, size: 20, color: scheme.primary),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The preview of face [id] on [board] with the stored [options] (rendered by the pinned firmware's
/// simulator), or a placeholder for a face this app has no preview of (an installed face, a newer
/// built-in one).
class FacePreview extends StatelessWidget {
  const FacePreview({super.key, required this.id, required this.board, this.options = const {}});

  final String id;
  final String board;

  /// Stored option values by id (`ui.clock_face_opts`); missing ones are the defaults.
  final Map<int, int> options;

  @override
  Widget build(BuildContext context) {
    final asset = facePreviewAsset(board, id, options);
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.watch_outlined, color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
    if (asset == null) return placeholder;
    return Image.asset(
      asset,
      fit: BoxFit.contain,
      // The board's own pixels: keep them sharp when scaled up.
      filterQuality: FilterQuality.none,
      // Keep the old image until the new one is decoded, so changing an option does not flash.
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

/// A preview with rounded corners and an edge (white Paper previews on a light card).
class _Framed extends StatelessWidget {
  const _Framed({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ClipRRect(borderRadius: BorderRadius.circular(8), child: child),
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
    ],
  );
}

/// The options of the face in use, with the values in effect (stored, else the default), under a
/// preview of the face drawn with them. Closes itself when the face in use changes or loses its
/// options (a disconnect, another phone).
class _FaceOptionsSheet extends StatefulWidget {
  const _FaceOptionsSheet({required this.controller});

  final BoardController controller;

  @override
  State<_FaceOptionsSheet> createState() => _FaceOptionsSheetState();
}

class _FaceOptionsSheetState extends State<_FaceOptionsSheet> {
  static const _previewHeight = 160.0;

  late final String? _face = widget.controller.config[ConfigKey.uiClockFaceId] as String?;

  /// A write is waiting for the board.
  bool _busy = false;

  /// What went wrong with the last write, shown in the sheet (a snack bar would be under it).
  String? _error;

  bool _closing = false;

  Future<void> _set(FaceOption option, int value) async {
    final l = AppLocalizations.of(context);
    final c = widget.controller;
    final stored = c.config[ConfigKey.uiClockFaceOpts] as String? ?? '';
    setState(() {
      _busy = true;
      _error = null;
    });
    final outcome = await c.setConfig(
      ConfigKey.uiClockFaceOpts,
      setFaceOption(stored, option.id, value),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = writeOutcomeMessage(l, outcome, c.lastWriteStatus);
    });
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final caps = c.capabilities;
        final face = c.config[ConfigKey.uiClockFaceId];
        final hex = c.config[ConfigKey.uiClockFaceOpts];
        final options = caps != null && face is String && face == _face && hex is String
            ? faceOptionsFor(face, caps.variantName)
            : const <FaceOption>[];
        if (caps == null || face is! String || hex is! String || options.isEmpty) {
          _close();
          return const SizedBox.shrink();
        }
        final stored = decodeFaceOptions(hex);
        final change = c.canWrite && !_busy ? _set : null;
        return SingleChildScrollView(
          key: const ValueKey('face-options-sheet'),
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: SizedBox(
                  key: const ValueKey('face-options-preview'),
                  height: _previewHeight,
                  width: _previewHeight * caps.display.width / caps.display.height,
                  child: _Framed(
                    child: FacePreview(id: face, board: caps.variantName, options: stored),
                  ),
                ),
              ),
              if (_error != null)
                NoteCard(
                  icon: Icons.error_outline,
                  text: _error!,
                  background: scheme.errorContainer,
                  foreground: scheme.onErrorContainer,
                ),
              _FaceOptionsList(
                title: l.clockFaceOptionsTitle(clockFaceLabel(l, face)),
                options: options,
                stored: stored,
                onChanged: change,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One row per option, with the value in effect.
class _FaceOptionsList extends StatelessWidget {
  const _FaceOptionsList({
    required this.title,
    required this.options,
    required this.stored,
    required this.onChanged,
  });

  final String title;
  final List<FaceOption> options;
  final Map<int, int> stored;

  /// Null while the board cannot be written to (or a write is waiting).
  final void Function(FaceOption option, int value)? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final vi = l.localeName.startsWith('vi');
    String text(String en, String viText) => vi ? viText : en;
    final change = onChanged;
    return SectionCard(
      title: title,
      children: [
        for (final o in options)
          switch (o.type) {
            FaceOptionType.toggle => SwitchListTile(
              key: ValueKey('face-option-${o.id}'),
              title: Text(text(o.en, o.vi)),
              value: o.valueIn(stored) == 1,
              onChanged: change == null ? null : (on) => change(o, on ? 1 : 0),
            ),
            FaceOptionType.choice => ListTile(
              key: ValueKey('face-option-${o.id}'),
              title: Text(text(o.en, o.vi)),
              enabled: change != null,
              trailing: ChoiceMenu<int>(
                value: o.valueIn(stored),
                options: [for (var i = 0; i <= o.max; i++) i],
                label: (i) => text(o.choices[i].en, o.choices[i].vi),
                onChanged: change == null ? null : (i) => change(o, i),
              ),
            ),
            _ => _ColourOption(
              // colour: the generator emits no other type
              key: ValueKey('face-option-${o.id}'),
              option: o,
              value: o.valueIn(stored),
              label: text,
              onChanged: change == null ? null : (i) => change(o, i),
            ),
          },
      ],
    );
  }
}

/// A colour option: its name and the chosen colour's, then one swatch per colour.
class _ColourOption extends StatelessWidget {
  const _ColourOption({
    super.key,
    required this.option,
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final FaceOption option;
  final int value;
  final String Function(String en, String vi) label;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chosen = option.choices[value];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(label(option.en, option.vi)),
          enabled: onChanged != null,
          trailing: Text(
            label(chosen.en, chosen.vi),
            style: theme.textTheme.bodyLarge?.copyWith(color: scheme.primary),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (var i = 0; i <= option.max; i++)
                _Swatch(
                  colour: Color(0xff000000 | (option.choices[i].colour ?? 0)),
                  name: label(option.choices[i].en, option.choices[i].vi),
                  selected: i == value,
                  onTap: onChanged == null || i == value ? null : () => onChanged!(i),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.colour,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final Color colour;
  final String name;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = colour.computeLuminance() > 0.5;
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: Tooltip(
        message: name,
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colour,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 3 : 1,
              ),
            ),
            child: selected
                ? Icon(Icons.check, size: 20, color: light ? Colors.black : Colors.white)
                : null,
          ),
        ),
      ),
    );
  }
}
