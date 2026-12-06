// Firmware update screen (M6): running and available versions, why there is no update, progress
// with a measured time estimate, a message for every way an update can stop, and the result after
// the board restarts.
import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../l10n/app_localizations.dart';
import '../../protocol/protocol.dart';
import '../../ui/labels.dart';
import '../../ui/widgets.dart';
import '../devices/board_controller.dart';
import 'firmware_image.dart';
import 'firmware_source.dart';
import 'ota_controller.dart';
import 'phone_battery.dart';

class OtaScreen extends ConsumerStatefulWidget {
  const OtaScreen({super.key, required this.board});

  final BoardController board;

  @override
  ConsumerState<OtaScreen> createState() => _OtaScreenState();
}

class _OtaScreenState extends ConsumerState<OtaScreen> {
  late final OtaController _ota = OtaController(
    board: widget.board,
    source: ref.read(firmwareSourceProvider),
    phoneBattery: ref.read(phoneBatteryProvider),
    developerMode: ref.read(otaDeveloperModeProvider),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_ota.check());
  }

  @override
  void dispose() {
    _ota.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final files = await FilePicker.pickFiles();
    final file = files.firstOrNull;
    if (file == null) return;
    _ota.useLocalImage(file.name, await file.readAsBytes());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final developerFeatures = ref.watch(developerFeaturesProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([_ota, widget.board]),
      builder: (context, _) => PopScope(
        canPop: !_ota.busy,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.otaLeaveBlocked)));
          }
        },
        child: Scaffold(
          appBar: AppBar(title: Text(l.otaTitle)),
          body: ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: [
              _versions(context, l),
              _StepCard(ota: _ota),
              if (developerFeatures) _developer(l),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openNotes(BuildContext context, AppLocalizations l, String notes) async {
    bool opened;
    try {
      opened = await ref.read(linkOpenerProvider)(Uri.parse(notes));
    } catch (_) {
      opened = false;
    }
    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.otaNoBrowser)));
  }

  Widget _versions(BuildContext context, AppLocalizations l) {
    final caps = widget.board.capabilities;
    final offer = _ota.offer;
    final notes = offer?.manifest.notesUrl;
    final battery = widget.board.battery;
    return SectionCard(
      children: [
        ListTile(
          leading: const Icon(Icons.memory),
          title: Text(l.otaInstalled),
          trailing: Text(caps?.firmwareVersion ?? '–', key: const ValueKey('ota-installed')),
        ),
        if (offer != null)
          ListTile(
            leading: const Icon(Icons.system_update),
            title: Text(l.otaAvailable),
            trailing: Text(offer.manifest.version, key: const ValueKey('ota-available')),
          ),
        if (notes != null)
          ListTile(
            leading: const Icon(Icons.article_outlined),
            title: Text(l.otaReleaseNotes),
            subtitle: Text(notes, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
              key: const ValueKey('ota-notes-open'),
              icon: const Icon(Icons.open_in_new),
              tooltip: l.otaOpenInBrowser,
              onPressed: () => _openNotes(context, l, notes),
            ),
            onTap: () => _openNotes(context, l, notes),
          ),
        if (battery != null)
          ListTile(
            leading: Icon(
              widget.board.status?.externalPower == ExternalPower.yes
                  ? Icons.battery_charging_full
                  : Icons.battery_std,
            ),
            title: Text(l.otaBoardBattery(battery)),
          ),
      ],
    );
  }

  Widget _developer(AppLocalizations l) {
    final local = _ota.localImage;
    return SectionCard(
      children: [
        SwitchListTile(
          key: const ValueKey('ota-developer'),
          secondary: const Icon(Icons.developer_mode),
          title: Text(l.otaDeveloperMode),
          subtitle: Text(l.otaDeveloperModeHint),
          value: _ota.developerMode,
          onChanged: _ota.busy
              ? null
              : (on) {
                  ref.read(otaDeveloperModeProvider.notifier).set(on);
                  _ota.developerMode = on;
                },
        ),
        if (_ota.developerMode) ...[
          ListTile(
            leading: const Icon(Icons.folder_open),
            title: Text(l.otaPickFile),
            enabled: !_ota.busy,
            onTap: _pickFile,
          ),
          if (local != null) ...[
            ListTile(
              title: Text(l.otaLocalFile(local.name)),
              subtitle: Text(
                [
                  if (local.info.appVersion case final v?) l.otaLocalVersion(v),
                  switch (local.info.kind) {
                    FirmwareImageKind.signed => l.otaLocalSigned,
                    FirmwareImageKind.unsigned => l.otaLocalUnsigned,
                    FirmwareImageKind.invalid => l.otaLocalInvalid,
                  },
                ].join('\n'),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// What is happening now, with its actions.
class _StepCard extends StatelessWidget {
  const _StepCard({required this.ota});

  final OtaController ota;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    Widget note(IconData icon, String text, {bool error = false, Widget? action}) => NoteCard(
      key: const ValueKey('ota-step'),
      icon: icon,
      text: text,
      background: error ? scheme.errorContainer : null,
      foreground: error ? scheme.onErrorContainer : null,
      action: action,
    );
    Widget button(String label, VoidCallback onPressed, {Key? key}) =>
        FilledButton.tonal(key: key, onPressed: onPressed, child: Text(label));
    Widget progress(
      String text, {
      double? value,
      String? detail,
      Widget? action,
      bool keepOpen = true,
    }) => SectionCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            key: const ValueKey('ota-step'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(text, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: value),
              if (detail != null) ...[const SizedBox(height: 8), Text(detail)],
              if (keepOpen) ...[
                const SizedBox(height: 12),
                Text(l.otaKeepOpen, style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
              if (action != null) Align(alignment: Alignment.centerRight, child: action),
            ],
          ),
        ),
      ],
    );
    final fraction = ota.total > 0 ? ota.done / ota.total : null;

    return switch (ota.step) {
      OtaStep.idle || OtaStep.checking => progress(l.otaChecking, keepOpen: false),
      OtaStep.noUpdate => note(
        Icons.check_circle_outline,
        _refusalText(l, ota.refusal!.reason),
        action: TextButton(onPressed: ota.check, child: Text(l.otaCheckAgain)),
      ),
      OtaStep.available => note(
        Icons.system_update,
        l.otaUpdateAvailable(ota.offer!.manifest.version, formatBytes(ota.offer!.image.size)),
        action: button(l.otaInstall, ota.install, key: const ValueKey('ota-install')),
      ),
      OtaStep.localReady => note(
        Icons.insert_drive_file_outlined,
        l.otaLocalFile(ota.localImage!.name),
        action: button(l.otaInstall, ota.install, key: const ValueKey('ota-install')),
      ),
      OtaStep.downloading => progress(
        l.otaDownloading(formatBytes(ota.done), formatBytes(ota.total)),
        value: fraction,
      ),
      OtaStep.sending => progress(
        l.otaSending(((fraction ?? 0) * 100).floor()),
        value: fraction,
        detail: switch ((ota.remaining, ota.bytesPerSecond)) {
          (final left?, final rate?) => l.otaRemaining(
            _formatDuration(left),
            formatBytes(rate.round()),
          ),
          _ => null,
        },
        action: TextButton(onPressed: ota.cancel, child: Text(l.otaCancel)),
      ),
      OtaStep.reconnecting => progress(
        l.otaReconnecting,
        value: fraction,
        action: TextButton(onPressed: ota.cancel, child: Text(l.otaCancel)),
      ),
      OtaStep.finishing => progress(l.otaFinishing),
      OtaStep.lowBatteryAtFinish => note(
        Icons.battery_alert,
        l.otaLowBatteryAtFinish,
        error: true,
        action: Wrap(
          spacing: 8,
          children: [
            TextButton(onPressed: ota.cancel, child: Text(l.otaCancel)),
            button(l.otaRetry, ota.retryFinish, key: const ValueKey('ota-retry')),
          ],
        ),
      ),
      OtaStep.restarting => progress(l.otaRestarting),
      OtaStep.verifying => progress(l.otaVerifying),
      OtaStep.updated => note(
        Icons.check_circle,
        l.otaDone(ota.board.capabilities?.firmwareVersion ?? ota.targetVersion ?? ''),
      ),
      OtaStep.rolledBack => note(Icons.history, l.otaRolledBackResult, error: true),
      OtaStep.failed => note(
        Icons.error_outline,
        failureText(l, ota.failure!),
        error: true,
        action: ota.offer != null || ota.localImage != null
            ? button(l.otaRetry, ota.install, key: const ValueKey('ota-retry'))
            : TextButton(onPressed: ota.check, child: Text(l.otaCheckAgain)),
      ),
    };
  }

  static String _refusalText(AppLocalizations l, ReleaseRefusal reason) => switch (reason) {
    ReleaseRefusal.invalidManifest => l.otaNoUpdateInvalid,
    ReleaseRefusal.prerelease => l.otaNoUpdatePrerelease,
    ReleaseRefusal.noImage || ReleaseRefusal.variantMismatch => l.otaNoUpdateNoImage,
    ReleaseRefusal.contractMajor => l.otaNoUpdateContractMajor,
    ReleaseRefusal.appTooOld => l.otaNoUpdateAppTooOld,
    ReleaseRefusal.notNewer => l.otaNoUpdateNotNewer,
  };

  static String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

/// Whether the app offers a firmware update for this board: connected, and either advertising
/// `ota` or of another contract major (any board takes firmware over `XFER_*`, protocol.md §4, §9).
/// Simulated boards never do.
bool canOfferOta(BoardController board) {
  final caps = board.capabilities;
  final compat = board.compatibility;
  if (board.phase != ConnectionPhase.connected || caps == null || compat == null) return false;
  return compat.canConfigure
      ? caps.has(Features.ota)
      : compat.status != CompatibilityStatus.unknown;
}

void openOtaScreen(BuildContext context, BoardController board) => unawaited(
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OtaScreen(board: board))),
);

/// The message for a stopped update (also used by widget tests).
String failureText(AppLocalizations l, OtaFailure failure) => switch (failure) {
  OtaBoardRefused(:final status) => switch (status) {
    StatusCode.versionRejected => l.otaFailVersionRejected,
    StatusCode.lowBattery => l.otaFailLowBattery,
    StatusCode.signatureInvalid => l.otaFailSignature,
    StatusCode.imageInvalid => l.otaFailImage,
    StatusCode.tooLarge => l.otaFailTooLarge,
    StatusCode.busy => l.otaFailBusy,
    StatusCode.unsupported || StatusCode.invalidId => l.otaFailUnsupported,
    StatusCode.crcMismatch || StatusCode.hashMismatch => l.otaFailChecksum,
    _ => l.otaFailBoard(statusLabel(status)),
  },
  OtaFetchFailed(:final problem) => switch (problem) {
    FirmwareFetchProblem.network => l.otaFailNetwork,
    FirmwareFetchProblem.noManifest => l.otaFailNoManifest,
    FirmwareFetchProblem.sizeMismatch ||
    FirmwareFetchProblem.hashMismatch => l.otaFailDownloadCorrupt,
  },
  OtaImageRejected(:final kind) =>
    kind == FirmwareImageKind.unsigned ? l.otaFailUnsigned : l.otaFailNotImage,
  OtaPhoneBatteryLow(:final level) => l.otaFailPhoneBattery(level, phoneBatteryMinimumPct),
  OtaBoardLost() => l.otaFailBoardLost,
  OtaNoVersion() => l.otaFailNoVersion,
};

/// 1 decimal place from 1 MB (1,000,000 bytes); KB below.
String formatBytes(int bytes) {
  if (bytes >= 1000000) return '${(bytes / 1000000).toStringAsFixed(1)} MB';
  if (bytes >= 1000) return '${(bytes / 1000).round()} KB';
  return '$bytes B';
}
