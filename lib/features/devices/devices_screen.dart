import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_providers.dart';
import '../../ble/ble_link.dart';
import '../../ble/board_link.dart';
import '../../ble/tcp_link.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/labels.dart';
import '../../ui/widgets.dart';
import '../app_settings/app_settings_screen.dart';
import '../demo/demo_views.dart';
import '../forwarding/forwarding_screen.dart';
import '../forwarding/notification_forwarder.dart';
import 'board_controller.dart';
import 'device_screen.dart';
import 'known_boards.dart';

class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  final Map<String, DiscoveredBoard> _found = {};
  StreamSubscription<DiscoveredBoard>? _scan;
  String? _scanError;
  TcpEndpoint _fakeBoard = defaultFakeBoardEndpoint;
  final Map<String, BoardController> _controllers = {};
  BoardController? _currentController;

  /// Kept for dispose(), where `ref` can no longer be used.
  late final BoardScanner _scanner;
  NotificationForwarder? _forwarder;

  @override
  void initState() {
    super.initState();
    _scanner = ref.read(boardScannerProvider);
    if (ref.read(platformFeaturesProvider).canForwardNotifications) {
      _forwarder = ref.read(notificationForwarderProvider);
      unawaited(_forwarder!.start());
    }
    final known = ref.read(knownBoardsProvider);
    if (!known.loaded) {
      unawaited(_loadAndResume(known));
    } else {
      unawaited(_resumeBackgroundConnection(known));
    }
  }

  Future<void> _loadAndResume(KnownBoards known) async {
    await known.load();
    await _resumeBackgroundConnection(known);
  }

  Future<void> _resumeBackgroundConnection(KnownBoards known) async {
    if (_forwarder == null) return;
    try {
      final state = await ref.read(notificationPlatformProvider).onboardingState();
      if (!state.serviceEnabled || known.boards.isEmpty) return;
      final board = known.boards.firstWhere(
        (b) => b.endpoint is BleEndpoint,
        orElse: () => known.boards.first,
      );
      final controller = _controllerFor(board.endpoint);
      _currentController = controller;
      await controller.connect();
    } catch (_) {
      // Android setup is optional; a missing platform channel must not block the boards screen.
    }
  }

  @override
  void dispose() {
    unawaited(_stopScan(update: false));
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _startScan() async {
    final l = AppLocalizations.of(context);
    setState(() {
      _found.clear();
      _scanError = null;
    });
    if (!await _scanner.ensurePermissions()) {
      setState(() => _scanError = l.bluetoothPermissionDenied);
      return;
    }
    _scan = _scanner.start().listen(
      (b) => setState(() => _found[b.endpoint.key] = b),
      onError: (Object _) => setState(() => _scanError = l.scanFailed),
    );
    setState(() {});
  }

  Future<void> _stopScan({bool update = true}) async {
    if (_scan == null) return;
    await _scan?.cancel();
    _scan = null;
    await _scanner.stop();
    if (update && mounted) setState(() {});
  }

  Future<void> _open(BoardEndpoint endpoint, String name, {String? nickname}) async {
    await _stopScan();
    if (!mounted) return;
    if (_controllers[endpoint.key]?.selfForgotten ?? false) {
      _controllers.remove(endpoint.key)?.dispose();
    }
    for (final entry in _controllers.entries.toList()) {
      if (entry.key != endpoint.key) {
        entry.value.dispose();
        _controllers.remove(entry.key);
      }
    }
    final controller = _controllerFor(endpoint);
    _currentController = controller;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DeviceScreen(
          controller: controller,
          fallbackName: name,
          nickname: nickname,
          disposeController: false,
          onConnected: endpoint is DemoEndpoint
              ? null // a demo board is never remembered
              : (caps) => ref
                    .read(knownBoardsProvider)
                    .remember(
                      KnownBoard(endpoint: endpoint, name: caps.deviceName, variant: caps.variant),
                    ),
        ),
      ),
    );
  }

  BoardController _controllerFor(BoardEndpoint endpoint) => _controllers.putIfAbsent(
    endpoint.key,
    () => BoardController(
      endpoint: endpoint,
      connector: ref.read(linkConnectorProvider),
      iconUploader: ref.read(appIconUploaderProvider),
      onSessionChanged: _forwarder?.attachSession,
      phoneDeviceName: ref.read(platformFeaturesProvider).phoneDeviceName,
      onSelfForgotten: endpoint is DemoEndpoint
          ? null
          : () => ref.read(knownBoardsProvider).forget(endpoint),
      removeLocalBond: endpoint is BleEndpoint
          ? () => ref.read(platformFeaturesProvider).removeCompanionBond(endpoint.deviceId)
          : null,
    ),
  );

  Future<void> _forget(KnownBoard board) async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.forgetBoardTitle(board.displayName)),
        content: Text(l.forgetBoardBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l.forget)),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(knownBoardsProvider).forget(board.endpoint);
    _controllers.remove(board.endpoint.key)?.dispose();
    if (_currentController?.endpoint == board.endpoint) _currentController = null;
    try {
      await _scanner.unpair(board.endpoint);
    } catch (_) {
      // Not bonded (or the platform refused): the board is forgotten in the app either way.
    }
  }

  Future<void> _rename(KnownBoard board) async {
    final l = AppLocalizations.of(context);
    var nickname = board.nickname ?? '';
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.renameBoardTitle),
        content: TextFormField(
          initialValue: nickname,
          onChanged: (value) => nickname = value,
          autofocus: true,
          maxLength: 40,
          decoration: InputDecoration(
            labelText: l.boardNickname,
            helperText: l.boardNicknameHint(board.name),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, nickname), child: Text(l.save)),
        ],
      ),
    );
    if (value == null || !mounted) return;
    await ref.read(knownBoardsProvider).rename(board.endpoint, value);
  }

  Future<void> _editFakeBoard() async {
    final l = AppLocalizations.of(context);
    final text = TextEditingController(text: '${_fakeBoard.host}:${_fakeBoard.port}');
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.fakeBoardAddress),
        content: TextField(
          controller: text,
          autofocus: true,
          decoration: InputDecoration(hintText: l.fakeBoardAddressHint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, text.text), child: Text(l.save)),
        ],
      ),
    );
    text.dispose();
    final parts = value?.trim().split(':');
    if (parts == null || parts.length != 2) return;
    final port = int.tryParse(parts[1]);
    if (parts[0].isEmpty || port == null) return;
    setState(() => _fakeBoard = TcpEndpoint(parts[0], port));
  }

  Future<void> _openForwarding() async {
    await _stopScan();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ForwardingScreen(
          platform: ref.read(notificationPlatformProvider),
          forwarder: _forwarder!,
          controller: _currentController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final known = ref.watch(knownBoardsProvider);
    final developer = ref.watch(developerFeaturesProvider);
    final canForward = ref.watch(platformFeaturesProvider).canForwardNotifications;
    final scanning = _scan != null;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0),
        flexibleSpace: frostedHeader(context),
        title: Text(l.devicesTitle, style: theme.textTheme.headlineSmall),
        toolbarHeight: 72,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l.appSettingsTitle,
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const AppSettingsScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: scanning ? _stopScan : _startScan,
        icon: Icon(scanning ? Icons.stop : Icons.bluetooth_searching),
        label: Text(scanning ? l.stopScan : l.scan),
      ),
      body: ListenableBuilder(
        listenable: known,
        builder: (context, _) {
          final knownKeys = {for (final b in known.boards) b.endpoint.key};
          final nearby = _found.values.where((b) => !knownKeys.contains(b.endpoint.key)).toList();
          return ListView(
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: 96),
            children: [
              if (canForward)
                SectionCard(
                  children: [
                    ListTile(
                      leading: IconBadge(Icons.notifications_outlined, color: scheme.tertiary),
                      title: Text(l.forwardingTitle),
                      subtitle: Text(l.forwardingEntryBody),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openForwarding,
                    ),
                  ],
                ),
              if (known.loaded && known.boards.isEmpty)
                EmptyState(
                  icon: Icons.bluetooth_searching,
                  title: l.noBoardsTitle,
                  body: l.noBoards,
                )
              else if (known.boards.isNotEmpty)
                SectionCard(
                  title: l.knownBoards,
                  children: [for (final board in known.boards) _knownTile(l, board)],
                ),
              if (scanning || _found.isNotEmpty || _scanError != null)
                SectionCard(
                  title: l.nearbyBoards,
                  trailing: scanning
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  children: [
                    if (_scanError != null)
                      ListTile(
                        leading: Icon(Icons.error_outline, color: scheme.error),
                        title: Text(_scanError!),
                      )
                    else if (scanning && nearby.isEmpty)
                      ListTile(leading: const Icon(Icons.radar), title: Text(l.scanning))
                    else if (nearby.isEmpty)
                      ListTile(title: Text(l.noNearbyBoards)),
                    for (final b in nearby)
                      ListTile(
                        leading: const IconBadge(Icons.bluetooth),
                        title: Text(b.name),
                        subtitle: Text(_address(b.endpoint)),
                        trailing: b.rssi == null ? null : _Signal(b.rssi!),
                        onTap: () => _open(b.endpoint, b.name),
                      ),
                  ],
                ),
              if (developer)
                SectionCard(
                  title: l.developer,
                  children: [
                    ListTile(
                      leading: IconBadge(Icons.lan_outlined, color: scheme.secondary),
                      title: Text(l.fakeBoard),
                      subtitle: Text(_address(_fakeBoard)),
                      onTap: () => _open(_fakeBoard, l.fakeBoard),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: _editFakeBoard,
                      ),
                    ),
                  ],
                ),
              DemoBoardsSection(onOpen: _open),
            ],
          );
        },
      ),
    );
  }

  Widget _knownTile(AppLocalizations l, KnownBoard board) {
    final controller = _controllers[board.endpoint.key];
    Widget tile() => ListTile(
      leading: IconBadge(boardIcon(board.variant)),
      title: Text(board.displayName),
      subtitle: Text(
        [
          if (controller?.phase == ConnectionPhase.connected) l.phaseConnected,
          if (board.nickname != null) board.name,
          if (board.variant != null) enumLabel(l, 'variant', board.variant!),
          _address(board.endpoint),
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _open(board.endpoint, board.name, nickname: board.nickname),
      trailing: PopupMenuButton<void>(
        itemBuilder: (_) => [
          PopupMenuItem(
            onTap: () => _rename(board),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.edit_outlined),
              title: Text(l.rename),
            ),
          ),
          PopupMenuItem(
            onTap: () => _forget(board),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_outline),
              title: Text(l.forget),
            ),
          ),
        ],
      ),
    );
    return controller == null
        ? tile()
        : ListenableBuilder(listenable: controller, builder: (_, _) => tile());
  }

  static String _address(BoardEndpoint e) => switch (e) {
    BleEndpoint(:final deviceId) => deviceId,
    TcpEndpoint(:final host, :final port) =>
      port == TcpTransport.defaultPort ? host : '$host:$port',
    DemoEndpoint() => '', // never listed as known or nearby
  };
}

/// Signal strength as bars plus the dBm reading.
class _Signal extends StatelessWidget {
  const _Signal(this.rssi);

  final int rssi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = rssi >= -65
        ? Icons.signal_cellular_alt
        : rssi >= -80
        ? Icons.signal_cellular_alt_2_bar
        : Icons.signal_cellular_alt_1_bar;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(width: 4),
        Text('$rssi dBm', style: theme.textTheme.labelMedium),
      ],
    );
  }
}
