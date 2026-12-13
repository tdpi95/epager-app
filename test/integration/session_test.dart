// BoardSession against the pinned fake board over TCP (protocol.md §10).
@Tags(['integration'])
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:epager_app/features/forwarding/android_notification.dart';
import 'package:epager_app/features/forwarding/notification_forwarder.dart';
import 'package:epager_app/features/forwarding/notification_platform.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_requests.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_board.dart';

void main() {
  late FakeBoardProcess board;
  late BoardSession session;

  setUp(() async {
    board = await FakeBoardProcess.start();
    session = await BoardSession.open(await board.connect());
  });

  tearDown(() async {
    await session.close();
    await board.stop();
  });

  Future<Message> nextEvent(int type) =>
      session.events.firstWhere((e) => e.type == type).timeout(const Duration(seconds: 5));

  test('reads Capabilities first: compatible Paper', () {
    final caps = session.capabilities!;
    expect(session.compatibility.status, CompatibilityStatus.compatible);
    expect(caps.contractVersion, contractVersion);
    expect(caps.variant, Variant.paper);
    expect(caps.supportFor(AssetType.appIcon), isNotEmpty);
    expect(session.canConfigure, isTrue);
  });

  test('the core-only fake board refuses Wi-Fi list without the feature', () async {
    expect(session.capabilities!.hasWifiList, isFalse);
    await expectLater(
      session.wifiList(),
      throwsA(
        isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.unsupported),
      ),
    );
  });

  test('name and forget bonds, with an acknowledgement before self-disconnect', () async {
    expect(session.capabilities!.has(Features.bonds), isTrue);
    final thisPhone = (await session.bondsList()).single;
    expect(thisPhone.thisPhone, isTrue);
    await session.bondSetName('Điện thoại');
    expect((await session.bondsList()).single.name, 'Điện thoại');
    await session.bondSetName('');
    expect((await session.bondsList()).single.name, isNull);

    await board.command('bonded 2');
    await board.command('bonds', expect: RegExp(r'\s[0-9a-f]{8} -$'));
    final other = (await session.bondsList()).singleWhere((bond) => !bond.thisPhone);
    await session.bondForget(other.id);
    await expectLater(
      session.bondForget(other.id),
      throwsA(isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.notFound)),
    );
    expect((await session.bondsList()).single.id, thisPhone.id);
    await session.bondForget(thisPhone.id);
    await session.closed.timeout(const Duration(seconds: 4));
  });

  test('config round trip with CONFIG_CHANGED', () async {
    final before = await session.configGet();
    expect(before.values[ConfigKey.uiClock24h], isTrue);
    expect(before.values.containsKey(ConfigKey.displayFullRefreshEvery), isTrue);

    final changed = nextEvent(MsgType.configChanged);
    final result = await session.configSet({
      ConfigKey.uiClock24h: false,
    }, expectedRevision: before.revision);
    expect(result.ok, isTrue);
    expect(result.revision, before.revision + 1);
    expect(result.keyStatus, {ConfigKey.uiClock24h: StatusCode.ok});

    final event = await changed;
    expect(event.fields['revision'], before.revision + 1);
    expect(event.fields['key'], [ConfigKey.uiClock24h]);

    final after = await session.configGet([ConfigKey.uiClock24h]);
    expect(after.values, {ConfigKey.uiClock24h: false});
    expect(after.revision, before.revision + 1);
  });

  test('clock faces: selecting a built-in face by id (0.16.0)', () async {
    final caps = session.capabilities!;
    expect(caps.hasClockFaces, isTrue);
    // --no-screen is the core library without the face renderer: it lists no built-in faces. The
    // board does not check that a face exists when the id is set (protocol.md §5).
    expect(caps.builtinFaces, isEmpty);
    final before = await session.configGet();
    expect(before.values[ConfigKey.uiClockFaceId], '');
    expect(before.values[ConfigKey.quietRadioOff], isTrue);

    const face = 'epager.big';
    final result = await session.configSet({
      ConfigKey.uiClockFaceId: face,
    }, expectedRevision: before.revision);
    expect(result.keyStatus, {ConfigKey.uiClockFaceId: StatusCode.ok});
    expect((await session.configGet()).values[ConfigKey.uiClockFaceId], face);
  });

  test('stale expected_revision is a conflict and commits nothing', () async {
    final before = await session.configGet();
    await session.configSet({ConfigKey.displayShowBody: false});
    final result = await session.configSet({
      ConfigKey.uiClock24h: false,
    }, expectedRevision: before.revision);
    expect(result.status, StatusCode.revisionConflict);
    final after = await session.configGet();
    expect(after.values[ConfigKey.uiClock24h], isTrue);
    expect(after.values[ConfigKey.displayShowBody], isFalse);
    expect(after.revision, before.revision + 1);
  });

  test('unknown config keys are skipped per key, known ones committed', () async {
    const unknownKey = 0x7FF0;
    expect(configKeySpecs.containsKey(unknownKey), isFalse);
    final result = await session.configSetRaw({
      unknownKey: Uint8List.fromList([1]),
      ConfigKey.uiTempUnit: encodeConfigValue(
        configKeySpecs[ConfigKey.uiTempUnit]!,
        TempUnit.fahrenheit,
      ),
    });
    expect(result.ok, isTrue);
    expect(result.keyStatus, {
      unknownKey: StatusCode.unknownKey,
      ConfigKey.uiTempUnit: StatusCode.ok,
    });
    final get = await session.configGet([unknownKey, ConfigKey.uiTempUnit]);
    expect(get.values, {ConfigKey.uiTempUnit: TempUnit.fahrenheit});
    expect(get.unknownKeys, isEmpty, reason: 'the board omits keys it does not have');
  });

  test('invalid known value: nothing committed, status of the failing key', () async {
    final result = await session.configSetRaw({
      ConfigKey.uiClock24h: Uint8List.fromList([0]),
      ConfigKey.quietStartMin: Uint8List.fromList([0xA0, 0x05]), // 1440 > max 1439
    });
    expect(result.status, StatusCode.outOfRange);
    expect((await session.configGet([ConfigKey.uiClock24h])).values[ConfigKey.uiClock24h], isTrue);
  });

  test('config reset restores defaults', () async {
    await session.configSet({ConfigKey.uiLanguage: Language.vi});
    final revision = await session.configReset();
    final get = await session.configGet();
    expect(get.revision, revision);
    expect(get.values[ConfigKey.uiLanguage], configKeySpecs[ConfigKey.uiLanguage]!.defaultValue);
  });

  test('time sync updates time.tz_offset_min', () async {
    final now = DateTime.now();
    await session.timeSync(now);
    final get = await session.configGet([ConfigKey.timeTzOffsetMin]);
    expect(get.values[ConfigKey.timeTzOffsetMin], now.timeZoneOffset.inMinutes);
  });

  test('seen apps: APP_SEEN, policy change emits CONFIG_CHANGED without keys, forget', () async {
    final seen = nextEvent(MsgType.appSeen);
    await board.command('post "Hello" "World" app=Chat id=com.example.chat', expect: 'posted');
    final app = (await seen).fields['app']! as Map;
    expect(app['app_id'], 'com.example.chat');

    var apps = await session.appsList();
    expect(apps.map((a) => a.appId), contains('com.example.chat'));
    expect(apps.firstWhere((a) => a.appId == 'com.example.chat').policy, AppPolicy.default_);

    final rev = (await session.configGet()).revision;
    final changed = nextEvent(MsgType.configChanged);
    final newRev = await session.appsSetPolicy({'com.example.chat': AppPolicy.block});
    expect(newRev, rev + 1);
    final event = await changed;
    expect(event.fields['revision'], rev + 1);
    expect(event.fields['key'], isNull);

    apps = await session.appsList();
    expect(apps.firstWhere((a) => a.appId == 'com.example.chat').policy, AppPolicy.block);

    await session.appsForget(['com.example.chat']);
    apps = await session.appsList();
    expect(apps.map((a) => a.appId), isNot(contains('com.example.chat')));
  });

  test('Dart forwarding pipeline posts and reports board-side filtering', () async {
    final platform = _IntegrationNotificationPlatform();
    final forwarder = NotificationForwarder(
      platform: platform,
      filters: MemoryForwardingFilterStore(),
    );
    addTearDown(forwarder.dispose);
    addTearDown(platform.close);
    await forwarder.start();
    forwarder.attachSession(session);
    await forwarder.drain();

    platform.post(_notification('shown'));
    await Future<void>.delayed(Duration.zero);
    await forwarder.drain();
    expect(forwarder.lastShown, isTrue);

    await session.appsSetPolicy({'com.example.forwarded': AppPolicy.block});
    platform.post(_notification('filtered'));
    await Future<void>.delayed(Duration.zero);
    await forwarder.drain();
    expect(forwarder.lastShown, isFalse);

    platform.remove('filtered');
    await Future<void>.delayed(Duration.zero);
    await forwarder.drain();
  });

  test('apps list pages past one response', () async {
    final policies = {for (var i = 0; i < 40; i++) 'com.example.app$i': AppPolicy.allow};
    for (final batch in [policies.keys.take(20), policies.keys.skip(20)]) {
      await session.appsSetPolicy({for (final id in batch) id: AppPolicy.allow});
    }
    final apps = await session.appsList();
    expect(apps.map((a) => a.appId).toSet(), containsAll(policies.keys));
  });

  test('device status read and DEVICE_STATUS event', () async {
    final status = await session.readStatus();
    expect(status.otaState, OtaState.none);
    final event = nextEvent(MsgType.deviceStatus);
    await board.command('battery 42');
    final updated = DeviceStatus.fromMessage(await event);
    expect(updated.batteryPct, 42);
    expect(await session.readBattery(), 42);
  });

  test('ERROR for a request on the wrong characteristic', () async {
    await expectLater(
      session.request(MsgType.configGet, null, BoardChar.notification),
      throwsA(
        isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.unknownMessage),
      ),
    );
  });

  test('a closed link fails pending and later requests', () async {
    await board.command('disconnect');
    await session.closed.timeout(const Duration(seconds: 5));
    await expectLater(session.configGet(), throwsA(anything));
  });

  group('board with ATT MTU 23', () {
    test('responses arrive in many segments and are reassembled', () async {
      final small = await FakeBoardProcess.start(args: ['--mtu', '23']);
      addTearDown(small.stop);
      final s = await BoardSession.open(await small.connect());
      addTearDown(s.close);
      final config = await s.configGet();
      // The fake board is a Paper: LCD-only keys are absent.
      expect(
        config.values.keys.toSet(),
        configKeySpecs.values.where((k) => k.appliesTo('paper')).map((k) => k.id).toSet(),
      );
      expect(config.unknownKeys, isEmpty);
      await s.appsSetPolicy({
        for (var i = 0; i < 10; i++) 'com.example.long.app.id$i': AppPolicy.allow,
      });
      expect(await s.appsList(), hasLength(10));
    });
  });
}

