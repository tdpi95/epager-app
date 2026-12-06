// One firmware update of one board, for the OTA screen: find a release (releases.md), download and
// check it, gate on the phone's battery, send it with the transfer engine (resuming after a dropped
// link), ask the board to install it, then follow it through the restart to `ota_state` updated or
// rolled back (protocol.md §7.4).
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../ble/board_link.dart';
import '../../protocol/protocol.dart';
import '../../session/board_session.dart';
import '../assets/asset_transfer.dart';
import '../devices/board_controller.dart';
import 'firmware_image.dart';
import 'firmware_source.dart';
import 'phone_battery.dart';

enum OtaStep {
  /// Nothing checked yet.
  idle,
  checking,

  /// A release can be installed ([OtaController.offer]).
  available,

  /// The newest release is not for this board ([OtaController.refusal]).
  noUpdate,

  /// A developer-mode local file is ready ([OtaController.localImage]).
  localReady,
  downloading,
  sending,

  /// The link dropped while sending; the transfer resumes once the board is back.
  reconnecting,
  finishing,

  /// The board refused XFER_FINISH with LOW_BATTERY; the data is kept, [OtaController.retryFinish].
  lowBatteryAtFinish,

  /// The board is restarting into the new image.
  restarting,

  /// The new image runs and checks itself (`ota_state` pending_verify).
  verifying,
  updated,
  rolledBack,
  failed,
}

/// Why an update stopped; the screen turns it into a message.
sealed class OtaFailure {
  const OtaFailure();
}

/// The board answered with a status other than OK (VERSION_REJECTED, LOW_BATTERY, ...).
class OtaBoardRefused extends OtaFailure {
  const OtaBoardRefused(this.status);

  final int status;
}

class OtaFetchFailed extends OtaFailure {
  const OtaFetchFailed(this.problem);

  final FirmwareFetchProblem problem;
}

/// The phone's own image check refused the file (developer mode overrides it).
class OtaImageRejected extends OtaFailure {
  const OtaImageRejected(this.kind);

  final FirmwareImageKind kind;
}

class OtaPhoneBatteryLow extends OtaFailure {
  const OtaPhoneBatteryLow(this.level);

  final int level;
}

/// The board did not come back (or stopped answering) in time.
class OtaBoardLost extends OtaFailure {
  const OtaBoardLost();
}

/// A local file without a usable version in its app description.
class OtaNoVersion extends OtaFailure {
  const OtaNoVersion();
}

/// An image picked from the phone's storage in developer mode.
class LocalFirmwareImage {
  const LocalFirmwareImage(this.name, this.bytes, this.info);

  final String name;
  final Uint8List bytes;
  final FirmwareImageInfo info;
}

class OtaController extends ChangeNotifier {
  OtaController({
    required this.board,
    required this.source,
    required this.phoneBattery,
    this._developerMode = false,
    DateTime Function()? clock,
    this.reconnectTimeout = const Duration(seconds: 60),
    this.verifyTimeout = const Duration(minutes: 2),
    this.pollInterval = const Duration(seconds: 1),
    this.maxResumes = 5,
    this.resendGrace = const Duration(seconds: 5),
  }) : _clock = clock ?? DateTime.now;

  final BoardController board;
  final FirmwareSource source;
  final PhoneBattery phoneBattery;

  /// How long to wait for the board to reconnect after a dropped link or its restart.
  final Duration reconnectTimeout;

  /// How long the new image may take to report updated or rolled back after reconnecting.
  final Duration verifyTimeout;
  final Duration pollInterval;

  /// Dropped links survived while sending before giving up.
  final int maxResumes;

  /// When the answer to XFER_FINISH was lost: how long the board may stay on the old firmware with
  /// nothing pending before the app takes it that XFER_FINISH never arrived and sends it again. The
  /// board restarts about 1 s after a XFER_FINISH it accepted.
  final Duration resendGrace;
  final DateTime Function() _clock;

