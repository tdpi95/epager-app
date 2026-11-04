import 'package:epager_app/protocol/protocol.dart';
import 'package:epager_app/session/board_requests.dart';
import 'package:epager_app/session/board_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/memory_board.dart';

void main() {
  test('Wi-Fi helpers encode open-network save and forget requests', () async {
    final board = MemoryBoard(
      capabilities: capabilitiesValue(features: Features.wifi),
      config: defaultConfig('epager'),
    );
    final session = await BoardSession.open(board);
    addTearDown(session.close);

    await session.wifiSave('Office');
    await session.wifiSave('Cafe');
    await session.wifiForget('Office');
    await session.wifiForget();

    expect(board.wifiRequests, [
      {'ssid': 'Office'},
      {'ssid': 'Cafe'},
      {'forget': true, 'ssid': 'Office'},
      {'forget': true},
    ]);
  });
}
