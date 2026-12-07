import 'dart:typed_data';

import 'package:epager_app/ble/ble_link.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/assets/asset_transfer.dart';
import 'package:epager_app/features/demo/demo_board.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/features/forwarding/android_notification.dart';
import 'package:epager_app/features/forwarding/notification_forwarder.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_requests.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_notification_platform.dart';

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 10));

DemoBoards _boards({DateTime Function()? clock}) =>
    DemoBoards(connectDelay: Duration.zero, clock: clock);

Future<BoardSession> _open(DemoBoards boards, int variant) async =>
    BoardSession.open(await boards.connect(DemoEndpoint(variant)));

Map<String, Object> _notification(
  String key, {
  String appId = 'com.example.chat',
  int category = Category.social,
  int priority = Priority.normal,
  int flags = 0,
}) => {
  'key': key,
  'app_id': appId,
  'app_name': 'Chat',
  'title': 'Hello',
  'category': category,
  'priority': priority,
  'flags': flags,
};

void main() {
  test('Paper and LCD speak the pinned contract with their own display and keys', () async {
    final boards = _boards();
    final paper = await _open(boards, Variant.paper);
    final lcd = await _open(boards, Variant.lcd);
    expect(paper.canConfigure, isTrue);
    expect(paper.capabilities!.variant, Variant.paper);
    expect(paper.capabilities!.display.width, 200);
    expect(paper.capabilities!.has(Features.ota), isFalse);
    expect(lcd.capabilities!.variant, Variant.lcd);
    expect(lcd.capabilities!.display.resolvedType, DisplayType.lcdColor);
    expect(
      lcd.capabilities!.assetSupport.firstWhere((s) => s.assetType == AssetType.appIcon).format,
      AssetFormat.rgb565a8,
    );
    expect((await paper.configGet()).values.containsKey(ConfigKey.displayBrightness), isFalse);
    expect((await lcd.configGet()).values[ConfigKey.displayBrightness], isNotNull);
    await paper.close();
    await lcd.close();
  });

  test('demo saves Wi-Fi and acknowledges forgetting this phone before disconnecting', () async {
    final boards = _boards();
    final session = await _open(boards, Variant.lcd);
    addTearDown(session.close);
    await session.wifiSave('Office', password: 'test-passphrase');
    await session.wifiSave('Cafe');
    await session.wifiSave('Home');
    await session.wifiSave('Office');
    expect(await session.wifiList(), ['Office', 'Home', 'Cafe']);
    await session.wifiSave('Guest');
    expect(await session.wifiList(), ['Guest', 'Office', 'Home']);
    await session.wifiForget('Office');
    expect(await session.wifiList(), ['Guest', 'Home']);
    expect((await session.readStatus()).wifiState, WifiState.idle);
    await session.bondSetName('Demo phone');
    final phone = (await session.bondsList()).singleWhere((bond) => bond.thisPhone);
    expect(phone.name, 'Demo phone');
    await session.bondForget(phone.id);
    await session.closed;
    final repaired = await _open(boards, Variant.lcd);
    addTearDown(repaired.close);
    expect((await repaired.bondsList()).singleWhere((bond) => bond.thisPhone).name, isNull);
    expect(await repaired.wifiList(), ['Guest', 'Home']);
    await repaired.wifiForget();
    expect(await repaired.wifiList(), isEmpty);
  });

  test('config: write, CONFIG_CHANGED, conflict, refusal commits nothing, reset', () async {
    final session = await _open(_boards(), Variant.lcd);
    final events = <Message>[];
    session.events.listen(events.add);
    final start = (await session.configGet()).revision;

    final set = await session.configSet({ConfigKey.uiClock24h: false}, expectedRevision: start);
    expect(set.ok, isTrue);
    expect(set.revision, start + 1);
    await _settle();
    expect(events.single.type, MsgType.configChanged);
    expect(events.single.fields['key'], [ConfigKey.uiClock24h]);

    final stale = await session.configSet({ConfigKey.uiClock24h: true}, expectedRevision: start);
    expect(stale.status, StatusCode.revisionConflict);

    final refused = await session.configSetRaw({
      ConfigKey.uiClock24h: encodeConfigValue(configKeySpecs[ConfigKey.uiClock24h]!, true),
      ConfigKey.displayBrightness: Uint8List.fromList([101]),
    });
    expect(refused.status, StatusCode.outOfRange);
    expect((await session.configGet([ConfigKey.uiClock24h])).values[ConfigKey.uiClock24h], isFalse);

    final unknown = await session.configSetRaw({
      0x7FF0: Uint8List.fromList([1]),
    });
    expect(unknown.ok, isTrue);
    expect(unknown.keyStatus[0x7FF0], StatusCode.unknownKey);

    await session.configReset();
    final defaults = demoDefaultConfig('lcd');
    expect(
      (await session.configGet([ConfigKey.uiClock24h])).values[ConfigKey.uiClock24h],
      defaults[ConfigKey.uiClock24h],
    );
    await session.close();
  });

  test('clock faces keep their own options; selecting a face loads them', () async {
    final session = await _open(_boards(), Variant.lcd);
    Future<Object?> opts() async =>
        (await session.configGet([ConfigKey.uiClockFaceOpts])).values[ConfigKey.uiClockFaceOpts];
    await session.configSet({ConfigKey.uiClockFaceId: 'epager.big'});
    await session.configSet({ConfigKey.uiClockFaceOpts: '0301'});
    await session.configSet({ConfigKey.uiClockFaceId: 'epager.night'});
    expect(await opts(), '');
    await session.configSet({ConfigKey.uiClockFaceOpts: '0200'});
    await session.configSet({ConfigKey.uiClockFaceId: 'epager.big'});
    expect(await opts(), '0301');
    // Writing both in one batch: the written options win and are stored for the new face.
    await session.configSet({
      ConfigKey.uiClockFaceId: 'epager.night',
      ConfigKey.uiClockFaceOpts: '0100',
    });
    expect(await opts(), '0100');
    await session.configSet({ConfigKey.uiClockFaceId: 'epager.big'});
    await session.configSet({ConfigKey.uiClockFaceId: 'epager.night'});
    expect(await opts(), '0100');
  });

  test('seen apps: seeded, policy change emits CONFIG_CHANGED, forget drops the icon', () async {
    final boards = _boards();
    final session = await _open(boards, Variant.paper);
    final events = <Message>[];
    session.events.listen(events.add);
    final apps = await session.appsList();
    expect(apps.map((a) => a.appId), contains('com.example.messages'));
    expect(apps.firstWhere((a) => a.appId == 'com.example.newsletter').policy, AppPolicy.block);

    await session.appsSetPolicy({'com.example.messages': AppPolicy.block});
    await _settle();
    expect(events.last.type, MsgType.configChanged);
    expect(
      (await session.appsList()).firstWhere((a) => a.appId == 'com.example.messages').policy,
      AppPolicy.block,
    );

    await uploadAsset(
      session,
      assetType: AssetType.appIcon,
      id: appIconId('com.example.calendar'),
      file: Uint8List(60),
      version: 'v1',
    );
    final listed = await session.assetList();
    expect(listed.single.id, appIconId('com.example.calendar'));
    expect(listed.single.version, 'v1');

    await session.appsForget(['com.example.calendar']);
    expect((await session.appsList()).map((a) => a.appId), isNot(contains('com.example.calendar')));
    expect(await session.assetList(), isEmpty);
    await session.close();
  });

  test('transfer: too large and unsupported asset types are refused', () async {
    final session = await _open(_boards(), Variant.paper);
    await expectLater(
      uploadAsset(session, assetType: AssetType.appIcon, id: 'big', file: Uint8List(89)),
      throwsA(isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.tooLarge)),
    );
    await expectLater(
      uploadAsset(session, assetType: AssetType.font, id: 'f', file: Uint8List(10)),
      throwsA(
        isA<BoardStatusException>().having((e) => e.status, 'status', StatusCode.unsupported),
      ),
    );
    await session.close();
  });

  test('notifications: filters, APP_SEEN for a new app, counts and the last received', () async {
    final boards = _boards(clock: () => DateTime.utc(2026, 11, 30, 12));
    final board = boards.of(Variant.paper);
    final session = await _open(boards, Variant.paper);
    final events = <Message>[];
    session.events.listen(events.add);

    final first = await session.notificationPost(_notification('a'));
    expect(first.shown, isTrue);
    await _settle();
    expect(events.single.type, MsgType.appSeen);
    expect((events.single.fields['app']! as Map)['app_id'], 'com.example.chat');
    expect(board.shownCount.value, 1);
    expect(board.lastReceived.value!.shown, isTrue);
    expect(board.lastReceived.value!.appName, 'Chat');

    // Same app again: no second APP_SEEN; an update of the same key keeps the count.
    await session.notificationPost(_notification('a'));
    await _settle();
    expect(events, hasLength(1));
    expect(board.shownCount.value, 1);

    final blocked = await session.notificationPost(
      _notification('b', appId: 'com.example.newsletter'),
    );
    expect(blocked.shown, isFalse);
    expect(board.lastReceived.value!.hiddenBy, DemoHiddenReason.appPolicy);

    final silent = await session.notificationPost(_notification('c', flags: NotifFlags.silent));
    expect(silent.shown, board.config[ConfigKey.notifShowSilent] == true);

    await session.configSet({ConfigKey.notifMinPriority: Priority.high});
    expect((await session.notificationPost(_notification('d'))).shown, isFalse);
    expect(board.lastReceived.value!.hiddenBy, DemoHiddenReason.priority);

    await session.notificationRemove('a');
    expect(board.shownCount.value, board.config[ConfigKey.notifShowSilent] == true ? 1 : 0);
    await session.notificationClear();
    expect(board.shownCount.value, 0);
    await session.close();
  });

  test('quiet hours hide notifications once the clock is set', () async {
    final boards = _boards(clock: () => DateTime.utc(2026, 11, 30, 23)); // 23:00 UTC
    final session = await _open(boards, Variant.paper);
    await session.configSet({
      ConfigKey.quietEnabled: true,
      ConfigKey.quietStartMin: 22 * 60,
      ConfigKey.quietEndMin: 7 * 60,
    });
    expect((await session.notificationPost(_notification('a'))).shown, isTrue); // clock unset
    await session.timeSync(DateTime.utc(2026, 11, 30, 23)); // a UTC DateTime: offset 0
    expect((await session.notificationPost(_notification('b'))).shown, isFalse);
    expect(boards.of(Variant.paper).lastReceived.value!.hiddenBy, DemoHiddenReason.quietHours);
    await session.close();
  });

  test('state survives reconnecting; a new link closes the old one', () async {
    final boards = _boards();
    final first = await _open(boards, Variant.paper);
    await first.configSet({ConfigKey.uiClock24h: false});
    final second = await _open(boards, Variant.paper);
    await first.link.closed.timeout(const Duration(seconds: 1));
    expect(first.link.isClosed, isTrue);
    expect((await second.configGet([ConfigKey.uiClock24h])).values[ConfigKey.uiClock24h], isFalse);
    await second.close();
  });

  test('the default connector opens demo boards only when given them', () async {
    final boards = _boards();
    final connector = DefaultLinkConnector(allowTcp: false, demo: boards.connect);
    final link = await connector.connect(const DemoEndpoint(Variant.lcd));
    expect(link.description, 'demo');
    await link.close();
    await expectLater(
      const DefaultLinkConnector(allowTcp: false).connect(const DemoEndpoint(Variant.lcd)),
      throwsUnsupportedError,
    );
  });

  test('demo endpoints round-trip through JSON with their own key', () {
    const e = DemoEndpoint(Variant.lcd);
    expect(BoardEndpoint.fromJson(e.toJson()), e);
    expect(e.key, isNot(const DemoEndpoint(Variant.paper).key));
  });

  test('Android forwarding reaches the demo board through the normal pipeline', () async {
    final boards = _boards();
    final platform = FakeNotificationPlatform();
    final forwarder = NotificationForwarder(
      platform: platform,
      filters: MemoryForwardingFilterStore(),
    );
    final controller = BoardController(
      endpoint: const DemoEndpoint(Variant.paper),
      connector: DefaultLinkConnector(allowTcp: false, demo: boards.connect),
      onSessionChanged: forwarder.attachSession,
    );
    await forwarder.start();
    await controller.connect();
    expect(controller.phase, ConnectionPhase.connected);
    platform.post(
      const AndroidNotification(
        key: 'k1',
        appId: 'com.example.chat',
        appName: 'Chat',
        title: 'Lunch?',
        timestampMs: 0,
      ),
    );
    await _settle();
    final last = boards.of(Variant.paper).lastReceived.value!;
    expect(last.appName, 'Chat');
    expect(last.title, 'Lunch?');
    await _settle();
    expect(controller.apps!.map((a) => a.appId), contains('com.example.chat')); // APP_SEEN
    controller.dispose();
    forwarder.dispose();
    await platform.close();
  });
}
