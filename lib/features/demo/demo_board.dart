// A simulated board inside the app, for people without one (and for store review). It answers with
// this app's own codec and the pinned registry, so it is not a reference for the firmware: the
// integration tests run against the real fake board. State lives in memory for one app run.
import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, listEquals;

import '../../ble/board_link.dart';
import '../../protocol/protocol.dart';
import 'demo_connectivity.dart';

/// The demo boards of this app run, one per variant, so settings survive leaving the screen.
class DemoBoards {
  DemoBoards({this.connectDelay = const Duration(milliseconds: 400), DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// A short pause on connect, so the screen shows "Connecting" as with a real board.
  final Duration connectDelay;
  final DateTime Function() _clock;
  final Map<int, DemoBoard> _boards = {};

  /// The variants offered in the app.
  static const List<int> variants = [Variant.paper, Variant.lcd];

  DemoBoard of(int variant) =>
      _boards.putIfAbsent(variant, () => DemoBoard(variant: variant, clock: _clock));

  Future<BoardLink> connect(DemoEndpoint endpoint) async {
    if (connectDelay > Duration.zero) await Future<void>.delayed(connectDelay);
    return of(endpoint.variant).open();
  }
}

/// Why the demo board did not show a notification (protocol.md §6.3, in that order).
enum DemoHiddenReason { appPolicy, category, priority, silent, quietHours }

/// What the demo board did with the last notification it got. Shown on the phone only.
class DemoReceived {
  const DemoReceived({
    required this.appName,
    required this.title,
    required this.hiddenBy,
    required this.at,
  });

  final String appName;
  final String title;

  /// Null when the board showed it.
  final DemoHiddenReason? hiddenBy;
  final DateTime at;

  bool get shown => hiddenBy == null;
}

class _StoredNotification {
  _StoredNotification(this.id, this.shown);

  final int id;
  bool shown;
}

/// Default values of the config keys a board of [variantName] has.
Map<int, Object> demoDefaultConfig(String variantName) => {
  for (final spec in configKeySpecs.values)
    if (spec.appliesTo(variantName)) spec.id: spec.defaultValue,
};

class DemoBoard {
  DemoBoard({required this.variant, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      config = demoDefaultConfig(enumSpecs['variant']!.nameOf(variant)) {
    final now = _utcSeconds();
    apps.addAll([
      _app('com.example.messages', 'Messages', AppPolicy.default_, now - 600),
      _app('com.example.calendar', 'Calendar', AppPolicy.allow, now - 3600),
      _app('com.example.newsletter', 'Newsletter', AppPolicy.block, now - 86400),
    ]);
  }

  final int variant;
  final DateTime Function() _clock;
  final Map<int, Object> config;
  int revision = 1;
  final List<Map<String, Object>> apps = [];

  /// Installed assets by "type/id".
  final Map<String, ({Uint8List data, String? version})> assets = {};
  final LinkedHashMap<String, _StoredNotification> _notifications = LinkedHashMap();
  int _nextNotificationId = 1;
  bool _clockSet = false;
  final _connectivity = DemoConnectivity(otherPhones: {2: null});
  _DemoLink? _link;

  /// The last notification the board received, for the demo screen.
  final ValueNotifier<DemoReceived?> lastReceived = ValueNotifier(null);

  /// Notifications currently shown (DEVICE_STATUS `notif_count`).
  final ValueNotifier<int> shownCount = ValueNotifier(0);

  String get variantName => enumSpecs['variant']!.nameOf(variant);
  bool get _isLcd => variant == Variant.lcd;
  int get batteryPct => _isLcd ? 64 : 82;

  /// A new link; an older one is closed, as the real board takes one phone at a time.
  BoardLink open() {
    unawaited(_link?.close());
    _connectivity.pairThisPhone();
    return _link = _DemoLink(this);
  }

  Uint8List get capabilities => encodeMessage(
    Message(
      MsgType.capabilities,
      fields: {
        'contract_version': contractVersion,
        'device_name': _isLcd ? 'ePager Demo LCD' : 'ePager Demo Paper',
        'board_id': _isLcd ? 'demo_lcd' : 'demo_paper',
        'variant': variant,
        'firmware_version': 'demo',
        'display': _isLcd
            ? {
                'type': DisplayType.lcdColor,
                'width': 296,
                'height': 240,
                'color_depth': 16,
                'refresh_class': RefreshClass.lcd,
              }
            : {
                'type': DisplayType.epaperBw,
                'width': 200,
                'height': 200,
                'color_depth': 1,
                'refresh_class': RefreshClass.epaper,
              },
        // As the contract's capabilities vectors, without OTA: a demo board cannot be updated.
        'features': _isLcd
            ? Features.ancs |
                  Features.androidNotifications |
                  Features.assets |
                  Features.battery |
                  Features.touch |
                  Features.buttons |
                  Features.weather |
                  Features.wifi |
                  Features.bonds
            : Features.ancs |
                  Features.androidNotifications |
                  Features.assets |
                  Features.battery |
                  Features.rtc |
                  Features.buttons |
                  Features.climate |
                  Features.bonds,
        'transports': Transports.ble,
        'storage_total': _isLcd ? 8257536 : 1966080,
        'storage_free': _isLcd ? 8200000 : 1900000,
        'asset_support': _isLcd
            ? [
                {
                  'asset_type': AssetType.background,
                  'format': AssetFormat.rgb565,
                  'max_size': 142096,
                },
                {
                  'asset_type': AssetType.appIcon,
                  'format': AssetFormat.rgb565a8,
                  'max_size': 3088,
                  'width': 32,
                  'height': 32,
                },
                {
                  'asset_type': AssetType.clockFace,
                  'format': AssetFormat.clockFaceV1,
                  'max_size': 1048576,
                },
              ]
            : [
                {'asset_type': AssetType.background, 'format': AssetFormat.mono1, 'max_size': 5016},
                {
                  'asset_type': AssetType.appIcon,
                  'format': AssetFormat.mono1,
                  'max_size': 88,
                  'width': 24,
                  'height': 24,
                },
                {
                  'asset_type': AssetType.clockFace,
                  'format': AssetFormat.clockFaceV1,
                  'max_size': 65536,
                },
              ],
        'max_mtu': 517,
        'config_revision': revision,
        'pairing_mode': false,
        'builtin_face': _isLcd ? ['epager.big', 'epager.night'] : ['epager.big', 'epager.minimal'],
      },
    ),
  );

  Message get status => Message(
    MsgType.deviceStatus,
    fields: {
      'battery_pct': batteryPct,
      'external_power': ExternalPower.no,
      'notif_count': shownCount.value,
      'bonded_count': _connectivity.bondedCount,
      'pairing_mode': _connectivity.bondedCount == 0,
      if (_isLcd) ..._connectivity.wifiStatus,
      'ota_state': OtaState.none,
    },
  );

  int _utcSeconds() => _clock().toUtc().millisecondsSinceEpoch ~/ 1000;

  static Map<String, Object> _app(String id, String name, int policy, int lastSeen) => {
    'app_id': id,
    'name': name,
    'policy': policy,
    'source': NotifSource.android,
    'last_seen': lastSeen,
  };

  void _emit(BoardChar char, Message event) => _link?.emit(char, event);

  void _reply(BoardChar char, Message req, Map<String, Object> fields) =>
      _emit(char, Message(req.type | 0x80, reqId: req.reqId, fields: fields));

  void _handle(BoardChar char, Message req) {
    final f = req.fields;
    switch (req.type) {
      case MsgType.configGet:
        final keys = (f['key'] as List?)?.cast<int>() ?? (config.keys.toList()..sort());
        _reply(char, req, {
          'status': StatusCode.ok,
          'revision': revision,
          'entry': [
            for (final k in keys)
              if (config.containsKey(k))
                {'key': k, 'value': encodeConfigValue(configKeySpecs[k]!, config[k]!)},
          ],
        });
      case MsgType.configSet:
        _configSet(char, req);
      case MsgType.configReset:
        _commit(char, req, demoDefaultConfig(variantName)..remove(ConfigKey.timeTzOffsetMin));
      case MsgType.timeSync:
        _clockSet = true;
        final tz = f['tz_offset_min']! as int;
        if (config[ConfigKey.timeTzOffsetMin] != tz) {
          config[ConfigKey.timeTzOffsetMin] = tz;
          revision++;
        }
        _reply(char, req, {'status': StatusCode.ok});
      case MsgType.wifiSet:
        final result = _isLcd ? _connectivity.wifiSet(f) : StatusCode.unsupported;
        _reply(char, req, {'status': result});
        if (result == StatusCode.ok) _emit(BoardChar.status, status);
      case MsgType.wifiList:
        _reply(char, req, _isLcd ? _connectivity.wifiList() : {'status': StatusCode.unsupported});
      case MsgType.bondsList:
        _reply(char, req, _connectivity.bondsList());
      case MsgType.bondSetName:
        _reply(char, req, {'status': _connectivity.bondSetName(f['name']! as String)});
      case MsgType.bondForget:
        final result = _connectivity.bondForget(f['id']! as int);
        _reply(char, req, {'status': result.status});
        if (result.disconnect) {
          final link = _link;
          unawaited(link?.closeAfterNotifications());
        } else if (result.status == StatusCode.ok) {
          _emit(BoardChar.status, status);
        }
      case MsgType.appsList:
        final offset = f['offset'] as int? ?? 0;
        final limit = f['limit'] as int? ?? 16;
        _reply(char, req, {
          'status': StatusCode.ok,
          'total': apps.length,
          'app': apps.skip(offset).take(limit).toList(),
        });
      case MsgType.appsSetPolicy:
        for (final e in (f['entry']! as List).cast<Map<String, Object>>()) {
          final i = apps.indexWhere((a) => a['app_id'] == e['app_id']);
          if (i >= 0) {
            apps[i] = {...apps[i], 'policy': e['policy']!};
          } else {
            _addApp({'app_id': e['app_id']!, 'policy': e['policy']!});
          }
        }
        revision++;
        _reply(char, req, {'status': StatusCode.ok, 'revision': revision});
        _emit(BoardChar.config, Message(MsgType.configChanged, fields: {'revision': revision}));
      case MsgType.appsForget:
        final ids = (f['app_id'] as List?)?.cast<String>() ?? const <String>[];
        final gone = apps.where((a) => ids.isEmpty || ids.contains(a['app_id'])).toList();
        for (final a in gone) {
          _forgetApp(a);
        }
        _reply(char, req, {'status': StatusCode.ok, 'revision': revision});
      case MsgType.assetList:
        final offset = f['offset'] as int? ?? 0;
        final limit = f['limit'] as int? ?? 16;
        _reply(char, req, {
          'status': StatusCode.ok,
          'total': assets.length,
          'asset': [
            for (final e in assets.entries.skip(offset).take(limit))
              {
                'asset_type': int.parse(e.key.split('/').first),
                'id': e.key.split('/').last,
                'size': e.value.data.length,
                'version': ?e.value.version,
              },
          ],
        });
      case MsgType.xferBegin:
        _xferBegin(char, req);
      case MsgType.xferChunk:
        _xferChunk(char, f);
      case MsgType.xferFinish:
        _xferFinish(char, req);
      case MsgType.xferAbort:
        _xfer = null;
        _reply(char, req, {'status': StatusCode.ok});
      case MsgType.notifPost:
        _notifPost(char, req);
      case MsgType.notifRemove:
        final removed = _notifications.remove(f['key']! as String);
        if (removed != null && removed.shown) shownCount.value--;
        _reply(char, req, {'status': StatusCode.ok});
      case MsgType.notifClear:
        _notifications.clear();
        shownCount.value = 0;
        _reply(char, req, {'status': StatusCode.ok});
      default:
        try {
          _reply(char, req, {'status': StatusCode.unsupported});
        } on ProtocolEncodeException {
          // No response type to answer with: ignore it, as a request the board does not know.
        }
    }
  }

  // --- Config (protocol.md §5) ---

  void _configSet(BoardChar char, Message req) {
    final f = req.fields;
    final entries = (f['entry']! as List).cast<Map<String, Object>>();
    final values = <int, Object>{};
    final keyStatus = <Map<String, Object>>[];
    for (final e in entries) {
      final key = e['key']! as int;
      final raw = e['value']! as Uint8List;
      final status = checkConfigValue(key, raw, variant: variantName);
      if (status == StatusCode.unknownKey) {
        keyStatus.add({'key': key, 'status': status});
        continue;
      }
      if (status != StatusCode.ok) {
        _reply(char, req, {'status': status}); // nothing committed
        return;
      }
      values[key] = decodeConfigValue(configKeySpecs[key]!, raw);
      keyStatus.add({'key': key, 'status': StatusCode.ok});
    }
    final expected = f['expected_revision'] as int?;
    if (expected != null && expected != revision) {
      _reply(char, req, {'status': StatusCode.revisionConflict});
      return;
    }
    _faceOptions(values);
    _commit(char, req, values, keyStatus: keyStatus);
  }

  /// Each face keeps its own option values (protocol.md §5): a write of `ui.clock_face_opts` stores
  /// them for the face in use; selecting another face without writing them loads its stored values.
  final _storedFaceOptions = <String, String>{};

  void _faceOptions(Map<int, Object> values) {
    if (!config.containsKey(ConfigKey.uiClockFaceOpts)) return;
    final newId = values[ConfigKey.uiClockFaceId] as String?;
    final id = newId ?? config[ConfigKey.uiClockFaceId] as String? ?? '';
    if (values[ConfigKey.uiClockFaceOpts] case final String opts) {
      if (id.isNotEmpty) _storedFaceOptions[id] = opts;
    } else if (newId != null && newId != config[ConfigKey.uiClockFaceId]) {
      values[ConfigKey.uiClockFaceOpts] = _storedFaceOptions[newId] ?? '';
    }
  }

  void _commit(
    BoardChar char,
    Message req,
    Map<int, Object> values, {
    List<Map<String, Object>>? keyStatus,
  }) {
    final changed = [
      for (final e in values.entries)
        if (config[e.key] != e.value) e.key,
    ]..sort();
    config.addAll(values);
    if (changed.isNotEmpty) revision++;
    _reply(char, req, {'status': StatusCode.ok, 'revision': revision, 'key_status': ?keyStatus});
    if (changed.isNotEmpty) {
      _emit(
        BoardChar.config,
        Message(MsgType.configChanged, fields: {'revision': revision, 'key': changed}),
      );
    }
  }

  // --- Seen apps (protocol.md §6.2) ---

  /// Adds an app, evicting the least recently seen one without an explicit policy when full.
  void _addApp(Map<String, Object> app) {
    if (apps.length >= Limits.seenAppsMax) {
      final evictable = apps.where((a) => a['policy'] == AppPolicy.default_).toList()
        ..sort((a, b) => (a['last_seen'] as int? ?? 0).compareTo(b['last_seen'] as int? ?? 0));
      if (evictable.isNotEmpty) _forgetApp(evictable.first);
    }
    apps.add(app);
  }

  /// Removes the app and its icon (0.12.0).
  void _forgetApp(Map<String, Object> app) {
    apps.remove(app);
    assets.remove('${AssetType.appIcon}/${appIconId(app['app_id']! as String)}');
  }

  // --- Notifications (protocol.md §6.3) ---

  void _notifPost(BoardChar char, Message req) {
    final f = req.fields;
    final key = f['key']! as String;
    final appId = f['app_id']! as String;
    final appName = f['app_name'] as String?;
    final now = _utcSeconds();
    var app = apps.where((a) => a['app_id'] == appId).firstOrNull;
    final seen = app == null;
    if (app == null) {
      app = {
        'app_id': appId,
        'name': ?appName,
        'policy': AppPolicy.default_,
        'source': NotifSource.android,
        'last_seen': now,
      };
      _addApp(app);
    } else {
      final i = apps.indexOf(app);
      app = apps[i] = {...app, 'last_seen': now, 'name': ?appName ?? app['name']};
    }
    final hiddenBy = _hiddenBy(app['policy']! as int, f);
    final shown = hiddenBy == null;
    final stored = _notifications[key];
    final id = stored?.id ?? _nextNotificationId++;
    if (stored == null) {
      _notifications[key] = _StoredNotification(id, shown);
      if (_notifications.length > Limits.notifHistoryMax) _evictNotification();
    } else {
      stored.shown = shown;
    }
    shownCount.value = _notifications.values.where((n) => n.shown).length;
    lastReceived.value = DemoReceived(
      appName: appName ?? app['name'] as String? ?? appId,
      title: f['title'] as String? ?? '',
      hiddenBy: hiddenBy,
      at: _clock(),
    );
    _reply(char, req, {'status': StatusCode.ok, 'notif_id': id, 'shown': shown});
    if (seen) _emit(BoardChar.config, Message(MsgType.appSeen, fields: {'app': app}));
  }

  /// The oldest hidden notification goes first, else the oldest one.
  void _evictNotification() {
    final hidden = _notifications.entries.where((e) => !e.value.shown).firstOrNull;
    _notifications.remove((hidden ?? _notifications.entries.first).key);
  }

  DemoHiddenReason? _hiddenBy(int appPolicy, Map<String, Object> f) {
    final defaultBlocks = config[ConfigKey.notifDefaultAppPolicy] == DefaultPolicy.block;
    if (appPolicy == AppPolicy.block || (appPolicy == AppPolicy.default_ && defaultBlocks)) {
      return DemoHiddenReason.appPolicy;
    }
    final category = f['category'] as int? ?? Category.other;
    final mask = config[ConfigKey.notifCategoryMask] as int? ?? 0xFFFF;
    if (mask & (1 << category) == 0) return DemoHiddenReason.category;
    final priority = f['priority'] as int? ?? Priority.normal;
    if (priority < (config[ConfigKey.notifMinPriority] as int? ?? Priority.low)) {
      return DemoHiddenReason.priority;
    }
    final silent = (f['flags'] as int? ?? 0) & NotifFlags.silent != 0;
    if (silent && config[ConfigKey.notifShowSilent] != true) return DemoHiddenReason.silent;
    if (_inQuietHours()) return DemoHiddenReason.quietHours;
    return null;
  }

  bool _inQuietHours() {
    if (config[ConfigKey.quietEnabled] != true || !_clockSet) return false;
    final tz = config[ConfigKey.timeTzOffsetMin] as int? ?? 0;
    final local = _clock().toUtc().add(Duration(minutes: tz));
    final now = local.hour * 60 + local.minute;
    final start = config[ConfigKey.quietStartMin]! as int;
    final end = config[ConfigKey.quietEndMin]! as int;
    if (start == end) return false;
    return start < end ? now >= start && now < end : now >= start || now < end;
  }

  // --- Transfer (protocol.md §7): no journal, so every transfer starts at 0 ---

  ({Map<String, Object> begin, Uint8List data, int next, int lastAck})? _xfer;
  static const int _ackWindow = 4096;
  static const int _maxChunk = 512;

  void _xferBegin(BoardChar char, Message req) {
    final f = req.fields;
    final type = f['asset_type'] as int?;
    final size = f['size']! as int;
    final support = Capabilities.parse(capabilities).assetSupport;
    final entry = support.where((s) => s.assetType == type).firstOrNull;
    if (f['kind'] != TransferKind.asset || entry == null) {
      _reply(char, req, {'status': StatusCode.unsupported});
      return;
    }
    if (size > entry.maxSize) {
      _reply(char, req, {'status': StatusCode.tooLarge});
      return;
    }
    _xfer = (begin: f, data: Uint8List(size), next: 0, lastAck: 0);
    _reply(char, req, {
      'status': StatusCode.ok,
      'handle': 1,
      'offset': 0,
      'prefix_crc32': 0,
      'max_chunk': _maxChunk,
      'ack_window': _ackWindow,
    });
  }

  void _xferChunk(BoardChar char, Map<String, Object> f) {
    final x = _xfer;
    if (x == null) return;
    final data = f['data']! as Uint8List;
    final offset = f['offset']! as int;
    void ack(int next, int status) => _emit(
      char,
      Message(MsgType.xferAck, fields: {'handle': 1, 'offset': next, 'status': status}),
    );
    if (offset != x.next || offset + data.length > x.data.length) {
      ack(x.next, StatusCode.badOffset);
      return;
    }
    x.data.setRange(offset, offset + data.length, data);
    final next = offset + data.length;
    final acked = next - x.lastAck >= _ackWindow || next == x.data.length;
    _xfer = (begin: x.begin, data: x.data, next: next, lastAck: acked ? next : x.lastAck);
    if (acked) ack(next, StatusCode.ok);
  }

  void _xferFinish(BoardChar char, Message req) {
    final x = _xfer;
    _xfer = null;
    if (x == null) {
      _reply(char, req, {'status': StatusCode.badOffset});
      return;
    }
    final begin = x.begin;
    var status = StatusCode.ok;
    if (x.next < x.data.length) {
      status = StatusCode.badOffset;
    } else if (crc32(x.data) != begin['crc32']) {
      status = StatusCode.crcMismatch;
    } else if (!listEquals(sha256.convert(x.data).bytes, begin['sha256']! as Uint8List)) {
      status = StatusCode.hashMismatch;
    }
    if (status == StatusCode.ok) {
      assets['${begin['asset_type']}/${begin['id']}'] = (
        data: x.data,
        version: begin['version'] as String?,
      );
    }
    _reply(char, req, {'status': status});
  }
}

/// One connection to a [DemoBoard]; bytes in and out exactly as over GATT.
class _DemoLink implements BoardLink {
  _DemoLink(this._board);

  final DemoBoard _board;
  final _notifications = StreamController<LinkNotification>.broadcast();
  final _closed = Completer<void>();
  final Map<BoardChar, Reassembler> _rx = {};

  @override
  int get mtu => 517;

  @override
  String get description => 'demo';

  @override
  Stream<LinkNotification> get notifications => _notifications.stream;

  @override
  Future<void> get closed => _closed.future;

  @override
  bool get isClosed => _closed.isCompleted;

  @override
  Future<void> close() async {
    if (isClosed) return;
    if (_board._link == this) _board._link = null;
    _closed.complete();
    await _notifications.close();
  }

  @override
  Future<Uint8List> read(BoardChar char) async {
    if (isClosed) throw const LinkClosedException();
    return switch (char) {
      BoardChar.capabilities => _board.capabilities,
      BoardChar.status => encodeMessage(_board.status),
      BoardChar.batteryLevel => Uint8List.fromList([_board.batteryPct]),
      _ => Uint8List(0),
    };
  }

  @override
  Future<void> write(BoardChar char, Uint8List value, {bool withoutResponse = false}) async {
    if (isClosed) throw const LinkClosedException();
    final rx = _rx.putIfAbsent(char, () => Reassembler(char.maxMessage));
    for (final e in rx.add(value)) {
      if (e is ReassembledMessage) {
        final decoded = decodeMessage(e.bytes);
        if (decoded is Decoded) {
          scheduleMicrotask(() {
            if (!isClosed) _board._handle(char, decoded.message);
          });
        }
      }
    }
  }

  Future<void> closeAfterNotifications() async {
    await _notifications.close();
    await close();
  }

  void emit(BoardChar char, Message event) {
    if (isClosed || _notifications.isClosed) return;
    for (final s in splitMessage(encodeMessage(event), maxSegmentForMtu(mtu))) {
      _notifications.add(LinkNotification(char, s));
    }
  }
}
