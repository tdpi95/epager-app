import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../protocol/protocol.dart';
import '../../ui/labels.dart';
import '../../ui/widgets.dart';
import '../devices/board_controller.dart';
import '../devices/board_management_screen.dart';
import 'settings_schema.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final caps = controller.capabilities;
    if (caps == null) {
      return ListView(
        children: [EmptyState(icon: Icons.link_off, body: l.notConnectedHint)],
      );
    }
    final sections = buildSettingsSchema(caps, controller.config);
    final enabled = controller.canWrite;
    return ListView(
      key: const ValueKey('settings-list'),
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        if (controller.compatibility?.canConfigure ?? false) ...[
          if (caps.hasWifiList)
            ListTile(
              leading: const Icon(Icons.wifi),
              title: Text(l.wifiNetworks),
              trailing: const Icon(Icons.chevron_right),
              onTap: enabled
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => WifiNetworksScreen(controller: controller),
                      ),
                    )
                  : null,
            ),
          if (caps.has(Features.bonds))
            ListTile(
              leading: const Icon(Icons.phone_android),
              title: Text(l.bondedCount),
              trailing: const Icon(Icons.chevron_right),
              onTap: enabled
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PairedPhonesScreen(controller: controller),
                      ),
                    )
                  : null,
            ),
        ],
        if (controller.config.isEmpty && !enabled)
          EmptyState(icon: Icons.link_off, body: l.notConnectedHint),
        for (final section in sections)
          SectionCard(
            title: _sectionTitle(l, section.id),
            children: [
              for (final item in section.items)
                SettingTile(
                  key: ValueKey('setting-${item.key}'),
                  item: item,
                  enabled: enabled,
                  onChanged: (value) => _write(context, item.key, value),
                ),
            ],
          ),
        if (controller.config.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Center(
              child: TextButton.icon(
                onPressed: enabled ? () => _reset(context) : null,
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                icon: const Icon(Icons.restart_alt),
                label: Text(l.resetSettings),
              ),
            ),
          ),
      ],
    );
  }

  static String _sectionTitle(AppLocalizations l, SettingsSectionId id) => switch (id) {
    SettingsSectionId.clockFace => l.sectionClockFace,
    SettingsSectionId.notifications => l.sectionNotifications,
    SettingsSectionId.quietHours => l.sectionQuietHours,
    SettingsSectionId.display => l.sectionDisplay,
    SettingsSectionId.weather => l.sectionWeather,
    SettingsSectionId.general => l.sectionGeneral,
    SettingsSectionId.other => l.sectionOther,
  };

  Future<void> _write(BuildContext context, int key, Object value) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    final outcome = await controller.setConfig(key, value);
    _report(messenger, l, outcome);
  }

  Future<void> _reset(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.resetConfirmTitle),
        content: Text(l.resetConfirmBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l.reset)),
        ],
      ),
    );
    if (confirmed != true) return;
    _report(messenger, l, await controller.resetConfig());
  }

  void _report(ScaffoldMessengerState messenger, AppLocalizations l, WriteOutcome outcome) {
    final status = controller.lastWriteStatus;
    final text = switch (outcome) {
      WriteOutcome.ok => null,
      WriteOutcome.conflict => l.writeConflict,
      WriteOutcome.failed when status != null => l.writeFailed(statusLabel(status)),
      WriteOutcome.failed => l.writeFailedLink,
    };
    if (text != null) messenger.showSnackBar(SnackBar(content: Text(text)));
  }
}

/// One config key with the editor the schema chose.
class SettingTile extends StatelessWidget {
  const SettingTile({
    super.key,
    required this.item,
    required this.enabled,
    required this.onChanged,
  });

  final SettingItem item;
  final bool enabled;

