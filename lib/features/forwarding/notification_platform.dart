import 'dart:async';

import 'package:flutter/services.dart';

import 'android_notification.dart';

sealed class NotificationPlatformEvent {
  const NotificationPlatformEvent();
}

class NotificationPosted extends NotificationPlatformEvent {
  const NotificationPosted(this.notification);
  final AndroidNotification notification;
}

class NotificationRemoved extends NotificationPlatformEvent {
  const NotificationRemoved(this.key);
  final String key;
}

class NotificationsResync extends NotificationPlatformEvent {
  const NotificationsResync(this.active);
  final List<AndroidNotification> active;
}

class AndroidOnboardingState {
  const AndroidOnboardingState({
    required this.notificationAccess,
    required this.postNotifications,
    required this.companionAssociated,
    required this.ignoringBatteryOptimizations,
    required this.serviceEnabled,
  });

  factory AndroidOnboardingState.fromMap(Map<Object?, Object?> map) => AndroidOnboardingState(
    notificationAccess: map['notificationAccess'] as bool? ?? false,
    postNotifications: map['postNotifications'] as bool? ?? false,
    companionAssociated: map['companionAssociated'] as bool? ?? false,
    ignoringBatteryOptimizations: map['ignoringBatteryOptimizations'] as bool? ?? false,
    serviceEnabled: map['serviceEnabled'] as bool? ?? false,
  );

  final bool notificationAccess;
  final bool postNotifications;
  final bool companionAssociated;
  final bool ignoringBatteryOptimizations;
  final bool serviceEnabled;
}

abstract interface class NotificationPlatform {
  Stream<NotificationPlatformEvent> get events;
  Future<List<AndroidNotification>> activeNotifications();
  Future<void> cancel(String key);

  /// Posts a real Android notification from this app; the listener then reports it as [selfTest].
  Future<void> postTestNotification({required String title, required String body});
  Future<AndroidOnboardingState> onboardingState({String? deviceAddress});
  Future<void> openNotificationAccess();
  Future<bool> requestPostNotifications();
  Future<bool> associateCompanion(String deviceAddress);
  Future<void> openBatterySettings();
  Future<void> setServiceEnabled(bool enabled);
}

class MethodChannelNotificationPlatform implements NotificationPlatform {
  const MethodChannelNotificationPlatform();

  static const _methods = MethodChannel('one.tdpi.epager/notifications');
  static const _events = EventChannel('one.tdpi.epager/notification_events');

  @override
  Stream<NotificationPlatformEvent> get events => _events.receiveBroadcastStream().map((raw) {
    final map = (raw as Map).cast<Object?, Object?>();
    return switch (map['type']) {
      'posted' => NotificationPosted(
        AndroidNotification.fromMap((map['notification']! as Map).cast()),
      ),
      'removed' => NotificationRemoved(map['key']! as String),
      'resync' => NotificationsResync([
        for (final item in map['active'] as List? ?? const [])
          AndroidNotification.fromMap((item as Map).cast()),
      ]),
      _ => throw FormatException('unknown notification platform event'),
    };
  });

  @override
  Future<List<AndroidNotification>> activeNotifications() async => [
    for (final item in await _methods.invokeListMethod<Object?>('activeNotifications') ?? const [])
      AndroidNotification.fromMap((item as Map).cast()),
  ];

  @override
  Future<void> cancel(String key) => _methods.invokeMethod<void>('cancel', {'key': key});

  @override
  Future<void> postTestNotification({required String title, required String body}) =>
      _methods.invokeMethod<void>('postTestNotification', {'title': title, 'body': body});

  @override
  Future<AndroidOnboardingState> onboardingState({String? deviceAddress}) async =>
      AndroidOnboardingState.fromMap(
        await _methods.invokeMapMethod<Object?, Object?>('onboardingState', {
              'deviceAddress': deviceAddress,
            }) ??
            const {},
      );

  @override
  Future<void> openNotificationAccess() => _methods.invokeMethod<void>('openNotificationAccess');

  @override
  Future<bool> requestPostNotifications() async =>
      await _methods.invokeMethod<bool>('requestPostNotifications') ?? false;

  @override
  Future<bool> associateCompanion(String deviceAddress) async =>
      await _methods.invokeMethod<bool>('associateCompanion', {'deviceAddress': deviceAddress}) ??
      false;

  @override
  Future<void> openBatterySettings() => _methods.invokeMethod<void>('openBatterySettings');

  @override
  Future<void> setServiceEnabled(bool enabled) =>
      _methods.invokeMethod<void>('setServiceEnabled', {'enabled': enabled});
}
