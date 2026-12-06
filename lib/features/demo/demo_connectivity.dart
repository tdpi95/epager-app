import 'dart:convert';

import '../../protocol/protocol.dart';

/// In-memory saved SSIDs and bonds for the demo and widget-test boards.
class DemoConnectivity {
  DemoConnectivity({Map<int, String?> otherPhones = const {}})
    : _phones = {1: null, ...otherPhones};

  static const _thisPhoneId = 1;
  final Map<int, String?> _phones;
  final List<String> _ssids = [];

  int get bondedCount => _phones.length;

  void pairThisPhone() => _phones.putIfAbsent(_thisPhoneId, () => null);

  Map<String, Object> get wifiStatus => {
    'wifi_state': _ssids.isEmpty ? WifiState.unconfigured : WifiState.idle,
    if (_ssids.isNotEmpty) 'wifi_ssid': _ssids.first,
  };

  Map<String, Object> wifiList() => {
    'status': StatusCode.ok,
    'ssid': [..._ssids],
  };

  int wifiSet(Map<String, Object> fields) {
    final ssid = fields['ssid'] as String?;
    if (fields['forget'] == true) {
      if (ssid == null) {
        _ssids.clear();
      } else {
        _ssids.remove(ssid);
      }
      return StatusCode.ok;
    }
    if (ssid == null) return StatusCode.missingField;
    final length = utf8.encode(fields['password'] as String? ?? '').length;
    if (length > 0 && length < 8) return StatusCode.outOfRange;
    _ssids.remove(ssid);
    _ssids.insert(0, ssid);
    if (_ssids.length > 3) _ssids.removeLast();
    return StatusCode.ok;
  }

  Map<String, Object> bondsList() => {
    'status': StatusCode.ok,
    'bond': [
      for (final MapEntry(:key, :value) in _phones.entries)
        {'id': key, 'name': ?value, if (key == _thisPhoneId) 'this_phone': true},
    ],
  };

  int bondSetName(String name) {
    if (!_phones.containsKey(_thisPhoneId)) return StatusCode.notFound;
    _phones[_thisPhoneId] = name.isEmpty ? null : name;
    return StatusCode.ok;
  }

  ({int status, bool disconnect}) bondForget(int id) {
    if (!_phones.containsKey(id)) return (status: StatusCode.notFound, disconnect: false);
    _phones.remove(id);
    return (status: StatusCode.ok, disconnect: id == _thisPhoneId);
  }
}
