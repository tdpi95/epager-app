// Bytes-only connection to one board. BLE in the app, TCP to the fake board (protocol.md §10).
// No protocol here: values are exactly what the GATT characteristic carries (segments included).
import 'dart:typed_data';

import '../protocol/protocol.dart';

class LinkNotification {
  const LinkNotification(this.char, this.value);

  final BoardChar char;
  final Uint8List value;
}

/// The link went away (either side), or an operation was attempted on a closed link.
class LinkClosedException implements Exception {
  const LinkClosedException([this.reason = 'link closed']);

  final String reason;

  @override
  String toString() => 'LinkClosedException: $reason';
}

/// The board ended the connection while it was being set up, and this phone is already bonded
/// with it. Usually the board is in pairing mode: it then turns away phones it already knows, so a
/// new phone can take the only connection.
class PairedPhoneDroppedException implements Exception {
  const PairedPhoneDroppedException(this.cause);

  /// The platform error the setup failed with.
  final Object cause;

  @override
  String toString() => 'PairedPhoneDroppedException: $cause';
}

/// Pairing with the board did not finish: the person cancelled or mistyped the passkey, the board
/// was not in pairing mode, or the link dropped while pairing. Automatic reconnects stop after it,
/// because each attempt would ask the person to pair again.
class PairingFailedException implements Exception {
  const PairingFailedException(this.cause);

  /// The platform error pairing failed with.
  final Object cause;

  @override
  String toString() => 'PairingFailedException: $cause';
}

abstract interface class BoardLink {
  /// ATT MTU in effect. Segments are at most `maxSegmentForMtu(mtu)` bytes.
  int get mtu;

  /// Short description for the UI and logs (address or host:port), never notification content.
  String get description;

  Future<Uint8List> read(BoardChar char);

  Future<void> write(BoardChar char, Uint8List value, {bool withoutResponse = false});

  /// Notifications of every characteristic, in arrival order. Broadcast stream.
  Stream<LinkNotification> get notifications;

  /// Completes when the link is closed, by either side.
  Future<void> get closed;

  bool get isClosed;

  Future<void> close();
}

/// Where a board can be reached; persisted for known boards.
sealed class BoardEndpoint {
  const BoardEndpoint();

  /// Stable key for persistence and equality.
  String get key;

  Map<String, Object> toJson();

  static BoardEndpoint? fromJson(Map<String, Object?> json) => switch (json['kind']) {
    'ble' => BleEndpoint(json['id']! as String),
    'tcp' => TcpEndpoint(json['host']! as String, json['port']! as int),
    'demo' => DemoEndpoint(json['variant']! as int),
    _ => null,
  };

  @override
  bool operator ==(Object other) => other is BoardEndpoint && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

class BleEndpoint extends BoardEndpoint {
  const BleEndpoint(this.deviceId);

  /// Platform device id (Android: the MAC address).
  final String deviceId;

  @override
  String get key => 'ble:$deviceId';

  @override
  Map<String, Object> toJson() => {'kind': 'ble', 'id': deviceId};
}

/// The fake board's development transport; debug builds only.
class TcpEndpoint extends BoardEndpoint {
  const TcpEndpoint(this.host, this.port);

  final String host;
  final int port;

  @override
  String get key => 'tcp:$host:$port';

  @override
  Map<String, Object> toJson() => {'kind': 'tcp', 'host': host, 'port': port};
}

/// A simulated board inside the app (lib/features/demo): no radio, no address, never saved as a
/// known board.
class DemoEndpoint extends BoardEndpoint {
  const DemoEndpoint(this.variant);

  /// Registry `variant` value ([Variant.paper] or [Variant.lcd]).
  final int variant;

  @override
  String get key => 'demo:$variant';

  @override
  Map<String, Object> toJson() => {'kind': 'demo', 'variant': variant};
}

/// Opens links; replaced by fakes in tests.
abstract interface class LinkConnector {
  Future<BoardLink> connect(BoardEndpoint endpoint);
}

/// Optional signal from a connector that its transport became available again.
///
/// Controllers use this to retry immediately instead of waiting for their reconnect timer. The
/// signal does not imply that the board itself is reachable.
abstract interface class ReconnectSignalSource {
  Stream<void> get reconnectSignals;
}
