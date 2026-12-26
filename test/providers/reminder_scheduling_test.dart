import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/data/mesocycle_repository.dart';
import 'package:fitness_planner/data/override_repository.dart';
import 'package:fitness_planner/data/run_override_repository.dart';
import 'package:fitness_planner/data/run_repository.dart';
import 'package:fitness_planner/data/session_repository.dart';
import 'package:fitness_planner/data/workout_repository.dart';
import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/providers/mesocycle_providers.dart';
import 'package:fitness_planner/providers/run_providers.dart';
import 'package:fitness_planner/services/health_service.dart';
import 'package:fitness_planner/services/notification_service.dart';

import '../support/fake_repositories.dart';
import '../support/fixtures.dart';

class MockNotificationService extends Mock implements NotificationService {}

class MockHealthService extends Mock implements HealthService {}

// Deliberately preloads nothing, like a fresh app launch.
void main() {
  late FakeRunRepository runRepo;
  late MockNotificationService notifications;
  late MockHealthService health;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(DateTime(2026, 1, 1));
    registerFallbackValue((DateTime d) => null);
    registerFallbackValue((DateTime d) => false);
    registerFallbackValue((DateTime d, String id) => false);
    registerFallbackValue(<Workout>[]);
    registerFallbackValue(const TimeOfDay(hour: 0, minute: 0));
  });

  Future<void> rescheduleCall() => notifications.rescheduleAll(
        meso: any(named: 'meso'),
        overrideForDate: any(named: 'overrideForDate'),
        plannedRunForDate: any(named: 'plannedRunForDate'),
        workoutDoneOn: any(named: 'workoutDoneOn'),
        runDoneOn: any(named: 'runDoneOn'),
        workouts: any(named: 'workouts'),
        time: any(named: 'time'),
        enabled: any(named: 'enabled'),
      );

  Future<List<dynamic>> fetchCall() => health.fetchRuns(
        since: any(named: 'since'),
        requestPermission: any(named: 'requestPermission'),
        skip: any(named: 'skip'),
      );

  void stubFetch(List<String> ids) {
    when(() => health.fetchRuns(
          since: any(named: 'since'),
          requestPermission: any(named: 'requestPermission'),
        skip: any(named: 'skip'),
        )).thenAnswer((_) async => [for (final id in ids) buildRunSession(id: id)]);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'reminder_enabled': true,
      'reminder_hour': 16,
      'reminder_minute': 30,
      'active_mesocycle_id': 'm1',
    });
    runRepo = FakeRunRepository();
    notifications = MockNotificationService();
    health = MockHealthService();
    when(rescheduleCall).thenAnswer((_) async {});
    stubFetch([]);

    container = ProviderContainer(overrides: [
      runRepositoryProvider.overrideWithValue(runRepo),
      sessionRepositoryProvider.overrideWithValue(FakeSessionRepository()),
      mesocycleRepositoryProvider.overrideWithValue(
          FakeMesocycleRepository()..store['m1'] = buildMesocycle()),
      overrideRepositoryProvider.overrideWithValue(FakeOverrideRepository()),
      runOverrideRepositoryProvider.overrideWithValue(FakeRunOverrideRepository()),
      workoutRepositoryProvider.overrideWithValue(
          FakeWorkoutRepository()..store['w1'] = buildWorkout()),
      notificationServiceProvider.overrideWithValue(notifications),
      healthServiceProvider.overrideWithValue(health),
    ]);
  });

  tearDown(() => container.dispose());

  test('saving a run before anything has loaded still reschedules with the saved settings', () async {
    await container.read(runsProvider.notifier).saveRun(buildRunSession());
    await pumpEventQueue(); // The reschedule finishes after the change.

    final args = verify(() => notifications.rescheduleAll(
          meso: captureAny(named: 'meso'),
          overrideForDate: any(named: 'overrideForDate'),
          plannedRunForDate: any(named: 'plannedRunForDate'),
          workoutDoneOn: any(named: 'workoutDoneOn'),
          runDoneOn: any(named: 'runDoneOn'),
          workouts: captureAny(named: 'workouts'),
          time: captureAny(named: 'time'),
          enabled: captureAny(named: 'enabled'),
        )).captured;

    expect(args.whereType<Mesocycle>().single.id, 'm1');
    expect(args.whereType<List<Workout>>().single.map((w) => w.id), ['w1']);
    expect(args.whereType<TimeOfDay>().single,
        const TimeOfDay(hour: 16, minute: 30));
    expect(args.whereType<bool>().single, isTrue);
  });

  test('a second reschedule waits for the one in progress', () async {
    final first = Completer<void>();
    var calls = 0;
    when(rescheduleCall).thenAnswer((_) => ++calls == 1 ? first.future : Future.value());
    final notifier = container.read(mesocyclesProvider.notifier);

    final a = notifier.reschedule();
    final b = notifier.reschedule();
    await pumpEventQueue();
    final callsWhileFirstRunning = calls;
    first.complete();
    await Future.wait([a, b]);

    expect(callsWhileFirstRunning, 1);
    expect(calls, 2);
  });

  test('a failed reschedule does not block the next one', () async {
    var calls = 0;
    when(rescheduleCall).thenAnswer(
        (_) async => ++calls == 1 ? throw StateError('boom') : null);
    final notifier = container.read(mesocyclesProvider.notifier);

    await expectLater(notifier.reschedule(), throwsStateError);
    await notifier.reschedule();

    expect(calls, 2);
  });

  test('import saves only unseen runs', () async {
    runRepo.store['hc_1'] = buildRunSession(id: 'hc_1');
    stubFetch(['hc_1', 'hc_2']);

    final added = await container.read(runsProvider.notifier).importFromHealthConnect();

    expect(added, 1);
    expect(runRepo.store.keys, containsAll(['hc_1', 'hc_2']));
  });

  test('overlapping imports fetch only once', () async {
    final notifier = container.read(runsProvider.notifier);

    await Future.wait([
      notifier.importFromHealthConnect(),
      notifier.importFromHealthConnect(),
    ]);

    verify(fetchCall).called(1);
  });

  test('resume imports without asking for permission, then reschedules', () async {
    stubFetch(['hc_1']);

    await container.read(runsProvider.notifier).syncOnResume();
    await pumpEventQueue(); // The reschedule finishes after the change.

    verifyInOrder([
      () => health.fetchRuns(since: any(named: 'since'),
          requestPermission: false,
          skip: any(named: 'skip')),
      rescheduleCall,
    ]);
    expect(runRepo.store.containsKey('hc_1'), isTrue);
  });

  test('resume still reschedules when the import fails', () async {
    when(() => health.fetchRuns(
          since: any(named: 'since'),
          requestPermission: any(named: 'requestPermission'),
        skip: any(named: 'skip'),
        )).thenThrow(const HealthServiceException('unavailable'));

    await container.read(runsProvider.notifier).syncOnResume();
    await pumpEventQueue(); // The reschedule finishes after the change.

    verify(rescheduleCall).called(1);
  });

  List<dynamic> fetchArgs() => verify(() => health.fetchRuns(
        since: captureAny(named: 'since'),
        requestPermission: captureAny(named: 'requestPermission'),
        skip: captureAny(named: 'skip'),
      )).captured;

  int daysBack(List<dynamic> args) =>
      DateTime.now().difference(args.whereType<DateTime>().single).inDays;

  test('a deleted Health Connect run is not imported again', () async {
    stubFetch(['hc_1']);
    final notifier = container.read(runsProvider.notifier);
    await notifier.importFromHealthConnect();
    await notifier.deleteRun('hc_1');

    await notifier.importFromHealthConnect();

    expect(runRepo.store, isEmpty);
  });

  test('known and deleted runs are skipped before their metrics are read', () async {
    runRepo.store['hc_known'] = buildRunSession(id: 'hc_known');
    final notifier = container.read(runsProvider.notifier);
    await notifier.deleteRun('hc_deleted');

    await notifier.importFromHealthConnect();

    final skip = fetchArgs().whereType<bool Function(String)>().single;
    expect(['hc_known', 'hc_deleted', 'hc_new'].map(skip), [true, true, false]);
  });

  test('a manual sync looks back 90 days', () async {
    await container.read(runsProvider.notifier).importFromHealthConnect();

    expect(daysBack(fetchArgs()), 90);
  });

  test('a resume sync looks back 7 days', () async {
    await container.read(runsProvider.notifier).syncOnResume();

    expect(daysBack(fetchArgs()), 7);
  });

  test('a manual sync during a silent import still asks for permission', () async {
    final notifier = container.read(runsProvider.notifier);

    await Future.wait([
      notifier.importFromHealthConnect(requestPermission: false),
      notifier.importFromHealthConnect(),
    ]);

    expect(fetchArgs().whereType<bool>(), [false, true]);
  });

  test('a resume that imports a run reschedules once', () async {
    stubFetch(['hc_1']);

    await container.read(runsProvider.notifier).syncOnResume();
    await pumpEventQueue(); // The reschedule finishes after the change.

    verify(rescheduleCall).called(1);
  });
}
