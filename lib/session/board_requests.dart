// Typed requests on a BoardSession: config, time, seen apps, assets (protocol.md §5, §7.5).
import 'dart:typed_data';

import '../protocol/protocol.dart';
import 'board_session.dart';

class ConfigSnapshot {
  const ConfigSnapshot({required this.revision, required this.values, required this.unknownKeys});

  final int revision;

  /// Typed values (`int`, `bool`, `String`) of the keys this app knows, in the board's order.
  final Map<int, Object> values;

  /// Keys the board returned that this app's registry does not know (ignored, protocol.md §9).
  final List<int> unknownKeys;
}

class ConfigSetResult {
  const ConfigSetResult({required this.status, this.revision, this.keyStatus = const {}});

  final int status;
  final int? revision;

  /// Per-key status in wire order (OK, or UNKNOWN_KEY for keys the board does not have).
  final Map<int, int> keyStatus;

  bool get ok => status == StatusCode.ok;
}

class AppEntry {
  AppEntry.fromFields(Map<String, Object> f)
    : appId = f['app_id']! as String,
      name = f['name'] as String?,
      policy = enumSpecs['app_policy']!.resolve(f['policy']! as int),
      source = f['source'] as int?,
      lastSeen = f['last_seen'] as int?;

  final String appId;
  final String? name;

  /// An [AppPolicy] value (unknown values resolved to `default`).
  final int policy;
  final int? source;
  final int? lastSeen;
}

class AssetEntry {
  AssetEntry.fromFields(Map<String, Object> f)
    : assetType = f['asset_type']! as int,
      id = f['id']! as String,
      size = f['size']! as int,
      version = f['version'] as String?;

  final int assetType;
  final String id;
  final int size;
  final String? version;
}

class BondEntry {
  BondEntry.fromFields(Map<String, Object> fields)
    : id = fields['id']! as int,
      name = fields['name'] as String?,
      thisPhone = fields['this_phone'] as bool? ?? false;

  final int id;
  final String? name;
  final bool thisPhone;
}

class StorageInfo {
  const StorageInfo({required this.total, required this.free, required this.assetCount});

  final int total;
  final int free;
  final int assetCount;
}

class NotificationPostResult {
  const NotificationPostResult({required this.notifId, required this.shown});

  final int? notifId;
  final bool shown;
}

List<Map<String, Object>> _structs(Object? repeated) => [
  for (final e in (repeated as List? ?? const [])) (e as Map).cast<String, Object>(),
];

extension BoardRequests on BoardSession {
  /// Adds or updates one Android notification. Callers must already have applied the contract's
  /// UTF-8 field limits; the forwarding pipeline is the normal entry point.
  Future<NotificationPostResult> notificationPost(Map<String, Object> fields) async {
    final rsp = await requestOk(MsgType.notifPost, fields);
    return NotificationPostResult(
      notifId: rsp.fields['notif_id'] as int?,
      shown: rsp.fields['shown'] as bool? ?? false,
    );
  }

  /// Removes one Android notification. NOT_FOUND is harmless: the board may have evicted it or the
  /// user may already have dismissed it on the board.
  Future<void> notificationRemove(String key) async {
    final rsp = await request(MsgType.notifRemove, {'key': key});
    final status = rsp.status ?? StatusCode.ok;
    if (status != StatusCode.ok && status != StatusCode.notFound) {
      throw BoardStatusException(status, rsp.name);
    }
  }

  Future<void> notificationClear() => requestOk(MsgType.notifClear).then((_) {});

  /// CONFIG_GET of [keys] (none = all keys of the board's variant).
  Future<ConfigSnapshot> configGet([List<int> keys = const []]) async {
    final rsp = await requestOk(MsgType.configGet, {if (keys.isNotEmpty) 'key': keys});
    final values = <int, Object>{};
    final unknown = <int>[];
    for (final e in _structs(rsp.fields['entry'])) {
      final key = e['key']! as int;
      final spec = configKeySpecs[key];
      if (spec == null) {
        unknown.add(key);
        continue;
      }
      try {
        values[key] = decodeConfigValue(spec, e['value']! as Uint8List);
      } on FormatException {
        unknown.add(key); // a value this app cannot read is treated like an unknown key
      }
    }
    return ConfigSnapshot(
      revision: rsp.fields['revision'] as int? ?? 0,
      values: values,
      unknownKeys: unknown,
    );
  }

  /// CONFIG_SET of typed values; encoding errors throw before anything is sent.
  Future<ConfigSetResult> configSet(Map<int, Object> values, {int? expectedRevision}) {
    final raw = <int, Uint8List>{
      for (final MapEntry(:key, :value) in values.entries)
        key: encodeConfigValue(configKeySpecs[key]!, value),
    };
    return configSetRaw(raw, expectedRevision: expectedRevision);
  }

