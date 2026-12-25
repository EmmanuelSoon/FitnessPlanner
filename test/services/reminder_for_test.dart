import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/domain/models/planned_run.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/services/notification_service.dart';

const _run = PlannedRun(type: RunType.easy, targetDistanceMeters: 5000);

void main() {
  group('reminderFor', () {
    test('workout only, not done: reminds with the workout name', () {
      final r = reminderFor(
        workoutName: 'Push Day',
        plannedRun: null,
        workoutDone: false,
        runDone: false,
      );

      expect(r?.title, 'Time to prep for your workout!');
      expect(r?.body, 'Push Day');
    });

    test('workout only, already done: no reminder', () {
      final r = reminderFor(
        workoutName: 'Push Day',
        plannedRun: null,
        workoutDone: true,
        runDone: false,
      );

      expect(r, isNull);
    });

    test('run only, not done: reminds with the run', () {
      final r = reminderFor(
        workoutName: null,
        plannedRun: _run,
        workoutDone: false,
        runDone: false,
      );

      expect(r?.title, 'Time for your run!');
      expect(r?.body, _run.summaryLabel);
    });

    test('run only, already done: no reminder', () {
      final r = reminderFor(
        workoutName: null,
        plannedRun: _run,
        workoutDone: false,
        runDone: true,
      );

      expect(r, isNull);
    });

    test('workout + run, nothing done: combined body (unchanged behaviour)', () {
      final r = reminderFor(
        workoutName: 'Push Day',
        plannedRun: _run,
        workoutDone: false,
        runDone: false,
      );

      expect(r?.title, 'Time to prep for your workout!');
      expect(r?.body, 'Push Day + ${_run.summaryLabel}');
    });

    test('workout + run, workout done: reminder is for the run only', () {
      final r = reminderFor(
        workoutName: 'Push Day',
        plannedRun: _run,
        workoutDone: true,
        runDone: false,
      );

      expect(r?.title, 'Time for your run!');
      expect(r?.body, _run.summaryLabel);
    });

    test('workout + run, run done: reminder is for the workout only', () {
      final r = reminderFor(
        workoutName: 'Push Day',
        plannedRun: _run,
        workoutDone: false,
        runDone: true,
      );

      expect(r?.title, 'Time to prep for your workout!');
      expect(r?.body, 'Push Day');
    });

    test('workout + run, both done: no reminder', () {
      final r = reminderFor(
        workoutName: 'Push Day',
        plannedRun: _run,
        workoutDone: true,
        runDone: true,
      );

      expect(r, isNull);
    });

    test('nothing planned: no reminder', () {
      final r = reminderFor(
        workoutName: null,
        plannedRun: null,
        workoutDone: false,
        runDone: false,
      );

      expect(r, isNull);
    });
  });
}
