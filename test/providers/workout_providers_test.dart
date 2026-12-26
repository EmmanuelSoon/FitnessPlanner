import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/providers/workout_providers.dart';
import 'package:fitness_planner/domain/models/day_override.dart';
import 'package:fitness_planner/providers/mesocycle_providers.dart';

import '../support/app_fakes.dart';
import '../support/fake_repositories.dart';
import '../support/fixtures.dart';

void main() {
  late FakeWorkoutRepository fakeRepo;
  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final fakes = AppFakes();
    fakeRepo = fakes.workouts;
    container = fakes.container();
  });

  test('build() loads the current workouts from the repository', () async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1');

    final result = await container.read(workoutsProvider.future);

    expect(result.map((w) => w.id), ['w1']);
  });

  test('saveWorkout() persists to the repository and updates state', () async {
    await container.read(workoutsProvider.future);

    await container.read(workoutsProvider.notifier).saveWorkout(buildWorkout(id: 'w1'));

    expect(fakeRepo.store.containsKey('w1'), isTrue);
    expect(container.read(workoutsProvider).value?.map((w) => w.id), ['w1']);
  });

  test('deleteWorkout() removes from the repository and updates state', () async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1');
    await container.read(workoutsProvider.future);

    await container.read(workoutsProvider.notifier).deleteWorkout('w1');

    expect(fakeRepo.store.containsKey('w1'), isFalse);
    expect(container.read(workoutsProvider).value, isEmpty);
  });

  group('with a plan', () {
    late AppFakes fakes;
    late ProviderContainer container;

    setUp(() {
      SharedPreferences.setMockInitialValues({'active_mesocycle_id': 'm1'});
      fakes = AppFakes()
        ..workouts.store['w1'] = buildWorkout(id: 'w1', name: 'Push Day')
        ..workouts.store['w2'] = buildWorkout(id: 'w2', name: 'Pull Day');
      for (final id in ['m1', 'm2']) {
        fakes.mesocycles.store[id] = buildMesocycle(id: id)
            .copyWith(weekdayWorkouts: {1: 'w1', 2: null, 3: 'w2', 5: 'w1'});
      }
      container = fakes.container();
    });

    Future<void> deletePushDay() async {
      await container.read(workoutsProvider.notifier).deleteWorkout('w1');
      await pumpEventQueue(); // The reschedule finishes after the delete.
    }

    for (final id in ['m1', 'm2']) {
      test('deleting a workout makes its weekdays rest days in plan $id, and keeps the others', () async {
        await deletePushDay();

        expect(fakes.mesocycles.store[id]!.weekdayWorkouts, {1: null, 2: null, 3: 'w2', 5: null});
      });
    }

    test('the open plan shows the change', () async {
      await container.read(mesocyclesProvider.future);
      await container.read(activeMesoIdProvider.future);

      await deletePushDay();

      expect(container.read(activeMesocycleProvider)!.weekdayWorkouts[1], isNull);
    });

    test('deleting a workout removes the days set to it, and keeps other day changes', () async {
      await fakes.overrides.save(buildDayOverride(
          date: DateTime(2026, 1, 6), kind: OverrideKind.setWorkout, workoutId: 'w1'));
      await fakes.overrides.save(buildDayOverride(
          date: DateTime(2026, 1, 7), kind: OverrideKind.setWorkout, workoutId: 'w2'));
      await fakes.overrides.save(buildDayOverride(date: DateTime(2026, 1, 8)));

      await deletePushDay();

      expect(fakes.overrides.store.values.map((o) => o.date.day), [7, 8]);
    });

    test('deleting a workout keeps the sessions logged with it', () async {
      fakes.sessions.store['ws1'] = buildWorkoutSession(workoutId: 'w1');

      await deletePushDay();

      expect(fakes.sessions.store.keys, ['ws1']);
    });

    test('deleting a workout refreshes the reminders', () async {
      await deletePushDay();

      expect(fakes.notifications.reschedules.last.workoutNames, ['Pull Day']);
    });

    test('renaming a workout refreshes the reminders', () async {
      await container
          .read(workoutsProvider.notifier)
          .saveWorkout(buildWorkout(id: 'w1', name: 'Chest Day'));
      await pumpEventQueue();

      expect(fakes.notifications.reschedules.last.workoutNames, contains('Chest Day'));
    });
  });
}
