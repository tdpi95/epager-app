import 'package:epager_app/features/forwarding/android_notification.dart';
import 'package:epager_app/features/forwarding/notification_forwarder.dart';
import 'package:epager_app/features/forwarding/notification_platform.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter/foundation.dart' as foundation;
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_notification_platform.dart';
import '../support/memory_board.dart';

void main() {
  group('Android notification mapping', () {
    test('production logger has no API that accepts notification content', () {
      final output = <String>[];
      final previous = foundation.debugPrint;
      foundation.debugPrint = (message, {wrapWidth}) => output.add(message ?? '');
      try {
        const DebugForwardingLog().event('posted', status: StatusCode.ok);
      } finally {
        foundation.debugPrint = previous;
      }
      expect(output.single, 'forwarding: posted status=${StatusCode.ok}');
      expect(output.single, isNot(contains('private')));
    });

    test('truncates UTF-8 only on a scalar boundary', () {
      expect(truncateTextUtf8('a😀b', 5), 'a😀');
      expect(truncateTextUtf8('a😀b', 4), 'a');
      expect(truncateTextUtf8('', 4), isNull);
    });

    test('hashes only keys over the 64-byte contract limit', () {
      expect(protocolKey('short'), 'short');
      final hashed = protocolKey('é' * 33);
      expect(hashed, hasLength(64));
      expect(hashed, matches(RegExp(r'^[0-9a-f]+$')));
    });

    test('maps Android categories and importance', () {
      expect(mapAndroidCategory('call'), Category.incomingCall);
      expect(mapAndroidCategory('event'), Category.schedule);
      expect(mapAndroidCategory('finance'), Category.businessAndFinance);
      expect(mapAndroidCategory('future_value'), Category.other);
      expect(
        [for (var i = 0; i <= 6; i++) mapAndroidImportance(i)],
        [
          Priority.low,
          Priority.low,
          Priority.low,
          Priority.normal,
          Priority.high,
          Priority.urgent,
          Priority.urgent,
        ],
      );
    });

    test('builds fields with truncation, timestamp and flags', () {
      final fields = AndroidNotification(
        key: 'key',
        appId: 'example.app',
        title: '😀' * 100,
        timestampMs: 2000,
        androidCategory: 'email',
        importance: 4,
        silent: true,
        preExisting: true,
        hasNegativeAction: true,
      ).toProtocolFields();
      expect((fields['title']! as String).runes, hasLength(64));
      expect(fields['timestamp'], 2);
      expect(fields['category'], Category.email);
      expect(fields['priority'], Priority.high);
      expect(
        fields['flags'],
        NotifFlags.silent |
            NotifFlags.important |
            NotifFlags.preExisting |
            NotifFlags.negativeAction,
      );
    });
  });

  group('NotificationForwarder', () {
    late MemoryBoard board;
    late BoardSession session;
    late FakeNotificationPlatform platform;
    late NotificationForwarder forwarder;

    setUp(() async {
      board = MemoryBoard(capabilities: capabilitiesValue(), config: defaultConfig('paper'));
      session = await BoardSession.open(board);
      platform = FakeNotificationPlatform();
      forwarder = NotificationForwarder(
        platform: platform,
        filters: MemoryForwardingFilterStore({'blocked.app'}),
        log: MemoryForwardingLog(),
      );
      await forwarder.start();
      forwarder.attachSession(session);
      await forwarder.drain();
      board.notificationPosts.clear();
      board.received.clear();
    });

    tearDown(() async {
      forwarder.dispose();
      await session.close();
      await platform.close();
    });

    test('reconnect clears the board and reposts active notifications', () async {
      forwarder.attachSession(null);
      platform.active = [notification('one'), notification('two')];
      forwarder.attachSession(session);
      await forwarder.drain();
      expect(board.received, [MsgType.notifClear, MsgType.notifPost, MsgType.notifPost]);
      expect(board.notificationPosts.map((p) => p['key']), ['one', 'two']);
    });

    test('filters private apps, own app, ongoing and group summaries on the phone', () async {
      platform.post(notification('a', appId: 'blocked.app'));
      platform.post(notification('b', appId: 'com.tdpi.epager.epager_app'));
      platform.post(notification('c', ongoing: true));
      platform.post(notification('d', groupSummary: true));
      platform.post(notification('e'));
      await pumpEvents();
      await forwarder.drain();
      expect(board.notificationPosts.single['key'], 'e');
    });

    test('masks numbers only for the chosen apps, before sending', () async {
      await forwarder.setAppMasked('bank.app', true);
      await forwarder.drain();
      board.notificationPosts.clear();
      platform.post(
        notification('a', appId: 'bank.app', title: 'Code 123456', body: 'Balance 1,234.50'),
      );
      platform.post(notification('b', title: 'Code 123456', body: 'Balance 1,234.50'));
      await pumpEvents();
      await forwarder.drain();
      expect(board.notificationPosts[0]['title'], 'Code ****');
      expect(board.notificationPosts[0]['body'], 'Balance ****');
      expect(board.notificationPosts[0]['app_name'], 'Private app');
      expect(board.notificationPosts[1]['title'], 'Code 123456');
      expect(board.notificationPosts[1]['body'], 'Balance 1,234.50');
    });

    test('changing the mask re-posts active notifications and is persisted', () async {
      platform.active = [notification('a', appId: 'bank.app', title: 'Code 123456')];
      await forwarder.setAppMasked('bank.app', true);
      await forwarder.drain();
      expect(board.notificationPosts.single['title'], 'Code ****');
      board.notificationPosts.clear();
      await forwarder.setAppMasked('bank.app', false);
      await forwarder.drain();
      expect(board.notificationPosts.single['title'], 'Code 123456');
      expect(forwarder.maskedApps, isEmpty);

      final store = MemoryForwardingFilterStore();
      final other = NotificationForwarder(platform: platform, filters: store);
      addTearDown(other.dispose);
      await other.start();
      await other.setAppMasked('bank.app', true);
      expect(store.masked, {'bank.app'});
    });

    test(
      'test notification uses custom text, or the defaults when both fields are empty',
      () async {
        await forwarder.sendTestNotification(title: 'Custom', body: 'Text');
        await forwarder.sendTestNotification(title: '', body: '');
        expect(board.notificationPosts[0]['title'], 'Custom');
        expect(board.notificationPosts[0]['body'], 'Text');
        expect(board.notificationPosts[1]['title'], NotificationForwarder.defaultTestTitle);
        expect(board.notificationPosts[1]['body'], NotificationForwarder.defaultTestBody);
      },
    );

    test(
      'with system access the test is a real notification that goes through the pipeline',
      () async {
        platform.state = const AndroidOnboardingState(
          notificationAccess: true,
          postNotifications: true,
          companionAssociated: false,
          ignoringBatteryOptimizations: false,
          serviceEnabled: false,
        );
        await forwarder.setAppMasked('com.tdpi.epager.epager_app', true);
        await forwarder.drain();
        board.notificationPosts.clear();
        await forwarder.sendTestNotification(title: 'Code 123456', body: 'Hello');
        await pumpEvents();
        await forwarder.drain();
        expect(platform.testNotifications.single, (title: 'Code 123456', body: 'Hello'));
        // Own app is normally never forwarded; the test one is, and per-app masking applies to it.
        expect(board.notificationPosts.single['title'], 'Code ****');
        expect(board.notificationPosts.single['body'], 'Hello');
      },
    );

    test('persists phone-side per-app changes', () async {
      await forwarder.setAppEnabled('new.app', false);
      platform.post(notification('a', appId: 'new.app'));
      await pumpEvents();
      await forwarder.drain();
      expect(board.notificationPosts, isEmpty);
    });

    test('removes notifications and accepts board-side filtering', () async {
      board.config[ConfigKey.notifMinPriority] = Priority.urgent;
      platform.post(notification('key'));
      await pumpEvents();
      await forwarder.drain();
      expect(forwarder.lastShown, isFalse);
      platform.remove('key');
      await pumpEvents();
      await forwarder.drain();
      expect(board.notificationRemovals, ['key']);
    });

    test('board dismissal cancels on Android without logging content', () async {
      final privateKey = 'private-key-never-log-${'x' * 80}';
      platform.post(notification(privateKey));
      await pumpEvents();
      await forwarder.drain();
      board.emit(
        BoardChar.notification,
        Message(
          MsgType.notifDismissed,
          fields: {'notif_id': 1, 'source': NotifSource.android, 'key': protocolKey(privateKey)},
        ),
      );
      await pumpEvents();
      expect(platform.cancelled, [privateKey]);
      expect((forwarder.log as MemoryForwardingLog).events.join(' '), isNot(contains(privateKey)));
    });
  });
}

AndroidNotification notification(
  String key, {
  String appId = 'allowed.app',
  bool ongoing = false,
  bool groupSummary = false,
  String title = 'Private title',
  String body = 'Private body',
}) => AndroidNotification(
  key: key,
  appId: appId,
  appName: 'Private app',
  title: title,
  body: body,
  ongoing: ongoing,
  groupSummary: groupSummary,
);

Future<void> pumpEvents() => Future<void>.delayed(Duration.zero);

class MemoryForwardingLog implements ForwardingLog {
  final List<String> events = [];

  @override
  void event(String name, {int? status}) => events.add('$name:${status ?? ''}');
}
