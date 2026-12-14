import 'dart:async';

import 'package:epager_app/ble/ble_link.dart';
import 'package:epager_app/ble/board_link.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_ble/universal_ble.dart';

const _id = 'AA:BB:CC:DD:EE:FF';

/// What the board does when the phone writes the first CCCD.
enum _OnSubscribe { ok, hangUp, gattError }

/// universal_ble platform double: just enough of Android for [BleLink.connect].
class _FakeBle extends UniversalBlePlatform {
  _FakeBle({required this.paired, required this.onSubscribe, this.pairingResult});

  bool paired;
  final _OnSubscribe onSubscribe;
  final Future<bool>? pairingResult;
  int pairingRequests = 0;
  int subscriptions = 0;
  bool connected = false;

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) async {
    connected = true;
    updateConnection(deviceId, true);
  }

  @override
  Future<void> disconnect(String deviceId) async {
    connected = false;
    updateConnection(deviceId, false);
  }

  @override
  Future<List<BleService>> discoverServices(String deviceId, bool withDescriptors) async => [];

  @override
  Future<int> requestMtu(String deviceId, int expectedMtu) async => expectedMtu;

  @override
  Future<bool> isPaired(String deviceId) async => paired;

  @override
  Future<bool> pair(String deviceId) async {
    pairingRequests++;
    return paired = await pairingResult ?? true;
  }

  @override
  Future<BleConnectionState> getConnectionState(String deviceId) async =>
      connected ? BleConnectionState.connected : BleConnectionState.disconnected;

  @override
  Future<void> setNotifiable(
    String deviceId,
    String service,
    String characteristic,
    BleInputProperty bleInputProperty,
  ) async {
    subscriptions++;
    switch (onSubscribe) {
      case _OnSubscribe.ok:
        return;
      case _OnSubscribe.hangUp: // status 19: the board terminated the link
        connected = false;
        updateConnection(deviceId, false);
        throw PlatformException(code: 'deviceDisconnected', message: 'status 19');
      case _OnSubscribe.gattError:
        throw PlatformException(code: 'writeFailed');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<Object?> connectError(_FakeBle ble) async {
    UniversalBle.setInstance(ble);
    try {
      final link = await BleLink.connect(_id);
      await link.close();
      return null;
    } catch (e) {
      return e;
    }
  }

  test('connects and subscribes when the board accepts the phone', () async {
    expect(await connectError(_FakeBle(paired: true, onSubscribe: _OnSubscribe.ok)), isNull);
  });

  testWidgets('waits for passkey entry past the ordinary BLE timeout', (tester) async {
    final pairing = Completer<bool>();
    final ble = _FakeBle(
      paired: false,
      onSubscribe: _OnSubscribe.ok,
      pairingResult: pairing.future,
    );
    final result = connectError(ble);
    await tester.pump();
    expect(ble.pairingRequests, 1);

    await tester.pump(const Duration(seconds: 15));
    expect(ble.connected, isTrue);
    expect(ble.subscriptions, 0);

    pairing.complete(true);
    await tester.pump();
    expect(await result, isNull);
    expect(ble.subscriptions, greaterThan(0));
  });

  test('a rejected pairing still fails and disconnects', () async {
    final ble = _FakeBle(
      paired: false,
      onSubscribe: _OnSubscribe.ok,
      pairingResult: Future.value(false),
    );
    final error = await connectError(ble);
    expect(error, isA<PairingFailedException>());
    expect((error! as PairingFailedException).cause, isA<PairingException>());
    expect(ble.connected, isFalse);
    expect(ble.subscriptions, 0);
  });

  test('a paired phone the board hangs up on: PairedPhoneDroppedException', () async {
    final ble = _FakeBle(paired: true, onSubscribe: _OnSubscribe.hangUp);
    expect(await connectError(ble), isA<PairedPhoneDroppedException>());
    expect(ble.connected, isFalse);
  });

  test('a failure on a link that is still up keeps the platform error', () async {
    final ble = _FakeBle(paired: true, onSubscribe: _OnSubscribe.gattError);
    final error = await connectError(ble);
    expect(error, isNotNull);
    expect(error, isNot(isA<PairedPhoneDroppedException>()));
    expect(ble.connected, isFalse, reason: 'the failed setup still disconnects');
  });
}