  /// CONFIG_SET of encoded values (also for keys this app does not know).
  Future<ConfigSetResult> configSetRaw(Map<int, Uint8List> values, {int? expectedRevision}) async {
    final rsp = await request(MsgType.configSet, {
      'expected_revision': ?expectedRevision,
      'entry': [
        for (final MapEntry(:key, :value) in values.entries) {'key': key, 'value': value},
      ],
    });
    return ConfigSetResult(
      status: rsp.status!,
      revision: rsp.fields['revision'] as int?,
      keyStatus: {
        for (final k in _structs(rsp.fields['key_status'])) k['key']! as int: k['status']! as int,
      },
    );
  }

  /// CONFIG_RESET; returns the new revision.
  Future<int> configReset() async {
    final rsp = await requestOk(MsgType.configReset);
    return rsp.fields['revision'] as int? ?? 0;
  }

  /// TIME_SYNC with the phone's clock and time zone (also sets `time.tz_offset_min`).
  Future<void> timeSync(DateTime now) async {
    final spec = messageSpecs[MsgType.timeSync]!.fieldByName('tz_offset_min')!;
    final offset = now.timeZoneOffset.inMinutes.clamp(spec.min!, spec.max!);
    await requestOk(MsgType.timeSync, {
      'utc_s': now.toUtc().millisecondsSinceEpoch ~/ 1000,
      'tz_offset_min': offset,
    });
  }

  /// Adds or updates a saved Wi-Fi profile. The board keeps at most three profiles and uses LRU
  /// eviction; an absent or empty [password] selects an open network.
  Future<void> wifiSave(String ssid, {String? password}) =>
      requestOk(MsgType.wifiSet, {'ssid': ssid, 'password': ?password}).then((_) {});

  /// Removes a saved Wi-Fi profile, or every profile when [ssid] is omitted.
  Future<void> wifiForget([String? ssid]) =>
      requestOk(MsgType.wifiSet, {'forget': true, 'ssid': ?ssid}).then((_) {});

  /// Saved SSIDs in most-recently-used order.
  Future<List<String>> wifiList() async {
    final rsp = await requestOk(MsgType.wifiList);
    return (rsp.fields['ssid'] as List? ?? const []).cast<String>();
  }

  Future<List<BondEntry>> bondsList() async {
    final rsp = await requestOk(MsgType.bondsList);
    return _structs(rsp.fields['bond']).map(BondEntry.fromFields).toList();
  }

  Future<void> bondForget(int id) => requestOk(MsgType.bondForget, {'id': id}).then((_) {});

  Future<void> bondSetName(String name) =>
      requestOk(MsgType.bondSetName, {'name': name}).then((_) {});

  /// Every seen app, following the paging rule of protocol.md §5.
  Future<List<AppEntry>> appsList() async {
    final apps = <AppEntry>[];
    while (true) {
      final rsp = await requestOk(MsgType.appsList, {'offset': apps.length});
      final page = _structs(rsp.fields['app']).map(AppEntry.fromFields).toList();
      apps.addAll(page);
      final total = rsp.fields['total'] as int? ?? apps.length;
      if (page.isEmpty || apps.length >= total) return apps;
    }
  }

  /// APPS_SET_POLICY; returns the new revision.
  Future<int?> appsSetPolicy(Map<String, int> policies) async {
    final rsp = await requestOk(MsgType.appsSetPolicy, {
      'entry': [
        for (final MapEntry(:key, :value) in policies.entries) {'app_id': key, 'policy': value},
      ],
    });
    return rsp.fields['revision'] as int?;
  }

  /// APPS_FORGET of [appIds] (empty = every app); returns the new revision.
  Future<int?> appsForget([List<String> appIds = const []]) async {
    final rsp = await requestOk(MsgType.appsForget, {if (appIds.isNotEmpty) 'app_id': appIds});
    return rsp.fields['revision'] as int?;
  }

  Future<StorageInfo> storageInfo() async {
    final rsp = await requestOk(MsgType.storageInfo);
    return StorageInfo(
      total: rsp.fields['total'] as int? ?? 0,
      free: rsp.fields['free'] as int? ?? 0,
      assetCount: rsp.fields['asset_count'] as int? ?? 0,
    );
  }

  /// Every installed asset, paged like [appsList].
  Future<List<AssetEntry>> assetList() async {
    final assets = <AssetEntry>[];
    while (true) {
      final rsp = await requestOk(MsgType.assetList, {'offset': assets.length});
      final page = _structs(rsp.fields['asset']).map(AssetEntry.fromFields).toList();
      assets.addAll(page);
      final total = rsp.fields['total'] as int? ?? assets.length;
      if (page.isEmpty || assets.length >= total) return assets;
    }
  }
}
