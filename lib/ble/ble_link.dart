// BLE link and scanner on universal_ble (2.3.0). Bytes only; the protocol is in BoardSession.
import 'dart:async';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import '../protocol/protocol.dart';
import 'board_link.dart';
import 'tcp_link.dart';

/// Default ATT MTU before any exchange (Bluetooth Core spec).
const int _defaultAttMtu = 23;

/// Largest MTU worth asking for: a 512-byte attribute value plus 3 bytes of ATT header,
/// rounded to what Android accepts (517). The board requests the same.
const int _requestedMtu = 517;

/// Complete local name prefix from gatt.json `advertising.scan_response` ("ePager-XXXX"). Boards flashed
/// before contract 0.13.0 advertise "epager-XXXX", so names are matched case-insensitively.
const String boardNamePrefix = 'ePager-';

String _serviceOf(BoardChar char) =>
    char == BoardChar.batteryLevel ? GattUuid.batteryService : GattUuid.service;

/// Characteristics with notify; subscribed after connecting.
const List<BoardChar> _notifyChars = [
  BoardChar.config,
  BoardChar.notification,
  BoardChar.transfer,
  BoardChar.status,
  BoardChar.batteryLevel,
];

class BleLink implements BoardLink {
  BleLink._(this.deviceId, this.mtu);

  /// Connects, discovers services, negotiates the MTU, makes sure the board is bonded and
  /// subscribes to every notifying characteristic.
  ///
  /// Subscribing writes the CCCD of encrypted characteristics, which starts pairing on Android when
  /// the phone is not bonded yet (protocol.md §1).
  /// TODO(hw-verify): H4 passkey dialog order on Android (explicit pair() vs. CCCD-triggered).
  static Future<BleLink> connect(String deviceId) async {
    await UniversalBle.connect(deviceId, timeout: const Duration(seconds: 20));
    BleLink? link;
    try {
      await UniversalBle.discoverServices(deviceId);
      int mtu;
      try {
        mtu = await UniversalBle.requestMtu(deviceId, _requestedMtu);
      } catch (_) {
        mtu = _defaultAttMtu; // not supported on this platform: segment for the minimum
      }
      link = BleLink._(deviceId, mtu);
      await link._start();
      return link;
    } catch (e) {
      link?._shutdown();
      // Asked before our own disconnect, so "disconnected" means the board hung up.
      final pairedPhoneDropped = await _boardDroppedPairedPhone(deviceId);
      await UniversalBle.disconnect(deviceId);
      if (pairedPhoneDropped) throw PairedPhoneDroppedException(e);
      rethrow;
    }
  }

  /// True when the link is gone and the phone is bonded with the board. The firmware drops a bonded
  /// phone right after encryption while pairing mode is open (seen on Android as status 19).
  /// isPaired is null where there is no system pairing API (iOS): never true there.
  static Future<bool> _boardDroppedPairedPhone(String deviceId) async {
    try {
      final state = await UniversalBle.getConnectionState(deviceId);
      if (state != BleConnectionState.disconnected) return false;
      return await UniversalBle.isPaired(deviceId) ?? false;
    } catch (_) {
      return false;
    }
  }

  final String deviceId;

  @override
  final int mtu;

  final _notifications = StreamController<LinkNotification>.broadcast(sync: true);
  final _closed = Completer<void>();
  final List<StreamSubscription<Object>> _subs = [];

  @override
  String get description => deviceId;

  @override
  Stream<LinkNotification> get notifications => _notifications.stream;

  @override
  Future<void> get closed => _closed.future;

  @override
  bool get isClosed => _closed.isCompleted;

  Future<void> _start() async {
    _subs.add(
      UniversalBle.availabilityStream.listen((state) {
        if (state == AvailabilityState.resetting ||
            state == AvailabilityState.unsupported ||
            state == AvailabilityState.unauthorized ||
            state == AvailabilityState.poweredOff) {
          _shutdown();
        }
      }),
    );
    _subs.add(
      UniversalBle.connectionStream(deviceId).listen((connected) {
        if (!connected) _shutdown();
      }),
    );
    if (await UniversalBle.isPaired(deviceId) == false) {
      try {
        // The system passkey prompt can outlast the library's ordinary GATT command timeout.
        await UniversalBle.pair(deviceId, timeout: const Duration(minutes: 1));
      } catch (e) {
        throw PairingFailedException(e);
      }
    }
    for (final char in _notifyChars) {
      _subs.add(
        UniversalBle.characteristicValueStream(deviceId, char.uuid).listen((value) {
          if (!isClosed) _notifications.add(LinkNotification(char, value));
        }),
      );
      await UniversalBle.subscribeNotifications(deviceId, _serviceOf(char), char.uuid);
    }
  }

