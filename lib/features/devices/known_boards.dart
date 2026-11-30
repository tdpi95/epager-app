// Boards the user has added, persisted on the phone (no content, only address and name).
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ble/board_link.dart';

class KnownBoard {
  const KnownBoard({required this.endpoint, required this.name, this.variant, this.nickname});

  static KnownBoard? fromJson(Map<String, Object?> json) {
    final endpoint = BoardEndpoint.fromJson((json['endpoint']! as Map).cast());
    if (endpoint == null) return null;
    return KnownBoard(
      endpoint: endpoint,
      name: json['name']! as String,
      variant: json['variant'] as int?,
      nickname: json['nickname'] as String?,
    );
  }

  final BoardEndpoint endpoint;
  final String name;

  /// User-chosen name on this phone. The board's advertised [name] remains unchanged.
  final String? nickname;

  String get displayName => nickname ?? name;

  /// Raw registry `variant` from the last Capabilities read, if any.
  final int? variant;

  Map<String, Object> toJson() => {
    'endpoint': endpoint.toJson(),
    'name': name,
    'variant': ?variant,
    'nickname': ?nickname,
  };
}

abstract interface class KnownBoardStore {
  Future<List<KnownBoard>> load();
  Future<void> save(List<KnownBoard> boards);
}

class PrefsKnownBoardStore implements KnownBoardStore {
  static const _key = 'known_boards';

  @override
  Future<List<KnownBoard>> load() async {
    final raw = await SharedPreferencesAsync().getString(_key);
    if (raw == null) return [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          ?KnownBoard.fromJson((e as Map).cast<String, Object?>()),
      ];
    } on FormatException {
      return [];
    }
  }

  @override
  Future<void> save(List<KnownBoard> boards) =>
      SharedPreferencesAsync().setString(_key, jsonEncode([for (final b in boards) b.toJson()]));
}

class MemoryKnownBoardStore implements KnownBoardStore {
  MemoryKnownBoardStore([List<KnownBoard>? boards]) : boards = [...?boards];

  List<KnownBoard> boards;

  @override
  Future<List<KnownBoard>> load() async => [...boards];

  @override
  Future<void> save(List<KnownBoard> boards) async => this.boards = [...boards];
}

class KnownBoards extends ChangeNotifier {
  KnownBoards(this._store);

  final KnownBoardStore _store;
  List<KnownBoard> _boards = const [];
  bool _loaded = false;

  List<KnownBoard> get boards => _boards;
  bool get loaded => _loaded;

  Future<void> load() async {
    _boards = await _store.load();
    _loaded = true;
    notifyListeners();
  }

  /// Adds the board, or updates its advertised name and variant without losing its nickname.
  Future<void> remember(KnownBoard board) async {
    if (board.endpoint is DemoEndpoint) return; // simulated, gone when the app closes
    final i = _boards.indexWhere((b) => b.endpoint == board.endpoint);
    _boards = [..._boards];
    if (i < 0) {
      _boards.add(board);
    } else {
      final previous = _boards[i];
      _boards[i] = KnownBoard(
        endpoint: board.endpoint,
        name: board.name,
        variant: board.variant,
        nickname: board.nickname ?? previous.nickname,
      );
    }
    notifyListeners();
    await _store.save(_boards);
  }

  /// Changes only the name shown by this app. An empty value restores the advertised name.
  Future<void> rename(BoardEndpoint endpoint, String nickname) async {
    final i = _boards.indexWhere((b) => b.endpoint == endpoint);
    if (i < 0) return;
    final previous = _boards[i];
    final value = nickname.trim();
    _boards = [..._boards];
    _boards[i] = KnownBoard(
      endpoint: previous.endpoint,
      name: previous.name,
      variant: previous.variant,
      nickname: value.isEmpty ? null : value,
    );
    notifyListeners();
    await _store.save(_boards);
  }

  Future<void> forget(BoardEndpoint endpoint) async {
    _boards = _boards.where((b) => b.endpoint != endpoint).toList();
    notifyListeners();
    await _store.save(_boards);
  }
}