  /// Writes the value; completes when the board has answered.
  final Future<void> Function(Object value) onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final title = Text(configKeyLabel(l, item.spec));
    final hint = configKeyHint(l, item.spec);
    final value = item.value;
    final icon = Icon(configKeyIcon(item.spec));
    final valueStyle = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: Theme.of(context).colorScheme.primary);
    switch (item.editor) {
      case ToggleEditor():
        return SwitchListTile(
          secondary: icon,
          title: title,
          subtitle: hint == null ? null : Text(hint),
          value: value as bool,
          onChanged: enabled ? onChanged : null,
        );
      case ChoiceEditor(:final options, :final enumName):
        String label(int v) => enumName != null
            ? enumLabel(l, enumName, v)
            : item.key == ConfigKey.displayOrientation
            ? l.degrees(v * 90)
            : '$v';
        return ListTile(
          leading: icon,
          title: title,
          enabled: enabled,
          trailing: ChoiceMenu<int>(
            value: options.contains(value) ? value as int : null,
            options: options,
            label: label,
            onChanged: enabled ? onChanged : null,
          ),
        );
      case ClockFaceEditor(:final faces):
        // Selecting a face uses it at once; the board restores that face's own options.
        return ListTile(
          leading: icon,
          title: title,
          enabled: enabled,
          trailing: ChoiceMenu<String>(
            value: value as String,
            options: faces,
            label: (id) => clockFaceLabel(l, id),
            onChanged: enabled ? onChanged : null,
          ),
        );
      case BitmaskEditor(:final bitmask, :final bits):
        final mask = value as int;
        final set = bits.where((b) => mask & (1 << b) != 0).length;
        return ListTile(
          leading: icon,
          title: title,
          enabled: enabled,
          subtitle: Text(l.categoriesSummary(set, bits.length)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final result = await showDialog<int>(
              context: context,
              builder: (_) => _BitmaskDialog(
                title: configKeyLabel(l, item.spec),
                bitmask: bitmask,
                bits: bits,
                mask: mask,
              ),
            );
            if (result != null && result != mask) await onChanged(result);
          },
        );
      case NumberEditor(:final min, :final max):
        final n = value as int;
        return ListTile(
          leading: icon,
          title: title,
          enabled: enabled,
          subtitle: Text(switch (item.key) {
            ConfigKey.displayFullRefreshEvery => l.fullRefreshValue(n),
            ConfigKey.weatherIntervalMin => l.minutesValue(n),
            _ => '$n',
          }),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final result = await showDialog<int>(
              context: context,
              builder: (_) =>
                  _NumberDialog(title: configKeyLabel(l, item.spec), value: n, min: min, max: max),
            );
            if (result != null && result != n) await onChanged(result);
          },
        );
      case PercentEditor(:final min, :final max):
        return _PercentTile(
          icon: icon,
          title: title,
          value: value as int,
          min: min,
          max: max,
          enabled: enabled,
          onChanged: onChanged,
        );
      case DurationEditor(:final options):
        return ListTile(
          leading: icon,
          title: title,
          subtitle: hint == null ? null : Text(hint),
          enabled: enabled,
          trailing: ChoiceMenu<int>(
            value: value as int,
            options: options,
            label: (s) => _duration(l, s),
            onChanged: enabled ? onChanged : null,
          ),
        );
      case TimeOfDayEditor():
        final minutes = value as int;
        final time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
        return ListTile(
          leading: icon,
          title: title,
          enabled: enabled,
          trailing: Text(
            MaterialLocalizations.of(context).formatTimeOfDay(
              time,
              alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
            ),
            style: valueStyle,
          ),
          onTap: () async {
            final picked = await showTimePicker(context: context, initialTime: time);
            if (picked == null) return;
            final m = picked.hour * 60 + picked.minute;
            if (m != minutes) await onChanged(m);
          },
        );
      case TextEditor(:final maxLen):
        return ListTile(
          leading: icon,
          title: title,
          enabled: enabled,
          subtitle: Text(value as String),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final result = await showDialog<String>(
              context: context,
              builder: (_) =>
                  _TextDialog(title: configKeyLabel(l, item.spec), value: value, maxLen: maxLen),
            );
            if (result != null && result != value) await onChanged(result);
          },
        );
    }
  }
}

/// Seconds as shown for idle times, short to fit the menu pill: 0 = never, whole minutes in minutes.
String _duration(AppLocalizations l, int seconds) => seconds == 0
    ? l.durationNever
    : seconds % 60 == 0
    ? l.minutesShort(seconds ~/ 60)
    : l.secondsShort(seconds);

/// A percentage with a slider; the value is written when the drag ends, not on every step.
class _PercentTile extends StatefulWidget {
  const _PercentTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
  });

  final Widget icon;
  final Widget title;
  final int value;
  final int min;
  final int max;
  final bool enabled;

  /// Writes the value; completes when the board has answered.
  final Future<void> Function(Object value) onChanged;

  @override
  State<_PercentTile> createState() => _PercentTileState();
}

class _PercentTileState extends State<_PercentTile> {
  /// The slider position while dragging and until the board has answered the write.
  double? _dragging;

  Future<void> _commit(double v) async {
    if (v.round() != widget.value) await widget.onChanged(v.round());
    if (mounted) setState(() => _dragging = null);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final shown = (_dragging?.round() ?? widget.value).clamp(widget.min, widget.max);
    return ListTile(
      leading: widget.icon,
      title: widget.title,
      enabled: widget.enabled,
      trailing: Text(
        shown == 0 ? l.off : l.percentValue(shown),
        style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.primary),
      ),
      subtitle: Slider(
        padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
        value: shown.toDouble(),
        min: widget.min.toDouble(),
        max: widget.max.toDouble(),
        onChanged: widget.enabled ? (v) => setState(() => _dragging = v) : null,
        onChangeEnd: widget.enabled ? _commit : null,
      ),
    );
  }
}

class _BitmaskDialog extends StatefulWidget {
  const _BitmaskDialog({
    required this.title,
    required this.bitmask,
    required this.bits,
    required this.mask,
  });

  final String title;
  final String bitmask;
  final List<int> bits;
  final int mask;

  @override
  State<_BitmaskDialog> createState() => _BitmaskDialogState();
}

class _BitmaskDialogState extends State<_BitmaskDialog> {
  late int _mask = widget.mask;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final bit in widget.bits)
              CheckboxListTile(
                title: Text(bitLabel(l, widget.bitmask, bit)),
                value: _mask & (1 << bit) != 0,
                onChanged: (on) => setState(() => _mask ^= 1 << bit),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        // Bits this app does not know are kept as the board had them.
        TextButton(onPressed: () => Navigator.pop(context, _mask), child: Text(l.save)),
      ],
    );
  }
}

class _NumberDialog extends StatefulWidget {
  const _NumberDialog({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
  });

  final String title;
  final int value;
  final int min;
  final int max;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final _text = TextEditingController(text: '${widget.value}');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  int? get _parsed {
    final v = int.tryParse(_text.text.trim());
    return v != null && v >= widget.min && v <= widget.max ? v : null;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(helperText: l.numberRange(widget.min, widget.max)),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        TextButton(
          onPressed: _parsed == null ? null : () => Navigator.pop(context, _parsed),
          child: Text(l.save),
        ),
      ],
    );
  }
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.value, this.maxLen});

  final String title;
  final String value;
  final int? maxLen;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      // maxLen is in UTF-8 bytes; the board refuses longer values (TOO_LARGE), shown as an error.
      content: TextField(controller: _text, autofocus: true, maxLength: widget.maxLen),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        TextButton(onPressed: () => Navigator.pop(context, _text.text), child: Text(l.save)),
      ],
    );
  }
}
