import 'dart:async';

import 'package:epager_app/features/forwarding/android_notification.dart';
import 'package:epager_app/features/forwarding/notification_platform.dart';

class FakeNotificationPlatform implements NotificationPlatform {
  FakeNotificationPlatform({
    this.state = const AndroidOnboardingState(
      notificationAccess: false,
      postNotifications: false,
      companionAssociated: false,
      ignoringBatteryOptimizations: false,
      serviceEnabled: false,
    ),
  });

  final _events = StreamController<NotificationPlatformEvent>.broadcast();
  AndroidOnboardingState state;
  List<AndroidNotification> active = [];
  final List<String> cancelled = [];
  int notificationAccessOpens = 0;
  final List<String> associationRequests = [];
  bool associationSucceeds = true;
  int batterySettingsOpens = 0;

  @override
  Stream<NotificationPlatformEvent> get events => _events.stream;

  void post(AndroidNotification notification) => _events.add(NotificationPosted(notification));
  void remove(String key) => _events.add(NotificationRemoved(key));

  @override
  Future<List<AndroidNotification>> activeNotifications() async => active;

  @override
  Future<void> cancel(String key) async => cancelled.add(key);

  @override
  Future<bool> associateCompanion(String deviceAddress) async {
    associationRequests.add(deviceAddress);
    if (!associationSucceeds) return false;
    state = AndroidOnboardingState(
      notificationAccess: state.notificationAccess,
      postNotifications: state.postNotifications,
      companionAssociated: true,
      ignoringBatteryOptimizations: state.ignoringBatteryOptimizations,
      serviceEnabled: state.serviceEnabled,
    );
    return true;
  }

  final List<({String title, String body})> testNotifications = [];

  /// Like Android: the notification comes back from the listener marked as this app's own test.
  @override
  Future<void> postTestNotification({required String title, required String body}) async {
    testNotifications.add((title: title, body: body));
    post(
      AndroidNotification(
        key: 'test-${testNotifications.length}',
        appId: 'one.tdpi.epager',
        appName: 'ePager',
        title: title,
        body: body,
        selfTest: true,
      ),
    );
  }

  @override
  Future<AndroidOnboardingState> onboardingState({String? deviceAddress}) async => state;

  @override
  Future<void> openBatterySettings() async => batterySettingsOpens++;

  @override
  Future<void> openNotificationAccess() async => notificationAccessOpens++;

  @override
  Future<bool> requestPostNotifications() async {
    state = AndroidOnboardingState(
      notificationAccess: state.notificationAccess,
      postNotifications: true,
      companionAssociated: state.companionAssociated,
      ignoringBatteryOptimizations: state.ignoringBatteryOptimizations,
      serviceEnabled: state.serviceEnabled,
    );
    return true;
  }

  @override
  Future<void> setServiceEnabled(bool enabled) async {
    state = AndroidOnboardingState(
      notificationAccess: state.notificationAccess,
      postNotifications: state.postNotifications,
      companionAssociated: state.companionAssociated,
      ignoringBatteryOptimizations: state.ignoringBatteryOptimizations,
      serviceEnabled: enabled,
    );
  }

  Future<void> close() => _events.close();
}
