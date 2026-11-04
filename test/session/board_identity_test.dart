import 'package:epager_app/ble/board_link.dart';
import 'package:epager_app/features/apps/app_icons.dart';
import 'package:epager_app/features/devices/known_boards.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_requests.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/memory_board.dart';

void main() {
  group('BoardIdentity', () {
    test('same contract: compatible, capabilities decoded', () {
      final id = BoardIdentity.parse(capabilitiesValue());
      expect(id.compatibility.status, CompatibilityStatus.compatible);
      expect(id.capabilities!.deviceName, 'ePager-TEST');
    });

    test('older minor of the same major is compatible', () {
      final id = BoardIdentity.parse(capabilitiesValue(contract: '0.5.0'));
      expect(id.compatibility.status, CompatibilityStatus.compatible);
      expect(id.compatibility.boardIsNewer, isFalse);
    });

    test('newer minor is compatible and flagged', () {
      final id = BoardIdentity.parse(capabilitiesValue(contract: nextMinor()));
      expect(id.compatibility.canConfigure, isTrue);
      expect(id.compatibility.boardIsNewer, isTrue);
    });

    test('newer major in the header: update the app, best-effort name and version', () {
      final id = BoardIdentity.parse(capabilitiesValue(contract: '1.2.0', ver: 1));
      expect(id.compatibility.status, CompatibilityStatus.updateApp);
      expect(id.compatibility.boardVersion, '1.2.0');
      expect(id.capabilities?.deviceName, 'ePager-TEST');
    });

    test('older board than the app: update the firmware', () {
      final id = BoardIdentity.parse(capabilitiesValue(), appContractVersion: '1.0.0');
      expect(id.compatibility.status, CompatibilityStatus.updateFirmware);
    });

    test('unreadable body with another major still decides from the header', () {
      final id = BoardIdentity.parse([7, MsgType.capabilities, 0, 0, 0xFF]);
      expect(id.compatibility.status, CompatibilityStatus.updateApp);
      expect(id.capabilities, isNull);
    });

    test('garbage is unknown', () {
      expect(
        BoardIdentity.parse([protoMajor, MsgType.capabilities, 0, 0, 1]).compatibility.status,
        CompatibilityStatus.unknown,
      );
    });
  });

  test('a read-only session refuses everything but XFER_*', () async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(contract: '1.0.0', ver: 1),
      config: defaultConfig('paper'),
    );
    final session = await BoardSession.open(board);
    expect(session.canConfigure, isFalse);
    expect(session.configGet, throwsA(isA<ReadOnlySessionException>()));
    expect(() => session.timeSync(DateTime.now()), throwsA(isA<ReadOnlySessionException>()));
    expect(board.received, isEmpty);
    await session.close();
  });

  test('appsMissingIcons compares app_icon ids', () {
    final installed = [
      AssetEntry.fromFields({
        'asset_type': AssetType.appIcon,
        'id': appIconId('com.zing.zalo'),
        'size': 88,
      }),
      AssetEntry.fromFields({
        'asset_type': AssetType.background,
        'id': appIconId('com.example.a'),
        'size': 5000,
      }),
    ];
    expect(appsMissingIcons(['com.zing.zalo', 'com.example.a'], installed), ['com.example.a']);
  });

  test('known boards survive a JSON round trip; unknown endpoint kinds are dropped', () {
    const boards = [
      KnownBoard(
        endpoint: BleEndpoint('AA:BB:CC:DD:EE:FF'),
        name: 'ePager-EEFF',
        variant: 1,
        nickname: 'Desk',
      ),
      KnownBoard(endpoint: TcpEndpoint('10.0.2.2', 47800), name: 'ePager-FA4E'),
    ];
    final back = [for (final b in boards) KnownBoard.fromJson(b.toJson())!];
    expect(back.map((b) => b.endpoint), boards.map((b) => b.endpoint));
    expect(back.map((b) => b.name), boards.map((b) => b.name));
    expect(back.first.variant, 1);
    expect(back.first.nickname, 'Desk');
    expect(back.first.displayName, 'Desk');
    expect(
      KnownBoard.fromJson({
        'endpoint': {'kind': 'wifi'},
        'name': 'x',
      }),
      isNull,
    );
  });

  test(
    'remembering fresh capabilities preserves a nickname; empty rename restores board name',
    () async {
      final store = MemoryKnownBoardStore([
        const KnownBoard(endpoint: BleEndpoint('AA'), name: 'ePager-00AA'),
      ]);
      final known = KnownBoards(store);
      await known.load();
      await known.rename(const BleEndpoint('AA'), '  Kitchen  ');
      await known.remember(
        const KnownBoard(endpoint: BleEndpoint('AA'), name: 'ePager-NEW', variant: 2),
      );
      expect(known.boards.single.displayName, 'Kitchen');
      expect(known.boards.single.name, 'ePager-NEW');
      expect(store.boards.single.nickname, 'Kitchen');

      await known.rename(const BleEndpoint('AA'), '  ');
      expect(known.boards.single.nickname, isNull);
      expect(known.boards.single.displayName, 'ePager-NEW');
      known.dispose();
    },
  );
}