AndroidNotification _notification(String key) => AndroidNotification(
  key: key,
  appId: 'com.example.forwarded',
  appName: 'Forwarded app',
  title: 'Hello',
  body: 'World',
  importance: 4,
);

class _IntegrationNotificationPlatform implements NotificationPlatform {
  final _events = StreamController<NotificationPlatformEvent>.broadcast();

  void post(AndroidNotification notification) => _events.add(NotificationPosted(notification));
  void remove(String key) => _events.add(NotificationRemoved(key));

  @override
  Stream<NotificationPlatformEvent> get events => _events.stream;

  @override
  Future<List<AndroidNotification>> activeNotifications() async => [];

  @override
  Future<void> cancel(String key) async {}

  @override
  Future<void> postTestNotification({required String title, required String body}) async {}

  @override
  Future<bool> associateCompanion(String deviceAddress) async => true;

  @override
  Future<AndroidOnboardingState> onboardingState({String? deviceAddress}) async =>
      const AndroidOnboardingState(
        notificationAccess: true,
        postNotifications: true,
        companionAssociated: true,
        ignoringBatteryOptimizations: true,
        serviceEnabled: true,
      );

  @override
  Future<void> openBatterySettings() async {}

  @override
  Future<void> openNotificationAccess() async {}

  @override
  Future<bool> requestPostNotifications() async => true;

  @override
  Future<void> setServiceEnabled(bool enabled) async {}

  Future<void> close() => _events.close();
}
