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
import 'package:fitness_planner/providers/session_providers.dart';
import 'package:fitness_planner/providers/workout_providers.dart';
import 'package:fitness_planner/services/notification_service.dart';

import '../support/fake_repositories.dart';
import '../support/fixtures.dart';

class MockNotificationService extends Mock implements NotificationService {}

DayOverride? _fallbackOverrideFn(DateTime d) => null;
PlannedRun? _fallbackPlannedRunFn(DateTime d) => null;
bool _fallbackWorkoutDoneFn(DateTime d, String workoutId) => false;
bool _fallbackRunDoneFn(DateTime d) => false;

void main() {
  late FakeSessionRepository fakeRepo;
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
    fakeRepo = FakeSessionRepository();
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
      sessionRepositoryProvider.overrideWithValue(fakeRepo),
      runRepositoryProvider.overrideWithValue(FakeRunRepository()),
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

  test('build() loads the current sessions from the repository', () async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1');

    final result = await container.read(sessionsProvider.future);

    expect(result.map((s) => s.id), ['ws1']);
  });

  test('saveSession() persists to the repository and updates state', () async {
    await container.read(sessionsProvider.future);

    await container.read(sessionsProvider.notifier).saveSession(buildWorkoutSession(id: 'ws1'));

    expect(fakeRepo.store.containsKey('ws1'), isTrue);
    await pumpEventQueue(); // The reload finishes after the save.
    expect(container.read(sessionsProvider).value?.map((s) => s.id), ['ws1']);
  });

  test('saveSession() reschedules reminders so today\'s can be skipped', () async {
    await container.read(sessionsProvider.future);

    await container.read(sessionsProvider.notifier).saveSession(buildWorkoutSession(id: 'ws1'));
    await pumpEventQueue(); // The reschedule finishes after the save.

    verifyRescheduled();
  });

  test('saveSession() succeeds when rescheduling reminders fails', () async {
    await container.read(sessionsProvider.future);
    when(() => mockNotificationService.rescheduleAll(
          meso: any(named: 'meso'),
          overrideForDate: any(named: 'overrideForDate'),
          plannedRunForDate: any(named: 'plannedRunForDate'),
          workoutDoneOn: any(named: 'workoutDoneOn'),
          runDoneOn: any(named: 'runDoneOn'),
          workouts: any(named: 'workouts'),
          time: any(named: 'time'),
          enabled: any(named: 'enabled'),
        )).thenAnswer((_) async => throw Exception('reminders failed'));

    await expectLater(
      container.read(sessionsProvider.notifier).saveSession(buildWorkoutSession(id: 'ws1')),
      completes,
    );
  });

  test('deleteSession() removes from the repository and updates state', () async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1');
    await container.read(sessionsProvider.future);

    await container.read(sessionsProvider.notifier).deleteSession('ws1');

    expect(fakeRepo.store.containsKey('ws1'), isFalse);
    expect(container.read(sessionsProvider).value, isEmpty);
  });

  test('deleteSession() reschedules reminders so today\'s can be restored', () async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1');
    await container.read(sessionsProvider.future);

    await container.read(sessionsProvider.notifier).deleteSession('ws1');
    await pumpEventQueue(); // The reschedule finishes after the change.

    verifyRescheduled();
  });

  test('deleteSession() succeeds when rescheduling reminders fails', () async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1');
    await container.read(sessionsProvider.future);
    when(() => mockNotificationService.rescheduleAll(
          meso: any(named: 'meso'),
          overrideForDate: any(named: 'overrideForDate'),
          plannedRunForDate: any(named: 'plannedRunForDate'),
          workoutDoneOn: any(named: 'workoutDoneOn'),
          runDoneOn: any(named: 'runDoneOn'),
          workouts: any(named: 'workouts'),
          time: any(named: 'time'),
          enabled: any(named: 'enabled'),
        )).thenAnswer((_) async => throw Exception('reminders failed'));

    await expectLater(
      container.read(sessionsProvider.notifier).deleteSession('ws1'),
      completes,
    );
  });
}
