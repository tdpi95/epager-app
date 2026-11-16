import 'package:epager_app/features/devices/quiet_hours.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

/// Config of a board in UTC (tz offset 0) with quiet hours [start]..[end] (minutes).
Map<int, Object> quiet(int start, int end, {bool enabled = true, bool? radioOff = true}) => {
  ConfigKey.quietEnabled: enabled,
  ConfigKey.quietStartMin: start,
  ConfigKey.quietEndMin: end,
  ConfigKey.timeTzOffsetMin: 0,
  ConfigKey.quietRadioOff: ?radioOff,
};

DateTime utc(int h, int m) => DateTime.utc(2026, 11, 16, h, m);

void main() {
  test('window over midnight: [start, end)', () {
    final c = quiet(22 * 60, 7 * 60);
    expect(inQuietHours(c, utc(21, 59)), isFalse);
    expect(inQuietHours(c, utc(22, 0)), isTrue);
    expect(inQuietHours(c, utc(3, 0)), isTrue);
    expect(inQuietHours(c, utc(6, 59)), isTrue);
    expect(inQuietHours(c, utc(7, 0)), isFalse);
  });

  test('window within a day', () {
    final c = quiet(13 * 60, 14 * 60);
    expect(inQuietHours(c, utc(12, 59)), isFalse);
    expect(inQuietHours(c, utc(13, 30)), isTrue);
    expect(inQuietHours(c, utc(14, 0)), isFalse);
  });

  test('off, or an empty window (start == end), never applies', () {
    expect(inQuietHours(quiet(0, 600, enabled: false), utc(1, 0)), isFalse);
    expect(inQuietHours(quiet(600, 600), utc(10, 0)), isFalse);
    expect(inQuietHours(const {}, utc(10, 0)), isFalse);
  });

  test('uses the board time zone (UTC + time.tz_offset_min)', () {
    final c = {...quiet(22 * 60, 7 * 60), ConfigKey.timeTzOffsetMin: 7 * 60};
    expect(inQuietHours(c, utc(15, 30)), isTrue, reason: '22:30 at UTC+7');
    expect(inQuietHours(c, utc(14, 30)), isFalse, reason: '21:30 at UTC+7');
  });

  test('Bluetooth is off only with quiet.radio_off (a board before 0.17.0 keeps the link)', () {
    expect(radioOffForQuietHours(quiet(0, 600), utc(1, 0)), isTrue);
    expect(radioOffForQuietHours(quiet(0, 600, radioOff: false), utc(1, 0)), isFalse);
    expect(radioOffForQuietHours(quiet(0, 600, radioOff: null), utc(1, 0)), isFalse);
    expect(radioOffForQuietHours(quiet(0, 600), utc(11, 0)), isFalse);
  });
}
