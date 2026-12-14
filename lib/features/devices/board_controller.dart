// State of one board for the UI: connection, Capabilities, config, status, seen apps.
// Owns the BoardSession; keeps the last known state across disconnects for display.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../ble/board_link.dart';
import '../../protocol/protocol.dart';
import '../../session/board_requests.dart';
import '../../session/board_session.dart';
import '../apps/app_icons.dart';
import 'quiet_hours.dart';

enum ConnectionPhase { disconnected, connecting, connected, failed }

enum WriteOutcome {
  ok,

  /// The board's config changed meanwhile (another phone, the board itself); the app reloaded it.
  conflict,

  /// Refused by the board or the link failed; see [BoardController.lastWriteStatus].
  failed,
}

class BoardController extends ChangeNotifier {
  BoardController({
    required this.endpoint,
    required this.connector,
    this.iconUploader,
    this.onSessionChanged,
    this.phoneDeviceName,
    this.onSelfForgotten,
    this.removeLocalBond,
    DateTime Function()? clock,
    this.reconnectDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 30),
    ],
  }) : _clock = clock ?? DateTime.now {
    if (endpoint is BleEndpoint && connector is ReconnectSignalSource) {
      final signalSource = connector as ReconnectSignalSource;
      _reconnectSignals = signalSource.reconnectSignals.listen((_) => _onReconnectSignal());
    }
  }

  final BoardEndpoint endpoint;
  final LinkConnector connector;
  final AppIconUploader? iconUploader;
  final void Function(BoardSession? session)? onSessionChanged;
  final Future<String?> Function()? phoneDeviceName;
  final Future<void> Function()? onSelfForgotten;
  final Future<bool> Function()? removeLocalBond;

  /// Waits between automatic reconnect attempts after an unexpected disconnect; the last one
  /// repeats. Empty = no automatic reconnect.
  final List<Duration> reconnectDelays;

  final DateTime Function() _clock;

  ConnectionPhase _phase = ConnectionPhase.disconnected;
  BoardSession? _session;
  BoardIdentity? _identity;
  int? _revision;
  Map<int, Object> _config = const {};
  DeviceStatus? _status;
  int? _battery;
  List<AppEntry>? _apps;
  Set<String> _iconIds = const {};
  bool _syncingIcons = false;
  Object? _iconError;
  Object? _lastError;
  int? _lastWriteStatus;
  bool _wantConnected = false;
  bool _forgettingThisPhone = false;
  bool _selfForgotten = false;
  bool? _localBondRemoved;
  int _reconnectAttempt = 0;
  Timer? _reconnectTimer;
  Timer? _phoneNameRetry;
  StreamSubscription<void>? _reconnectSignals;
  final List<StreamSubscription<Object>> _subs = [];
  bool _disposed = false;

  ConnectionPhase get phase => _phase;
  BoardSession? get session => _session;
  BoardIdentity? get identity => _identity;
  Capabilities? get capabilities => _identity?.capabilities;
  Compatibility? get compatibility => _identity?.compatibility;
  int? get revision => _revision;

  /// Typed values of the config keys the board returned (and this app knows).
  Map<int, Object> get config => _config;
  DeviceStatus? get status => _status;

  /// The board is in quiet hours with Bluetooth off (from the last config read), so a missing link
  /// is expected, not an error (protocol.md §5).
  bool get quietHoursRadioOff => radioOffForQuietHours(_config, _clock());

  /// Battery Level characteristic, else DEVICE_STATUS `battery_pct`.
  int? get battery => _battery ?? _status?.batteryPct;
  List<AppEntry>? get apps => _apps;

  /// The board takes app icons in a format this app can render (it has an `app_icon` entry).
  bool get supportsAppIcons {
    final uploader = iconUploader;
    return uploader != null && iconSupportFor(capabilities, uploader) != null;
  }

  /// The board has an icon installed for [appId] (as of the last list; see [syncAppIcons]).
  bool hasAppIcon(String appId) => _iconIds.contains(appIconId(appId));

  bool get syncingAppIcons => _syncingIcons;

  /// Why the last icon upload failed (a board status or a timeout), null if it did not.
  Object? get iconError => _iconError;
  Object? get lastError => _lastError;
  int? get lastWriteStatus => _lastWriteStatus;
  bool get selfForgotten => _selfForgotten;
  bool get needsBluetoothForget => endpoint is BleEndpoint && _localBondRemoved == false;

  /// Writes are allowed: connected to a board with the same contract major.
  bool get canWrite => _phase == ConnectionPhase.connected && (_session?.canConfigure ?? false);

  /// Connects and loads everything; automatic reconnect stays on until [disconnect].
  Future<void> connect() async {
    if (_selfForgotten || _forgettingThisPhone) return;
    _wantConnected = true;
    _reconnectTimer?.cancel();
    if (_phase == ConnectionPhase.connecting || _phase == ConnectionPhase.connected) return;
    _setPhase(ConnectionPhase.connecting);
    try {
      final link = await connector.connect(endpoint);
      final session = await BoardSession.open(link);
      if (!_wantConnected || _disposed) {
        await session.close();
        return;
      }
      _session = session;
      onSessionChanged?.call(session);
      _identity = session.identity;
      _listen(session);
      await _afterConnect(session);
      if (_session != session) return;
      _reconnectAttempt = 0;
      _lastError = null;
      _setPhase(ConnectionPhase.connected);
      unawaited(syncAppIcons()); // after connecting, in the background (protocol.md §6.4)
    } catch (e) {
      _lastError = e;
      await _session?.close();
      _dropSession();
      _setPhase(ConnectionPhase.failed);
      // Each retry would open a new pairing request on the phone: wait for Reconnect instead.
      if (e is! PairingFailedException) _scheduleReconnect();
    }
  }

  /// User-initiated: closes the link and stops reconnecting.
  Future<void> disconnect() async {
    _wantConnected = false;
    _reconnectTimer?.cancel();
    final session = _session;
    _dropSession();
    await session?.close();
    _setPhase(ConnectionPhase.disconnected);
  }

  /// Reconnect hook: everything the app does on every (re)connection, in order.
  Future<void> _afterConnect(BoardSession session) async {
    if (!session.canConfigure) return; // read-only: Capabilities only (protocol.md §4)
    if (session.capabilities?.has(Features.bonds) ?? false) {
      unawaited(_sendPhoneName(session));
    }
    // protocol.md §4: send TIME_SYNC on every connection.
    await session.timeSync(_clock());
    final snapshot = await session.configGet();
    _revision = snapshot.revision;
    _config = snapshot.values;
    _status = await session.readStatus();
    try {
      _battery = await session.readBattery();
    } catch (_) {
      _battery = null; // Battery Service is optional
    }
    await _loadApps(session);
  }

  Future<void> _sendPhoneName(BoardSession session, {bool retryOnBusy = true}) async {
    try {
      final name = await phoneDeviceName?.call();
      if (name == null || name.trim().isEmpty || _session != session || _forgettingThisPhone) {
        return;
      }
      final limit = messageSpecs[MsgType.bondSetName]!.fieldByName('name')!.maxLen!;
      await session.bondSetName(utf8.decode(truncateUtf8(name, limit)));
    } on BoardStatusException catch (error) {
      if (error.status == StatusCode.busy && retryOnBusy && _session == session) {
        _phoneNameRetry = Timer(const Duration(seconds: 1), () {
          unawaited(_sendPhoneName(session, retryOnBusy: false));
        });
      }
    } catch (_) {
      // Naming is optional and the name stays out of logs.
    }
  }

  Future<void> forgetBond(BondEntry bond) async {
    final session = _session;
    if (!canWrite || session == null || _forgettingThisPhone) throw const LinkClosedException();
    if (!bond.thisPhone) {
      await session.bondForget(bond.id);
      return;
    }
    _forgettingThisPhone = true;
    try {
      await session.bondForget(bond.id);
      _selfForgotten = true;
      _wantConnected = false;
      _reconnectTimer?.cancel();
      try {
        await onSelfForgotten?.call();
      } finally {
        await session.closed.timeout(session.requestTimeout, onTimeout: session.close);
        try {
          _localBondRemoved = await removeLocalBond?.call() ?? false;
        } catch (_) {
          _localBondRemoved = false;
        }
        _notify();
      }
    } finally {
      _forgettingThisPhone = false;
      if (_session == null) _scheduleReconnect();
    }
  }

  /// Seen apps, and which of them have an icon on the board.
  Future<void> _loadApps(BoardSession session) async {
    _apps = await session.appsList();
    if (!supportsAppIcons) return;
    try {
      _iconIds = {
        for (final a in await session.assetList())
          if (a.assetType == AssetType.appIcon) a.id,
      };
    } on BoardStatusException {
      // The icon marks are informational: keep the previous ones.
    }
  }

  /// Uploads the icons the board lacks (also the "send icons now" action). Runs in the background
  /// after connecting; a second call while one runs does nothing.
  Future<void> syncAppIcons() async {
    final session = _session;
    final uploader = iconUploader;
    if (session == null || uploader == null || !session.canConfigure || _syncingIcons) return;
    _syncingIcons = true;
    _iconError = null;
    _notify();
    try {
      await reconcileAppIcons(
        session,
        (_apps ?? const []).map((a) => a.appId),
        uploader,
        onError: (e) {
          _iconError = e;
          // Status or exception type only: never an app id (privacy rule).
          if (kDebugMode) debugPrint('app icons: upload failed: ${_describe(e)}');
        },
      );
      if (_session == session) await _loadApps(session);
    } catch (e) {
      _lastError = e; // a dropped link is handled by _onLinkClosed
    } finally {
      _syncingIcons = false;
      _notify();
    }
  }

  static String _describe(Object e) =>
      e is BoardStatusException ? '${e.statusName} in ${e.messageName}' : e.runtimeType.toString();

  void _listen(BoardSession session) {
    _subs
      ..add(session.events.listen(_onEvent))
      ..add(session.batteryLevel.listen((v) => _update(() => _battery = v)));
    unawaited(session.closed.then((_) => _onLinkClosed(session)));
  }

  void _onLinkClosed(BoardSession session) {
    if (_session != session) return;
    _dropSession();
    _setPhase(ConnectionPhase.disconnected);
    _scheduleReconnect();
  }

  void _dropSession() {
    _phoneNameRetry?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    _session = null;
    onSessionChanged?.call(null);
  }

  void _scheduleReconnect() {
    if (!_wantConnected || _forgettingThisPhone || _disposed || reconnectDelays.isEmpty) return;
    final delay = reconnectDelays[_reconnectAttempt.clamp(0, reconnectDelays.length - 1)];
    _reconnectAttempt++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (_wantConnected && !_disposed) unawaited(connect());
    });
  }

  void _onReconnectSignal() {
    if (!_wantConnected ||
        _forgettingThisPhone ||
        _disposed ||
        _phase == ConnectionPhase.connecting ||
        _phase == ConnectionPhase.connected) {
      return;
    }
    _reconnectAttempt = 0;
    _reconnectTimer?.cancel();
    unawaited(connect());
  }

  Future<void> _onEvent(Message event) async {
    final session = _session;
    if (session == null) return;
    try {
      switch (event.type) {
        case MsgType.configChanged:
          final revision = event.fields['revision']! as int;
          if (revision == _revision) return; // our own write, already applied
          final keys = (event.fields['key'] as List?)?.cast<int>() ?? const [];
          if (keys.isEmpty) {
            // A per-app policy change (protocol.md §5).
            _revision = revision;
            await _loadApps(session);
          } else {
            final snapshot = await session.configGet(keys);
            _revision = snapshot.revision;
            _config = {..._config, ...snapshot.values};
          }
          _notify();
        case MsgType.appSeen:
          final app = AppEntry.fromFields((event.fields['app']! as Map).cast());
          _apps = [...?_apps?.where((a) => a.appId != app.appId), app];
          _notify();
          final uploader = iconUploader;
          final support = uploader == null ? null : iconSupportFor(capabilities, uploader);
          if (uploader != null && support != null) {
            if (await uploader.upload(session, app.appId, support)) {
              _iconIds = {..._iconIds, appIconId(app.appId)};
              _notify();
            }
          }
        case MsgType.deviceStatus:
          _update(() => _status = DeviceStatus.fromMessage(event));
      }
    } catch (e) {
      _lastError = e; // the link dropping mid-refresh is handled by _onLinkClosed
    }
  }

  /// Keys the board sets itself when a key is written (protocol.md §5): selecting a face loads that
  /// face's stored option values into `ui.clock_face_opts`.
  static const _changedAlong = {
    ConfigKey.uiClockFaceId: [ConfigKey.uiClockFaceOpts],
  };

  /// Writes one key with `expected_revision`; on a conflict the config is reloaded.
  Future<WriteOutcome> setConfig(int key, Object value) =>
      _write(() => _session!.configSet({key: value}, expectedRevision: _revision));

  Future<WriteOutcome> resetConfig() => _write(() async {
    final revision = await _session!.configReset();
    return ConfigSetResult(status: StatusCode.ok, revision: revision);
  }, reloadAfter: true);

  Future<WriteOutcome> _write(
    Future<ConfigSetResult> Function() send, {
    bool reloadAfter = false,
  }) async {
    if (!canWrite) return WriteOutcome.failed;
    try {
      final result = await send();
      _lastWriteStatus = result.status;
      if (result.status == StatusCode.revisionConflict) {
        await _reloadConfig();
        return WriteOutcome.conflict;
      }
      if (!result.ok) return WriteOutcome.failed;
      _revision = result.revision ?? _revision;
      if (reloadAfter) {
        await _reloadConfig();
      } else {
        // Only keys the board accepted; UNKNOWN_KEY entries were skipped by the board. Plus the keys
        // the board changes along with them: its CONFIG_CHANGED for this revision is ignored.
        final written = result.keyStatus.keys;
        final snapshot = await _session!.configGet([
          ...{
            ...written,
            for (final k in written) ...?_changedAlong[k]?.where(_config.containsKey),
          },
        ]);
        _config = {..._config, ...snapshot.values};
        _revision = snapshot.revision;
        _notify();
      }
      return WriteOutcome.ok;
    } on BoardStatusException catch (e) {
      _lastWriteStatus = e.status;
      return WriteOutcome.failed;
    } on ProtocolEncodeException catch (e) {
      // Refused before sending, with the status the board would give (e.g. TOO_LARGE).
      _lastWriteStatus = e.status ?? StatusCode.outOfRange;
      return WriteOutcome.failed;
    } catch (e) {
      _lastError = e;
      _lastWriteStatus = null;
      return WriteOutcome.failed;
    }
  }

  Future<void> _reloadConfig() async {
    final snapshot = await _session!.configGet();
    _revision = snapshot.revision;
    _config = snapshot.values;
    _notify();
  }

  Future<WriteOutcome> setAppPolicy(String appId, int policy) =>
      _appsWrite(() => _session!.appsSetPolicy({appId: policy}));

  /// Forgets [appIds], or every app when empty.
  Future<WriteOutcome> forgetApps([List<String> appIds = const []]) =>
      _appsWrite(() => _session!.appsForget(appIds));

  Future<WriteOutcome> _appsWrite(Future<int?> Function() send) async {
    if (!canWrite) return WriteOutcome.failed;
    try {
      _revision = await send() ?? _revision;
      _lastWriteStatus = StatusCode.ok;
      await refreshApps();
      return WriteOutcome.ok;
    } on BoardStatusException catch (e) {
      _lastWriteStatus = e.status;
      return WriteOutcome.failed;
    } catch (e) {
      _lastError = e;
      _lastWriteStatus = null;
      return WriteOutcome.failed;
    }
  }

  Future<void> refreshApps() async {
    final session = _session;
    if (session == null || !session.canConfigure) return;
    await _loadApps(session); // forgetting an app also removes its icon on the board (0.12.0)
    _notify();
  }

  void _setPhase(ConnectionPhase phase) {
    _phase = phase;
    _notify();
  }

  void _update(void Function() change) {
    change();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _wantConnected = false;
    _reconnectTimer?.cancel();
    unawaited(_reconnectSignals?.cancel());
    final session = _session;
    _dropSession();
    unawaited(session?.close());
    super.dispose();
  }
}
