import 'package:flutter/foundation.dart';

import '../domain/flight_event.dart';
import '../domain/flight_log.dart';
import '../domain/flight_sample.dart';

/// Drives the playhead over a [FlightLog].
///
/// Time is advanced by an explicit [tick] so the widget layer owns the timer
/// and tests can step time deterministically.
class PlaybackController extends ChangeNotifier {
  PlaybackController(this._log);

  static const speeds = <double>[0.5, 1, 2, 4];

  FlightLog _log;
  Duration _position = Duration.zero;
  bool _playing = false;
  double _speed = 1;

  FlightLog get log => _log;
  Duration get position => _position;
  bool get isPlaying => _playing;
  double get speed => _speed;
  bool get isAtEnd => _position >= _log.duration;

  double get progress {
    final total = _log.duration.inMicroseconds;
    if (total <= 0) return 0;
    return (_position.inMicroseconds / total).clamp(0, 1).toDouble();
  }

  FlightSample get currentSample => _log.sampleAt(_position);
  FlightEvent? get nextEvent => _log.nextEventAfter(_position);
  FlightEvent? get previousEvent => _log.previousEventBefore(_position);

  void play() {
    if (_playing) return;
    if (isAtEnd) _position = Duration.zero;
    _playing = true;
    notifyListeners();
  }

  void pause() {
    if (!_playing) return;
    _playing = false;
    notifyListeners();
  }

  void toggle() => _playing ? pause() : play();

  /// Advances the playhead by [delta] of wall-clock time at the current speed.
  void tick(Duration delta) {
    if (!_playing || delta <= Duration.zero) return;
    final advance = Duration(
      microseconds: (delta.inMicroseconds * _speed).round(),
    );
    final next = _position + advance;
    if (next >= _log.duration) {
      _position = _log.duration;
      _playing = false;
    } else {
      _position = next;
    }
    notifyListeners();
  }

  void seek(Duration target) {
    final clamped = Duration(
      microseconds: target.inMicroseconds.clamp(
        0,
        _log.duration.inMicroseconds,
      ),
    );
    if (clamped == _position) return;
    _position = clamped;
    notifyListeners();
  }

  void seekToProgress(double fraction) {
    final total = _log.duration.inMicroseconds;
    seek(Duration(microseconds: (total * fraction.clamp(0, 1)).round()));
  }

  void stepBy(Duration delta) => seek(_position + delta);

  void jumpToNextEvent() {
    final event = nextEvent;
    if (event != null) seek(event.time);
  }

  void jumpToPreviousEvent() {
    final event = previousEvent;
    if (event != null) seek(event.time);
  }

  void setSpeed(double value) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError.value(value, 'speed', 'must be a positive number');
    }
    if (value == _speed) return;
    _speed = value;
    notifyListeners();
  }

  /// Swaps in a different recording, resetting the playhead but not the speed.
  void loadLog(FlightLog log) {
    _log = log;
    _position = Duration.zero;
    _playing = false;
    notifyListeners();
  }
}
