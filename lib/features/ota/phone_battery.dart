// The phone's battery, for the OTA gate: a phone that dies mid-transfer leaves the board waiting.
import 'package:battery_plus/battery_plus.dart';

class PhoneBatteryReading {
  const PhoneBatteryReading({this.level, this.charging = false});

  /// 0-100, null when the phone does not say.
  final int? level;

  /// On external power (charging, full, or plugged in but not charging).
  final bool charging;
}

abstract interface class PhoneBattery {
  Future<PhoneBatteryReading> read();
}

/// Below this, and not charging, the app does not start an update (an app policy, not the board's
/// threshold; the board checks its own battery at XFER_BEGIN and XFER_FINISH).
const phoneBatteryMinimumPct = 20;

extension PhoneBatteryGate on PhoneBatteryReading {
  bool get okForUpdate => charging || level == null || level! >= phoneBatteryMinimumPct;
}

class PluginPhoneBattery implements PhoneBattery {
  PluginPhoneBattery([Battery? battery]) : _battery = battery ?? Battery();

  final Battery _battery;

  @override
  Future<PhoneBatteryReading> read() async {
    try {
      final level = await _battery.batteryLevel;
      final state = await _battery.batteryState;
      return PhoneBatteryReading(
        level: level >= 0 && level <= 100 ? level : null,
        charging:
            state == BatteryState.charging ||
            state == BatteryState.full ||
            state == BatteryState.connectedNotCharging,
      );
    } on Exception {
      return const PhoneBatteryReading(); // unknown: the board's own check still applies
    }
  }
}
