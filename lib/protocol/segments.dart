// Segment framing, protocol.md §2.1: one segment per characteristic write or notification.
import 'dart:typed_data';

import 'generated/registry.g.dart';

const int _first = 0x80;
const int _last = 0x40;
const int _seqMask = 0x3F;

/// Largest segment (header included) for an ATT MTU: min(MTU - 3, 512).
int maxSegmentForMtu(int mtu) => (mtu - 3).clamp(2, 512);

/// Splits [message] into segments of at most [maxSegment] bytes, header included.
List<Uint8List> splitMessage(List<int> message, int maxSegment) {
  if (message.isEmpty) throw ArgumentError('a message must not be empty');
  if (maxSegment < 2) throw ArgumentError.value(maxSegment, 'maxSegment', 'must be at least 2');
  final payload = maxSegment - 1;
  final segments = <Uint8List>[];
  for (var offset = 0, seq = 0; offset < message.length; offset += payload, seq++) {
    final end = offset + payload < message.length ? offset + payload : message.length;
    var header = seq % Limits.segSeqModulo;
    if (offset == 0) header |= _first;
    if (end == message.length) header |= _last;
    segments.add(
      Uint8List(1 + end - offset)
        ..[0] = header
        ..setRange(1, 1 + end - offset, message, offset),
    );
  }
  return segments;
}

sealed class ReassemblyEvent {
  const ReassemblyEvent();
}

class ReassembledMessage extends ReassemblyEvent {
  const ReassembledMessage(this.bytes);
  final Uint8List bytes;
}

/// A message was discarded: [status] is `SEGMENT_ERROR` or `TOO_LARGE`.
class ReassemblyError extends ReassemblyEvent {
  const ReassemblyError(this.status);
  final int status;
}

enum _State { idle, receiving, skipping }

/// Reassembles one direction of one characteristic. After an error, segments are ignored
/// (silently) until the next FIRST.
class Reassembler {
  Reassembler(this.maxMessage);

  final int maxMessage;
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  _State _state = _State.idle;
  int _nextSeq = 0;

  List<ReassemblyEvent> add(List<int> segment) {
    final events = <ReassemblyEvent>[];
    if (segment.isEmpty) {
      // A zero-length write carries no header: a broken segment, also while segments are being
      // ignored (protocol.md §2.1).
      _fail(events, StatusCode.segmentError);
      return events;
    }
    final header = segment[0];
    final seq = header & _seqMask;
    if (header & _first != 0) {
      if (_state == _State.receiving) _fail(events, StatusCode.segmentError);
      _buffer.clear();
      if (seq != 0) {
        _fail(events, StatusCode.segmentError);
        return events;
      }
      _state = _State.receiving;
    } else if (_state == _State.skipping) {
      return events;
    } else if (_state == _State.idle || seq != _nextSeq) {
      _fail(events, StatusCode.segmentError);
      return events;
    }

    _buffer.add(segment.sublist(1));
    _nextSeq = (seq + 1) % Limits.segSeqModulo;
    if (_buffer.length > maxMessage) {
      _fail(events, StatusCode.tooLarge);
      return events;
    }
    if (header & _last != 0) {
      if (_buffer.isEmpty) {
        _fail(events, StatusCode.segmentError);
        return events;
      }
      events.add(ReassembledMessage(_buffer.takeBytes()));
      _state = _State.idle;
    }
    return events;
  }

  /// Forgets any partial message (e.g. on disconnect).
  void reset() {
    _buffer.clear();
    _state = _State.idle;
  }

  void _fail(List<ReassemblyEvent> events, int status) {
    events.add(ReassemblyError(status));
    _buffer.clear();
    _state = _State.skipping;
  }
}
