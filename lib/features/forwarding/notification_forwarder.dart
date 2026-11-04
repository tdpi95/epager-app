import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../protocol/protocol.dart';
import '../../session/board_requests.dart';
import '../../session/board_session.dart';
import 'android_notification.dart';
import 'notification_platform.dart';

abstract interface class ForwardingFilterStore {
  Future<Set<String>> loadBlockedApps();
  Future<void> saveBlockedApps(Set<String> appIds);

  /// Apps whose numbers of 4+ digits are masked on the phone before sending.
  Future<Set<String>> loadMaskedApps();
  Future<void> saveMaskedApps(Set<String> appIds);
}

class PrefsForwardingFilterStore implements ForwardingFilterStore {
  static const _blockedKey = 'forwarding_blocked_apps';
  static const _maskedKey = 'forwarding_masked_apps';

  Future<Set<String>> _load(String key) async =>
      (await SharedPreferencesAsync().getStringList(key) ?? const []).toSet();

  Future<void> _save(String key, Set<String> appIds) =>
      SharedPreferencesAsync().setStringList(key, appIds.toList()..sort());

  @override
  Future<Set<String>> loadBlockedApps() => _load(_blockedKey);

  @override
  Future<void> saveBlockedApps(Set<String> appIds) => _save(_blockedKey, appIds);

  @override
  Future<Set<String>> loadMaskedApps() => _load(_maskedKey);

  @override
  Future<void> saveMaskedApps(Set<String> appIds) => _save(_maskedKey, appIds);
}

class MemoryForwardingFilterStore implements ForwardingFilterStore {
  MemoryForwardingFilterStore([Set<String>? blocked, Set<String>? masked])
    : blocked = {...?blocked},
      masked = {...?masked};
  Set<String> blocked;
  Set<String> masked;

  @override
  Future<Set<String>> loadBlockedApps() async => {...blocked};

  @override
  Future<void> saveBlockedApps(Set<String> appIds) async => blocked = {...appIds};

  @override
  Future<Set<String>> loadMaskedApps() async => {...masked};

  @override
  Future<void> saveMaskedApps(Set<String> appIds) async => masked = {...appIds};
}

/// Logs only lifecycle/result metadata. Notification objects and identifiers never cross this API.
abstract interface class ForwardingLog {
  void event(String name, {int? status});
}

class DebugForwardingLog implements ForwardingLog {
  const DebugForwardingLog();

  @override
  void event(String name, {int? status}) {
    if (kDebugMode) debugPrint('forwarding: $name${status == null ? '' : ' status=$status'}');
  }
}

class NotificationForwarder extends ChangeNotifier {
  NotificationForwarder({
    required this.platform,
    required this.filters,
    this.ownAppId = 'com.tdpi.epager.epager_app',
    this.log = const DebugForwardingLog(),
  });

  final NotificationPlatform platform;
  final ForwardingFilterStore filters;
  final String ownAppId;
  final ForwardingLog log;

  BoardSession? _session;
  StreamSubscription<NotificationPlatformEvent>? _events;
  StreamSubscription<Message>? _boardEvents;
  Set<String> _blocked = const {};
  Set<String> _masked = const {};
  final Set<String> _dismissedOnBoard = {};
  final Map<String, String> _originalKeys = {};
  Future<void> _queue = Future.value();
  bool _loaded = false;
  bool _disposed = false;
  bool _syncing = false;
  Object? _lastError;
  bool? _lastShown;

  Set<String> get blockedApps => _blocked;
  Set<String> get maskedApps => _masked;
  Object? get lastError => _lastError;
  bool? get lastShown => _lastShown;
  bool get syncing => _syncing;

  Future<void> start() async {
    if (_loaded) return;
    _blocked = await filters.loadBlockedApps();
    _masked = await filters.loadMaskedApps();
    _events = platform.events.listen((event) => _enqueue(() => _handle(event)));
    _loaded = true;
    notifyListeners();
  }

  Future<void> setAppEnabled(String appId, bool enabled) async {
    _blocked = {..._blocked};
    if (enabled) {
      _blocked.remove(appId);
    } else {
      _blocked.add(appId);
    }
    await filters.saveBlockedApps(_blocked);
    _enqueue(_resync);
    notifyListeners();
  }

  /// Masks numbers of 4+ digits in this app's notifications before they are sent; other apps stay
  /// unmasked. Notifications already on the board are re-posted so the change applies to them too.
  Future<void> setAppMasked(String appId, bool masked) async {
    _masked = {..._masked};
    if (masked) {
      _masked.add(appId);
    } else {
      _masked.remove(appId);
    }
    await filters.saveMaskedApps(_masked);
    _enqueue(_resync);
    notifyListeners();
  }

