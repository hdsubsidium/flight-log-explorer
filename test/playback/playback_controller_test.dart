import 'package:flutter_test/flutter_test.dart';
import 'package:flight_log_explorer/domain/flight_event.dart';
import 'package:flight_log_explorer/domain/flight_log.dart';
import 'package:flight_log_explorer/domain/flight_sample.dart';
import 'package:flight_log_explorer/playback/playback_controller.dart';

FlightLog buildLog({int seconds = 10}) => FlightLog(
  name: 'playback',
  source: 'playback.csv',
  samples: [
    for (var i = 0; i <= seconds; i++)
      FlightSample(
        time: Duration(seconds: i),
        altitudeM: i.toDouble(),
        speedMs: 1,
        batteryPct: 100 - i.toDouble(),
      ),
  ],
  events: const [
    FlightEvent(
      time: Duration(seconds: 3),
      label: 'waypoint',
      severity: EventSeverity.info,
    ),
    FlightEvent(
      time: Duration(seconds: 7),
      label: 'rtl',
      severity: EventSeverity.warning,
    ),
  ],
);

void main() {
  test('starts paused at the beginning', () {
    final controller = PlaybackController(buildLog());
    expect(controller.isPlaying, isFalse);
    expect(controller.position, Duration.zero);
    expect(controller.progress, 0);
  });

  test('play and pause flip the flag and notify once each', () {
    final controller = PlaybackController(buildLog());
    var notifications = 0;
    controller.addListener(() => notifications++);

    controller.play();
    expect(controller.isPlaying, isTrue);
    controller.play();
    expect(notifications, 1, reason: 'no-op play must not notify');

    controller.pause();
    expect(controller.isPlaying, isFalse);
    expect(notifications, 2);
  });

  test('tick advances at the current speed multiplier', () {
    final controller = PlaybackController(buildLog());
    controller.play();

    controller.tick(const Duration(milliseconds: 500));
    expect(controller.position, const Duration(milliseconds: 500));

    controller.setSpeed(2);
    controller.tick(const Duration(milliseconds: 500));
    expect(controller.position, const Duration(milliseconds: 1500));
  });

  test('tick ignores zero and negative deltas without notifying', () {
    final controller = PlaybackController(buildLog())..play();
    var notifications = 0;
    controller.addListener(() => notifications++);

    controller.tick(Duration.zero);
    controller.tick(const Duration(milliseconds: -100));

    expect(controller.position, Duration.zero);
    expect(notifications, 0);
  });

  test('stops and pauses exactly at the end of the log', () {
    final controller = PlaybackController(buildLog())
      ..play()
      ..setSpeed(4);

    controller.tick(const Duration(seconds: 5));

    expect(controller.position, const Duration(seconds: 10));
    expect(controller.isPlaying, isFalse);
    expect(controller.progress, 1);
  });

  test('play from the end restarts from zero', () {
    final controller = PlaybackController(buildLog())
      ..seek(const Duration(seconds: 10))
      ..play();

    expect(controller.position, Duration.zero);
    expect(controller.isPlaying, isTrue);
  });

  test('seek clamps to the recording window and notifies', () {
    final controller = PlaybackController(buildLog());
    var notifications = 0;
    controller.addListener(() => notifications++);

    controller.seek(const Duration(seconds: 4));
    expect(controller.position, const Duration(seconds: 4));
    controller.seek(const Duration(seconds: -3));
    expect(controller.position, Duration.zero);
    controller.seek(const Duration(minutes: 2));
    expect(controller.position, const Duration(seconds: 10));
    expect(notifications, 3);
  });

  test('seekToProgress maps 0..1 onto the timeline', () {
    final controller = PlaybackController(buildLog())..seekToProgress(0.25);
    expect(controller.position, const Duration(milliseconds: 2500));
  });

  test('jumpToNextEvent and jumpToPreviousEvent snap to boundaries', () {
    final controller = PlaybackController(buildLog())
      ..seek(const Duration(seconds: 1));

    controller.jumpToNextEvent();
    expect(controller.position, const Duration(seconds: 3));

    controller.jumpToNextEvent();
    expect(controller.position, const Duration(seconds: 7));

    controller.jumpToNextEvent();
    expect(
      controller.position,
      const Duration(seconds: 7),
      reason: 'stays put when there is no later event',
    );

    controller.jumpToPreviousEvent();
    expect(controller.position, const Duration(seconds: 3));
  });

  test('sample and event getters follow the playhead', () {
    final controller = PlaybackController(buildLog())
      ..seek(const Duration(milliseconds: 3500));

    expect(controller.currentSample.altitudeM, closeTo(3.5, 1e-9));
    expect(controller.nextEvent?.label, 'rtl');
    expect(controller.previousEvent?.label, 'waypoint');
  });

  test('changing the speed rejects nonsense values', () {
    final controller = PlaybackController(buildLog());
    controller.setSpeed(2);
    expect(controller.speed, 2);
    expect(() => controller.setSpeed(0), throwsArgumentError);
    expect(() => controller.setSpeed(-1), throwsArgumentError);
  });

  test('selecting another log resets the playhead and keeps the speed', () {
    final controller = PlaybackController(buildLog())..setSpeed(2);
    controller.seek(const Duration(seconds: 6));

    controller.loadLog(buildLog(seconds: 4));

    expect(controller.position, Duration.zero);
    expect(controller.isPlaying, isFalse);
    expect(controller.speed, 2);
    expect(controller.log.duration, const Duration(seconds: 4));
  });
}