  OtaStep _step = OtaStep.idle;
  bool _developerMode;
  ReleaseOffer? _offer;
  ReleaseRefused? _refusal;
  LocalFirmwareImage? _local;
  OtaFailure? _failure;
  FirmwareImageInfo? _imageInfo;
  int _done = 0;
  int _total = 0;
  double? _bytesPerSecond;
  String? _targetVersion;
  Uint8List? _image;
  FirmwareUpload? _upload;
  bool _cancelled = false;
  bool _disposed = false;

  OtaStep get step => _step;
  bool get developerMode => _developerMode;
  ReleaseOffer? get offer => _offer;
  ReleaseRefused? get refusal => _refusal;
  LocalFirmwareImage? get localImage => _local;
  OtaFailure? get failure => _failure;

  /// The image check of the file being installed (after the download).
  FirmwareImageInfo? get imageInfo => _imageInfo;

  /// Bytes downloaded or acknowledged by the board, of [total].
  int get done => _done;
  int get total => _total;

  /// Measured while sending, since the transfer (re)started; null until there is enough data.
  double? get bytesPerSecond => _bytesPerSecond;

  /// Remaining send time at the measured rate.
  Duration? get remaining {
    final rate = _bytesPerSecond;
    if (_step != OtaStep.sending || rate == null || rate <= 0) return null;
    return Duration(milliseconds: ((_total - _done) / rate * 1000).round());
  }

  /// The version being installed.
  String? get targetVersion => _targetVersion;

  /// From the first byte sent until the board has reported the result: leaving would interrupt it.
  bool get busy => switch (_step) {
    OtaStep.downloading ||
    OtaStep.sending ||
    OtaStep.reconnecting ||
    OtaStep.finishing ||
    OtaStep.lowBatteryAtFinish ||
    OtaStep.restarting ||
    OtaStep.verifying => true,
    _ => false,
  };

  /// Developer mode (debug builds, per app session): pre-releases, local files, unsigned images.
  set developerMode(bool on) {
    if (on == _developerMode || busy) return;
    _developerMode = on;
    if (!on) _local = null;
    _notify();
    unawaited(check());
  }

  /// Fetches the newest release and decides whether to offer it to this board.
  Future<void> check() async {
    final caps = board.capabilities;
    if (busy || caps == null) return;
    _reset(OtaStep.checking);
    try {
      final manifest = await source.fetchManifest(includePrereleases: _developerMode);
      final choice = selectRelease(
        manifest,
        boardId: caps.boardId,
        variant: caps.variantName,
        firmwareVersion: caps.firmwareVersion,
        developerMode: _developerMode,
      );
      if (_disposed) return;
      switch (choice) {
        case ReleaseOffer():
          _offer = choice;
          _setStep(OtaStep.available);
        case ReleaseRefused():
          _refusal = choice;
          _setStep(OtaStep.noUpdate);
      }
    } on FirmwareFetchException catch (e) {
      _fail(OtaFetchFailed(e.problem));
    }
  }

  /// Developer mode: an image file from the phone instead of a release.
  void useLocalImage(String name, Uint8List bytes) {
    if (!_developerMode || busy) return;
    _reset(OtaStep.localReady);
    _local = LocalFirmwareImage(name, bytes, checkFirmwareImage(bytes));
    _notify();
  }

  /// Downloads (for a release), checks and sends the image, then follows the board's restart.
  Future<void> install() async {
    final offer = _offer;
    final local = _local;
    if (busy || (offer == null && local == null)) return;
    _cancelled = false;
    _failure = null;
    try {
      final battery = await phoneBattery.read();
      if (!battery.okForUpdate) return _fail(OtaPhoneBatteryLow(battery.level!));

      final Uint8List image;
      final String version;
      if (local != null) {
        final v = local.info.appVersion;
        if (v == null || SemVer.tryParse(v) == null) return _fail(const OtaNoVersion());
        image = local.bytes;
        version = v;
      } else {
        _progress(OtaStep.downloading, 0, offer!.image.size);
        image = await source.download(
          offer.manifest,
          offer.image,
          onProgress: (d, t) => _progress(OtaStep.downloading, d, t),
        );
        version = offer.manifest.version;
      }
      if (_disposed) return;
      final info = _imageInfo = checkFirmwareImage(image);
      if (info.kind != FirmwareImageKind.signed && !_developerMode) {
        return _fail(OtaImageRejected(info.kind));
      }
      _targetVersion = version;
      _image = image;
      final upload = await _send(image, version);
      if (upload == null) return;
      await _finish(upload);
    } on FirmwareFetchException catch (e) {
      _fail(OtaFetchFailed(e.problem));
    }
  }

