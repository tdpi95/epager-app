// Runs the pinned firmware's fake board (tools/fake_board, the real C core) as a child process on a
// free TCP port, with its console on stdin. Requires the firmware checkout and its tools venv
// (docs/setup.md); tests fail, never skip, without them.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:epager_app/ble/tcp_link.dart';

import 'contracts.dart';

class FakeBoardProcess {
  FakeBoardProcess._(this._process, this.port, this._lines, this.log);

  /// Starts `fake_board --no-screen` (core library only) on an ephemeral port.
  static Future<FakeBoardProcess> start({List<String> args = const []}) async {
    final dir = firmwareDir;
    final python = '$dir/tools/.venv/bin/python';
    if (!File(python).existsSync()) {
      throw StateError('$python not found: create the firmware tools venv (docs/setup.md)');
    }
    final process = await Process.start(python, [
      '$dir/tools/fake_board',
      '--no-screen',
      '--port',
      '0',
      ...args,
    ]);
    // ignore: close_sinks, closed by stop()
    final lines = StreamController<String>.broadcast();
    final log = <String>[];
    process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((l) {
      log.add(l);
      lines.add(l);
    });
    process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen(log.add);
    final listening = RegExp(r'^\[tcp\] listening on [^:]+:(\d+)$');
    final port = await lines.stream
        .map(listening.firstMatch)
        .firstWhere((m) => m != null)
        .timeout(
          const Duration(seconds: 60), // the first run may build the core library
          onTimeout: () {
            process.kill();
            throw StateError('fake board did not start:\n${log.join('\n')}');
          },
        );
    return FakeBoardProcess._(process, int.parse(port!.group(1)!), lines, log);
  }

  final Process _process;
  final int port;
  final StreamController<String> _lines;

  /// Everything the board printed (console output, events), for assertions.
  final List<String> log;

  Future<TcpLink> connect() => TcpLink.connect('127.0.0.1', port);

  /// Runs a console command (see `help` in tools/fake_board) and waits for a line matching
  /// [expect], if given.
  Future<void> command(String line, {Pattern? expect}) async {
    final waiter = expect == null
        ? null
        : _lines.stream.firstWhere((l) => l.contains(expect)).timeout(const Duration(seconds: 5));
    _process.stdin.writeln(line);
    await _process.stdin.flush();
    await waiter;
  }

  /// Waits until the board's output has a line containing [pattern].
  Future<String> waitFor(Pattern pattern, {Duration timeout = const Duration(seconds: 5)}) {
    final seen = log.where((l) => l.contains(pattern)).firstOrNull;
    if (seen != null) return Future.value(seen);
    return _lines.stream.firstWhere((l) => l.contains(pattern)).timeout(timeout);
  }

  Future<void> stop() async {
    _process.stdin.writeln('quit');
    await _process.stdin.flush().catchError((Object _) {});
    await _process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _process.kill();
        return -1;
      },
    );
    await _lines.close();
  }
}
