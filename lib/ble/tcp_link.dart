// TCP development transport to the fake board (protocol.md §10). Debug builds only.
import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import '../protocol/protocol.dart';
import 'board_link.dart';

// protocol.md §10 defines these in prose only; not in the registry yet (contract request CR-9).
abstract final class TcpTransport {
  static const int defaultPort = 47800;
  static const int maxValue = 512;

  /// The link behaves as ATT MTU 517.
  static const int mtu = 517;
  static const int opRead = 0;
  static const int opWrite = 1;
  static const int opWriteNoResponse = 2;
  static const int opNotify = 3;
  static const int opReadResponse = 4;
  static const int frameHeader = 4;
}

class TcpLink implements BoardLink {
  TcpLink._(this._socket, this.description) {
    _socket.setOption(SocketOption.tcpNoDelay, true);
    _socket.listen(_onData, onError: (Object _) => _shutdown(), onDone: _shutdown);
    // A write after the board closed the socket fails the sink (RST); that is a closed link.
    _socket.done.then((_) {}, onError: (Object _) => _shutdown());
  }

  static Future<TcpLink> connect(
    String host,
    int port, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    return TcpLink._(await Socket.connect(host, port, timeout: timeout), '$host:$port');
  }

  final Socket _socket;
  final _notifications = StreamController<LinkNotification>.broadcast(sync: true);
  final _closed = Completer<void>();
  final Map<BoardChar, Queue<Completer<Uint8List>>> _reads = {};
  final BytesBuilder _rx = BytesBuilder(copy: false);
  Uint8List _pending = Uint8List(0);

  @override
  final String description;

  @override
  int get mtu => TcpTransport.mtu;

  @override
  Stream<LinkNotification> get notifications => _notifications.stream;

  @override
  Future<void> get closed => _closed.future;

  @override
  bool get isClosed => _closed.isCompleted;

  @override
  Future<Uint8List> read(BoardChar char) {
    if (isClosed) return Future.error(const LinkClosedException());
    final completer = Completer<Uint8List>();
    _reads.putIfAbsent(char, Queue.new).add(completer);
    _send(char, TcpTransport.opRead, Uint8List(0));
    return completer.future;
  }

  @override
  Future<void> write(BoardChar char, Uint8List value, {bool withoutResponse = false}) async {
    if (isClosed) throw const LinkClosedException();
    if (value.length > TcpTransport.maxValue) {
      throw ArgumentError.value(value.length, 'value.length', 'above ${TcpTransport.maxValue}');
    }
    // Buffered by the socket; no flush (adding while a flush is pending is not allowed).
    _send(char, withoutResponse ? TcpTransport.opWriteNoResponse : TcpTransport.opWrite, value);
  }

  @override
  Future<void> close() async {
    if (isClosed) return;
    _socket.destroy();
    _shutdown();
  }

  void _send(BoardChar char, int op, Uint8List value) {
    final frame = Uint8List(TcpTransport.frameHeader + value.length);
    ByteData.sublistView(frame)
      ..setUint8(0, char.charId)
      ..setUint8(1, op)
      ..setUint16(2, value.length, Endian.little);
    frame.setRange(TcpTransport.frameHeader, frame.length, value);
    _socket.add(frame);
  }

  void _onData(Uint8List data) {
    _rx
      ..add(_pending)
      ..add(data);
    final buf = _rx.takeBytes();
    var offset = 0;
    while (buf.length - offset >= TcpTransport.frameHeader) {
      final d = ByteData.sublistView(buf, offset);
      final len = d.getUint16(2, Endian.little);
      if (len > TcpTransport.maxValue) {
        // protocol.md §10: an oversized frame closes the connection.
        close();
        return;
      }
      if (buf.length - offset < TcpTransport.frameHeader + len) break;
      final value = Uint8List.fromList(
        buf.sublist(offset + TcpTransport.frameHeader, offset + TcpTransport.frameHeader + len),
      );
      _onFrame(d.getUint8(0), d.getUint8(1), value);
      offset += TcpTransport.frameHeader + len;
    }
    _pending = Uint8List.sublistView(buf, offset);
  }

  void _onFrame(int charId, int op, Uint8List value) {
    final char = BoardChar.values.where((c) => c.charId == charId).firstOrNull;
    if (char == null) return; // unknown char_id: ignored (§10)
    switch (op) {
      case TcpTransport.opNotify:
        _notifications.add(LinkNotification(char, value));
      case TcpTransport.opReadResponse:
        final queue = _reads[char];
        if (queue != null && queue.isNotEmpty) queue.removeFirst().complete(value);
    }
  }

  void _shutdown() {
    if (_closed.isCompleted) return;
    _closed.complete();
    for (final queue in _reads.values) {
      for (final c in queue) {
        c.completeError(const LinkClosedException());
      }
    }
    _reads.clear();
    _notifications.close();
  }
}