  @override
  Future<Uint8List> read(BoardChar char) async {
    if (isClosed) throw const LinkClosedException();
    return UniversalBle.read(deviceId, _serviceOf(char), char.uuid);
  }

  @override
  Future<void> write(BoardChar char, Uint8List value, {bool withoutResponse = false}) async {
    if (isClosed) throw const LinkClosedException();
    await UniversalBle.write(
      deviceId,
      _serviceOf(char),
      char.uuid,
      value,
      withoutResponse: withoutResponse,
    );
  }

  @override
  Future<void> close() async {
    if (isClosed) return;
    await UniversalBle.disconnect(deviceId);
    _shutdown();
  }

  void _shutdown() {
    if (_closed.isCompleted) return;
    _closed.complete();
    for (final s in _subs) {
      s.cancel();
    }
    _notifications.close();
  }
}

class DiscoveredBoard {
  const DiscoveredBoard({required this.endpoint, required this.name, this.rssi});

  final BoardEndpoint endpoint;
  final String name;
  final int? rssi;
}

/// Finds boards nearby; replaced by fakes in tests.
abstract interface class BoardScanner {
  /// Asks for the platform's Bluetooth permissions; false when denied.
  Future<bool> ensurePermissions();

  /// Results until [stop]; the same board may be reported more than once.
  Stream<DiscoveredBoard> start();

  Future<void> stop();

  /// Removes the bond with a BLE board (forget).
  Future<void> unpair(BoardEndpoint endpoint);
}

class BleScanner implements BoardScanner {
  @override
  Future<bool> ensurePermissions() async {
    try {
      await UniversalBle.requestPermissions();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Filters on the ePager service UUID (scan response) or the name prefix (protocol.md §1).
  /// TODO(hw-verify): H7 service UUID filter matching the scan response on Android.
  @override
  Stream<DiscoveredBoard> start() {
    final results = UniversalBle.scanStream
        .where((d) => d.services.contains(GattUuid.service) || _hasBoardName(d))
        .map(
          (d) => DiscoveredBoard(
            endpoint: BleEndpoint(d.deviceId),
            name: d.name ?? d.deviceId,
            rssi: d.rssi,
          ),
        );
    UniversalBle.startScan(
      scanFilter: ScanFilter(
        withServices: [GattUuid.service],
        withNamePrefix: [boardNamePrefix, boardNamePrefix.toLowerCase()],
      ),
      // The board uses legacy (BLE 4.x) advertising.
      platformConfig: PlatformConfig(android: AndroidOptions(legacy: true)),
    );
    return results;
  }

  bool _hasBoardName(BleDevice d) =>
      d.name?.toLowerCase().startsWith(boardNamePrefix.toLowerCase()) ?? false;

  @override
  Future<void> stop() => UniversalBle.stopScan();

  @override
  Future<void> unpair(BoardEndpoint endpoint) async {
    if (endpoint is BleEndpoint) await UniversalBle.unpair(endpoint.deviceId);
  }
}

/// Opens BLE links, demo boards through [demo], and, in debug builds, TCP links to the fake board.
class DefaultLinkConnector implements LinkConnector, ReconnectSignalSource {
  const DefaultLinkConnector({required this.allowTcp, this.demo});

  final bool allowTcp;

  /// Opens a link to a simulated board; null = demo boards are not offered.
  final Future<BoardLink> Function(DemoEndpoint endpoint)? demo;

  @override
  Stream<void> get reconnectSignals => UniversalBle.availabilityStream
      .where((state) => state == AvailabilityState.poweredOn)
      .map<void>((_) {});

  @override
  Future<BoardLink> connect(BoardEndpoint endpoint) => switch (endpoint) {
    BleEndpoint(:final deviceId) => BleLink.connect(deviceId),
    TcpEndpoint(:final host, :final port) when allowTcp => TcpLink.connect(host, port),
    TcpEndpoint() => Future.error(UnsupportedError('TCP links are for debug builds only')),
    final DemoEndpoint d when demo != null => demo!(d),
    DemoEndpoint() => Future.error(UnsupportedError('no demo boards in this connector')),
  };
}

/// Default fake-board address: the Android emulator reaches the host's loopback as 10.0.2.2.
const TcpEndpoint defaultFakeBoardEndpoint = TcpEndpoint('10.0.2.2', TcpTransport.defaultPort);