  /// Stops sending; the board discards what it received.
  void cancel() {
    if (_step == OtaStep.sending || _step == OtaStep.reconnecting) _cancelled = true;
    if (_step == OtaStep.lowBatteryAtFinish) {
      final upload = _upload;
      _upload = null;
      unawaited(upload?.abort());
      _afterCancel();
    }
  }

  /// After LOW_BATTERY at XFER_FINISH, once the board is charging.
  Future<void> retryFinish() async {
    final upload = _upload;
    if (_step != OtaStep.lowBatteryAtFinish || upload == null) return;
    await _finish(upload);
  }

  /// Sends the image, resuming after dropped links; null when it failed (state already set).
  Future<FirmwareUpload?> _send(Uint8List image, String version) async {
    for (var attempt = 0; ; attempt++) {
      final session = _liveSession();
      if (session == null) {
        if (attempt > maxResumes || !await _waitForSession()) {
          _fail(const OtaBoardLost());
          return null;
        }
        if (_cancelled) {
          _afterCancel();
          return null;
        }
        continue;
      }
      DateTime? start;
      var startOffset = 0;
      _progress(OtaStep.sending, 0, image.length);
      try {
        return await FirmwareUpload.send(
          session,
          image: image,
          version: version,
          cancelled: () => _cancelled || _disposed,
          onProgress: (acked, total) {
            final now = _clock();
            if (start == null) {
              start = now;
              startOffset = acked; // a resumed transfer starts here
            }
            final seconds = now.difference(start!).inMilliseconds / 1000;
            if (seconds >= 1 && acked > startOffset) {
              _bytesPerSecond = (acked - startOffset) / seconds;
            }
            _progress(OtaStep.sending, acked, total);
          },
        );
      } on TransferCancelledException {
        _afterCancel();
        return null;
      } on BoardStatusException catch (e) {
        _fail(OtaBoardRefused(e.status));
        return null;
      } on LinkClosedException {
        // The board journals the transfer: the next XFER_BEGIN resumes it (protocol.md §7.2).
        _bytesPerSecond = null;
        _setStep(OtaStep.reconnecting);
      } on TimeoutException {
        // The board stopped answering; the engine has aborted the transfer.
        _fail(const OtaBoardLost());
        return null;
      }
    }
  }

  Future<void> _finish(FirmwareUpload upload, {bool resent = false}) async {
    _upload = upload;
    final session = board.session;
    _setStep(OtaStep.finishing);
    var accepted = true;
    try {
      await upload.finish();
    } on BoardStatusException catch (e) {
      if (e.status == StatusCode.lowBattery) return _setStep(OtaStep.lowBatteryAtFinish);
      _upload = null;
      return _fail(OtaBoardRefused(e.status));
    } on LinkClosedException {
      // The answer may have been lost to the restart itself, or XFER_FINISH never arrived: the
      // board's state after reconnecting tells which.
      accepted = false;
    } on TimeoutException {
      accepted = false; // as above
    }
    _upload = null;
    _setStep(OtaStep.restarting);
    if (await _followRestart(session, accepted: accepted)) return;

    // Back on the old firmware with nothing pending: XFER_FINISH was lost. The board journaled the
    // data, so sending again resumes at (or near) the end; then finish once more.
    final image = _image;
    final version = _targetVersion;
    if (resent || image == null || version == null) return _fail(const OtaBoardLost());
    final again = await _send(image, version);
    if (again != null) await _finish(again, resent: true);
  }

