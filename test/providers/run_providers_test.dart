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
import 'package:fitness_planner/domain/models/day_override.dart';
import 'package:fitness_planner/domain/models/planned_run.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/providers/mesocycle_providers.dart';
import 'package:fitness_planner/providers/reminder_provider.dart';
import 'package:fitness_planner/providers/run_providers.dart';
import 'package:fitness_planner/providers/workout_providers.dart';
import 'package:fitness_planner/services/notification_service.dart';

import '../support/app_fakes.dart';
import '../support/fake_repositories.dart';
import '../support/fixtures.dart';

class MockNotificationService extends Mock implements NotificationService {}

DayOverride? _fallbackOverrideFn(DateTime d) => null;
PlannedRun? _fallbackPlannedRunFn(DateTime d) => null;
bool _fallbackWorkoutDoneFn(DateTime d, String workoutId) => false;
bool _fallbackRunDoneFn(DateTime d) => false;

void main() {
  late FakeRunRepository fakeRepo;
  late MockNotificationService mockNotificationService;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(_fallbackOverrideFn);
    registerFallbackValue(_fallbackPlannedRunFn);
    registerFallbackValue(_fallbackWorkoutDoneFn);
    registerFallbackValue(_fallbackRunDoneFn);
    registerFallbackValue(<Workout>[]);
    registerFallbackValue(const TimeOfDay(hour: 0, minute: 0));
  });

  void verifyRescheduled({int times = 1}) {
    verify(() => mockNotificationService.rescheduleAll(
          meso: any(named: 'meso'),
          overrideForDate: any(named: 'overrideForDate'),
          plannedRunForDate: any(named: 'plannedRunForDate'),
          workoutDoneOn: any(named: 'workoutDoneOn'),
          runDoneOn: any(named: 'runDoneOn'),
          workouts: any(named: 'workouts'),
          time: any(named: 'time'),
          enabled: any(named: 'enabled'),
        )).called(times);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fakeRepo = FakeRunRepository();
    mockNotificationService = MockNotificationService();
    when(() => mockNotificationService.rescheduleAll(
          meso: any(named: 'meso'),
          overrideForDate: any(named: 'overrideForDate'),
          plannedRunForDate: any(named: 'plannedRunForDate'),
          workoutDoneOn: any(named: 'workoutDoneOn'),
          runDoneOn: any(named: 'runDoneOn'),
          workouts: any(named: 'workouts'),
          time: any(named: 'time'),
          enabled: any(named: 'enabled'),
        )).thenAnswer((_) async {});

    container = ProviderContainer(overrides: [
      runRepositoryProvider.overrideWithValue(fakeRepo),
      sessionRepositoryProvider.overrideWithValue(FakeSessionRepository()),
      mesocycleRepositoryProvider.overrideWithValue(FakeMesocycleRepository()),
      overrideRepositoryProvider.overrideWithValue(FakeOverrideRepository()),
      runOverrideRepositoryProvider.overrideWithValue(FakeRunOverrideRepository()),
      workoutRepositoryProvider.overrideWithValue(FakeWorkoutRepository()),
      notificationServiceProvider.overrideWithValue(mockNotificationService),
    ]);

    // Warm up everything rescheduling reads synchronously, so
    // the mutations below don't silently skip the reschedule.
    await container.read(reminderProvider.future);
    await container.read(activeMesoIdProvider.future);
    await container.read(workoutsProvider.future);
    await container.read(mesocyclesProvider.future);
  });

  tearDown(() => container.dispose());

  test('build() loads the current runs from the repository', () async {
    fakeRepo.store['r1'] = buildRunSession(id: 'r1');

    final result = await container.read(runsProvider.future);

    expect(result.map((r) => r.id), ['r1']);
  });

  test('saveRun() persists to the repository and updates state', () async {
    await container.read(runsProvider.future);

    await container.read(runsProvider.notifier).saveRun(buildRunSession(id: 'r1'));

    expect(fakeRepo.store.containsKey('r1'), isTrue);
    expect(container.read(runsProvider).value?.map((r) => r.id), ['r1']);
  });

  test('saveRun() reschedules reminders so today\'s can be skipped', () async {
    await container.read(runsProvider.future);

    await container.read(runsProvider.notifier).saveRun(buildRunSession(id: 'r1'));
    await pumpEventQueue(); // The reschedule finishes after the change.

    verifyRescheduled();
  });

  test('deleteRun() removes from the repository and updates state', () async {
    fakeRepo.store['r1'] = buildRunSession(id: 'r1');
    await container.read(runsProvider.future);

    await container.read(runsProvider.notifier).deleteRun('r1');

    expect(fakeRepo.store.containsKey('r1'), isFalse);
    expect(container.read(runsProvider).value, isEmpty);
  });

  test('deleteRun() reschedules reminders so today\'s can be restored', () async {
    fakeRepo.store['r1'] = buildRunSession(id: 'r1');
    await container.read(runsProvider.future);

    await container.read(runsProvider.notifier).deleteRun('r1');
    await pumpEventQueue(); // The reschedule finishes after the change.

    verifyRescheduled();
  });

  group('when rescheduling reminders fails', () {
    late AppFakes fakes;
    late ProviderContainer container;

    setUp(() {
      fakes = AppFakes()
        ..runs.store['r1'] = buildRunSession(id: 'r1')
        ..notifications.error = Exception('reminders failed');
      container = fakes.container();
    });

    test('saveRun() succeeds', () async {
      await expectLater(
        container.read(runsProvider.notifier).saveRun(buildRunSession(id: 'r2')),
        completes,
      );
    });

    test('deleteRun() succeeds', () async {
      await expectLater(container.read(runsProvider.notifier).deleteRun('r1'), completes);
    });

    test('syncOnResume() succeeds', () async {
      await expectLater(container.read(runsProvider.notifier).syncOnResume(), completes);
    });
  });
}
