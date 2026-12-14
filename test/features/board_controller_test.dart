import 'dart:async';

import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/devices/board_controller.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/memory_board.dart';

const _endpoint = TcpEndpoint('memory', 1);

MemoryBoard _board({List<Map<String, Object>>? apps}) => MemoryBoard(
  capabilities: capabilitiesValue(),
  config: defaultConfig('paper'),
  apps: apps,
  revision: 5,
);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  test('connect: time sync first, then config, status and apps', () async {
    final board = _board(
      apps: [
        {'app_id': 'com.example.chat', 'name': 'Chat', 'policy': AppPolicy.default_},
      ],
    );
    final c = BoardController(
      endpoint: _endpoint,
      connector: MemoryConnector(board),
      clock: () => DateTime.utc(2026, 10, 12),
    );
    await c.connect();
    expect(c.phase, ConnectionPhase.connected);
    expect(board.received.take(3), [MsgType.timeSync, MsgType.configGet, MsgType.appsList]);
    expect(c.revision, 5);
    expect(c.config[ConfigKey.uiClock24h], isTrue);
    expect(c.battery, 80);
    expect(c.status!.notifCount, 3);
    expect(c.apps!.single.appId, 'com.example.chat');
    expect(c.canWrite, isTrue);
    c.dispose();
  });

  test('setConfig sends expected_revision and applies the result', () async {
    final board = _board();
    final c = BoardController(endpoint: _endpoint, connector: MemoryConnector(board));
    await c.connect();
    expect(await c.setConfig(ConfigKey.uiClock24h, false), WriteOutcome.ok);
    expect(c.config[ConfigKey.uiClock24h], isFalse);
    expect(c.revision, 6);
    expect(board.config[ConfigKey.uiClock24h], isFalse);
    c.dispose();
  });

  test('revision conflict: nothing applied, config reloaded', () async {
    final board = _board();
    final c = BoardController(endpoint: _endpoint, connector: MemoryConnector(board));
    await c.connect();
    board.conflictNext = true;
    expect(await c.setConfig(ConfigKey.uiClock24h, false), WriteOutcome.conflict);
    expect(c.lastWriteStatus, StatusCode.revisionConflict);
    expect(c.revision, 6, reason: 'reloaded from the board');
    expect(c.config[ConfigKey.uiClock24h], isTrue);
    expect(await c.setConfig(ConfigKey.uiClock24h, false), WriteOutcome.ok);
    c.dispose();
  });

  test('a value the board would refuse is not sent', () async {
    final board = _board();
    final c = BoardController(endpoint: _endpoint, connector: MemoryConnector(board));
    await c.connect();
    final before = board.received.length;
    expect(await c.setConfig(ConfigKey.quietStartMin, 1440), WriteOutcome.failed);
    expect(c.lastWriteStatus, StatusCode.outOfRange);
    expect(board.received.length, before);
    c.dispose();
  });

  test('CONFIG_CHANGED from another source refreshes the changed keys', () async {
    final board = _board();
    final c = BoardController(endpoint: _endpoint, connector: MemoryConnector(board));
    await c.connect();
    board.config[ConfigKey.uiLanguage] = Language.vi;
    board.revision = 9;
    board.emit(
      BoardChar.config,
      Message(
        MsgType.configChanged,
        fields: {
          'revision': 9,
          'key': [ConfigKey.uiLanguage],
        },
      ),
    );
    await _settle();
    expect(c.config[ConfigKey.uiLanguage], Language.vi);
    expect(c.revision, 9);
    c.dispose();
  });

  test('APP_SEEN adds the app; a policy change event reloads the list', () async {
    final board = _board();
    final c = BoardController(endpoint: _endpoint, connector: MemoryConnector(board));
    await c.connect();
    final app = {'app_id': 'com.example.mail', 'name': 'Mail', 'policy': AppPolicy.default_};
    board.apps.add(app);
    board.emit(BoardChar.config, Message(MsgType.appSeen, fields: {'app': app}));
    await _settle();
    expect(c.apps!.map((a) => a.appId), ['com.example.mail']);

    expect(await c.setAppPolicy('com.example.mail', AppPolicy.block), WriteOutcome.ok);
    expect(c.apps!.single.policy, AppPolicy.block);
    expect(await c.forgetApps(['com.example.mail']), WriteOutcome.ok);
    expect(c.apps, isEmpty);
    c.dispose();
  });

  test('DEVICE_STATUS and Battery Level events update the status', () async {
    final board = _board();
    final c = BoardController(endpoint: _endpoint, connector: MemoryConnector(board));
    await c.connect();
    board.emit(
      BoardChar.status,
      Message(MsgType.deviceStatus, fields: {'battery_pct': 15, 'pairing_mode': true}),
    );
    await _settle();
    expect(c.status!.pairingMode, isTrue);
    c.dispose();
  });

  test('an unexpected disconnect reconnects (hook runs again); disconnect() stops it', () async {
    var board = _board();
    final connector = MemoryConnector(board);
    final c = BoardController(
      endpoint: _endpoint,
      connector: connector,
      reconnectDelays: const [Duration(milliseconds: 20)],
    );
    await c.connect();
    connector.board = board = _board();
    await c.session!.link.close();
    await _settle();
    expect(c.phase, ConnectionPhase.disconnected);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(c.phase, ConnectionPhase.connected);
    expect(board.received.first, MsgType.timeSync);

    await c.disconnect();
    expect(c.phase, ConnectionPhase.disconnected);
    connector.board = _board();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(c.phase, ConnectionPhase.disconnected);
    c.dispose();
  });

  test('a failed pairing waits for Reconnect: a retry would ask to pair again', () async {
    final connector = _PairingFailsConnector();
    final c = BoardController(
      endpoint: _endpoint,
      connector: connector,
      reconnectDelays: const [Duration(milliseconds: 10)],
    );
    await c.connect();
    expect(c.phase, ConnectionPhase.failed);
    expect(c.lastError, isA<PairingFailedException>());
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(connector.attempts, 1);
    await c.connect();
    expect(connector.attempts, 2);
    c.dispose();
  });

  test('a failed connection reports the error and retries', () async {
    final c = BoardController(
      endpoint: _endpoint,
      connector: _FailingConnector(),
      reconnectDelays: const [Duration(milliseconds: 10)],
    );
    await c.connect();
    expect(c.phase, ConnectionPhase.failed);
    expect(c.lastError, isA<LinkClosedException>());
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect((c.connector as _FailingConnector).attempts, greaterThan(1));
    c.dispose();
  });

  test('Bluetooth available signal reconnects immediately but not after disconnect()', () async {
    var board = _board();
    final connector = _SignalConnector(board);
    final c = BoardController(
      endpoint: const BleEndpoint('test-device'),
      connector: connector,
      reconnectDelays: const [Duration(hours: 1)],
    );
    await c.connect();
    expect(connector.attempts, 1);

    connector.board = board = _board();
    await c.session!.link.close();
    await _settle();
    expect(c.phase, ConnectionPhase.disconnected);

    connector.signal();
    await _settle();
    expect(c.phase, ConnectionPhase.connected);
    expect(connector.attempts, 2);
    expect(board.received.first, MsgType.timeSync);

    await c.disconnect();
    connector.board = _board();
    connector.signal();
    await _settle();
    expect(c.phase, ConnectionPhase.disconnected);
    expect(connector.attempts, 2);
    c.dispose();
    await connector.close();
  });
}

class _PairingFailsConnector implements LinkConnector {
  int attempts = 0;

  @override
  Future<BoardLink> connect(BoardEndpoint endpoint) {
    attempts++;
    return Future.error(const PairingFailedException('PairingException'));
  }
}

class _FailingConnector implements LinkConnector {
  int attempts = 0;

  @override
  Future<BoardLink> connect(BoardEndpoint endpoint) {
    attempts++;
    return Future.error(const LinkClosedException('unreachable'));
  }
}

class _SignalConnector implements LinkConnector, ReconnectSignalSource {
  _SignalConnector(this.board);

  MemoryBoard board;
  int attempts = 0;
  final _signals = StreamController<void>.broadcast();

  @override
  Stream<void> get reconnectSignals => _signals.stream;

  void signal() => _signals.add(null);

  Future<void> close() => _signals.close();

  @override
  Future<BoardLink> connect(BoardEndpoint endpoint) async {
    attempts++;
    return board;
  }
}
