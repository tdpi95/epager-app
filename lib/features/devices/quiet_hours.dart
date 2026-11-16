// Quiet hours as the board applies them (protocol.md §5, §6.3), so the app can tell a link that is
// off on purpose (`quiet.radio_off`, since 0.17.0) from a failure.
import '../../protocol/protocol.dart';

/// Whether the board's quiet-hours window holds at [now], from its config [values]. The board's
/// local time is UTC + `time.tz_offset_min` (which TIME_SYNC sets from this phone).
bool inQuietHours(Map<int, Object> values, DateTime now) {
  if (values[ConfigKey.quietEnabled] != true) return false;
  final start = values[ConfigKey.quietStartMin];
  final end = values[ConfigKey.quietEndMin];
  if (start is! int || end is! int || start == end) return false; // start == end: empty window
  final tz = values[ConfigKey.timeTzOffsetMin];
  final local = now.toUtc().add(Duration(minutes: tz is int ? tz : now.timeZoneOffset.inMinutes));
  final m = local.hour * 60 + local.minute;
  return start < end ? m >= start && m < end : m >= start || m < end; // end < start: over midnight
}

/// The board switches Bluetooth off now for quiet hours: no link and no advertising until the
/// window ends or a key wakes it. A board without `quiet.radio_off` (before 0.17.0) keeps the link.
bool radioOffForQuietHours(Map<int, Object> values, DateTime now) =>
    values[ConfigKey.quietRadioOff] == true && inQuietHours(values, now);