  /// Called by the app's one board controller after each connect and disconnect.
  void attachSession(BoardSession? session) {
    if (_session == session) return;
    unawaited(_boardEvents?.cancel());
    _session = session;
    _boardEvents = session?.events.listen(_handleBoardEvent);
    if (session != null && session.canConfigure && _supportsAndroidNotifications(session)) {
      _enqueue(_resync);
    }
    notifyListeners();
  }

  bool _supportsAndroidNotifications(BoardSession session) =>
      ((session.capabilities?.features ?? 0) & Features.androidNotifications) != 0;

  void _enqueue(Future<void> Function() action) {
    _queue = _queue.then((_) => action()).catchError((Object error, StackTrace _) {
      _lastError = error;
      log.event('failed');
      if (!_disposed) notifyListeners();
    });
  }

  Future<void> _handle(NotificationPlatformEvent event) async {
    switch (event) {
      case NotificationPosted(:final notification):
        _dismissedOnBoard.remove(protocolKey(notification.key));
        await _post(notification);
      case NotificationRemoved(:final key):
        _dismissedOnBoard.remove(protocolKey(key));
        _originalKeys.remove(protocolKey(key));
        await _remove(key);
      case NotificationsResync(:final active):
        await _resync(active);
    }
  }

  bool _shouldForward(AndroidNotification n) =>
      (n.appId != ownAppId || n.selfTest) &&
      !n.ongoing &&
      !n.groupSummary &&
      !_blocked.contains(n.appId) &&
      !_dismissedOnBoard.contains(protocolKey(n.key));

  Future<void> _post(AndroidNotification notification) async {
    final session = _session;
    if (session == null ||
        !_supportsAndroidNotifications(session) ||
        !_shouldForward(notification)) {
      log.event('skipped');
      return;
    }
    final result = await session.notificationPost(
      notification.toProtocolFields(mask: _masked.contains(notification.appId)),
    );
    _originalKeys[protocolKey(notification.key)] = notification.key;
    _lastShown = result.shown;
    _lastError = null;
    log.event(result.shown ? 'posted_shown' : 'posted_filtered');
    notifyListeners();
  }

  Future<void> _remove(String key) async {
    final session = _session;
    if (session == null || !_supportsAndroidNotifications(session)) return;
    await session.notificationRemove(protocolKey(key));
    log.event('removed');
  }

  Future<void> _resync([List<AndroidNotification>? supplied]) async {
    final session = _session;
    if (session == null || !_supportsAndroidNotifications(session)) return;
    _syncing = true;
    notifyListeners();
    try {
      final active = supplied ?? await platform.activeNotifications();
      await session.notificationClear();
      _originalKeys.clear();
      for (final notification in active) {
        await _post(notification);
      }
      log.event('resynced');
    } finally {
      _syncing = false;
      if (!_disposed) notifyListeners();
    }
  }

  static const defaultTestTitle = 'ePager test';
  static const defaultTestBody = 'Notification forwarding is working.';

  /// Sends a test notification. With notification access and the post permission it is a real
  /// Android notification that comes back through the listener and the normal pipeline (filters and
  /// masking included); otherwise it is posted to the board directly. The default text is used when
  /// both fields are empty.
  Future<void> sendTestNotification({String? title, String? body}) async {
    final session = _session;
    if (session == null || !_supportsAndroidNotifications(session)) return;
    final useDefaults = (title ?? '').isEmpty && (body ?? '').isEmpty;
    final text = (
      title: useDefaults ? defaultTestTitle : title ?? '',
      body: useDefaults ? defaultTestBody : body ?? '',
    );
    final state = await platform.onboardingState();
    if (state.notificationAccess && state.postNotifications) {
      await platform.postTestNotification(title: text.title, body: text.body);
      return;
    }
    final result = await session.notificationPost(
      AndroidNotification(
        key: 'epager-test-${DateTime.now().millisecondsSinceEpoch}',
        appId: ownAppId,
        appName: 'ePager',
        title: text.title,
        body: text.body,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        importance: 4,
      ).toProtocolFields(mask: _masked.contains(ownAppId)),
    );
    _lastShown = result.shown;
    notifyListeners();
  }

  void _handleBoardEvent(Message event) {
    if (event.type != MsgType.notifDismissed) return;
    final source = event.fields['source'] as int?;
    final key = event.fields['key'] as String?;
    if (source != NotifSource.android || key == null) return;
    _dismissedOnBoard.add(key);
    unawaited(platform.cancel(_originalKeys.remove(key) ?? key));
    log.event('dismissed_on_board');
  }

  Future<void> drain() => _queue;

  @override
  void dispose() {
    _disposed = true;
    unawaited(_events?.cancel());
    unawaited(_boardEvents?.cancel());
    super.dispose();
  }
}