  /// Waits for the board to drop the link (it restarts about 1 s after XFER_FINISH), reconnect,
  /// and report `ota_state` updated or rolled back.
  ///
  /// [accepted]: the board answered OK to XFER_FINISH. When it did not (the answer was lost), a
  /// board that stays on the old firmware with nothing pending for [resendGrace] never got
  /// XFER_FINISH, and this returns false. Otherwise it returns true with the result set.
  // TODO(hw-verify): BLE reconnect of the bonded phone after a real restart, how long the
  // self-check takes on Paper and LCD, and whether the journal survives up to the last byte so a
  // resent XFER_FINISH needs no data (PLAN §9 H6); the timeouts are generous guesses.
  Future<bool> _followRestart(BoardSession? before, {required bool accepted}) async {
    if (before != null && !before.isClosed) {
      await before.closed.timeout(accepted ? reconnectTimeout : resendGrace, onTimeout: () {});
    }
    // A link that stayed up (no answer, no restart) is checked as it is.
    final restarted = before == null || before.isClosed;
    if (!await _waitForSession(other: restarted ? before : null)) {
      _fail(const OtaBoardLost());
      return true;
    }
    final deadline = _clock().add(verifyTimeout);
    (BoardSession, DateTime)? unchanged; // a session seen on the old firmware, since when
    while (!_disposed) {
      final session = _liveSession();
      if (session != null) {
        try {
          final status = await session.readStatus();
          switch (status.otaState) {
            case OtaState.updated:
              _setStep(OtaStep.updated);
              return true;
            case OtaState.rolledBack:
              _setStep(OtaStep.rolledBack);
              return true;
            case OtaState.pendingVerify:
              _setStep(OtaStep.verifying);
            default:
              // `none` after a restart: running the target version means it was installed.
              if (board.capabilities?.firmwareVersion == _targetVersion) {
                _setStep(OtaStep.updated);
                return true;
              }
              if (!accepted) {
                final now = _clock();
                if (unchanged == null || unchanged.$1 != session) unchanged = (session, now);
                if (now.difference(unchanged.$2) >= resendGrace) return false;
              }
          }
        } on Exception {
          // Link dropped or read failed: try again on the next connection.
        }
      }
      if (_clock().isAfter(deadline)) {
        _fail(const OtaBoardLost());
        return true;
      }
      await Future<void>.delayed(pollInterval);
    }
    return true;
  }

  /// Waits until the board controller has a connected session other than [other]; false on
  /// timeout or cancel.
  Future<bool> _waitForSession({BoardSession? other}) async {
    bool ready() {
      final session = _liveSession();
      return session != null && session != other;
    }

    if (ready()) return true;
    unawaited(board.connect()); // no-op while connecting; restarts a stopped reconnect loop
    final done = Completer<bool>();
    void listener() {
      if (!done.isCompleted && (ready() || _cancelled || _disposed)) done.complete(ready());
    }

    board.addListener(listener);
    try {
      return await done.future.timeout(reconnectTimeout, onTimeout: () => false);
    } finally {
      board.removeListener(listener);
    }
  }

  /// The board controller's session while it is connected and its link is open.
  BoardSession? _liveSession() {
    final session = board.session;
    if (board.phase != ConnectionPhase.connected || session == null || session.isClosed) {
      return null;
    }
    return session;
  }

  void _afterCancel() => _reset(_local != null ? OtaStep.localReady : OtaStep.available);

  void _reset(OtaStep step) {
    _step = step;
    if (step == OtaStep.checking) {
      _offer = null;
      _refusal = null;
      _local = null;
    }
    _failure = null;
    _imageInfo = null;
    _done = 0;
    _total = 0;
    _bytesPerSecond = null;
    _targetVersion = null;
    _image = null;
    _cancelled = false;
    _notify();
  }

  void _progress(OtaStep step, int done, int total) {
    _step = step;
    _done = done;
    _total = total;
    _notify();
  }

  void _setStep(OtaStep step) {
    _step = step;
    _notify();
  }

  void _fail(OtaFailure failure) {
    _failure = failure;
    _setStep(OtaStep.failed);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
