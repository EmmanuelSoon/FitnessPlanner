import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPicker;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/presentation/create_workout.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/exercise_slot_card.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/icon_swatch.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/superset_rows.dart';
import 'package:fitness_planner/presentation/widgets/picker_field.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/models/workout_icons.dart';

import '../support/app_fakes.dart';
import '../support/fake_repositories.dart';
import '../support/pump_app.dart';

Future<void> _addExerciseByTyping(WidgetTester tester, String name) async {
  await tester.tap(find.text('Add exercise'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), name);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Use "$name"'));
  await tester.pumpAndSettle();
}

/// Drives a long-press-then-drag gesture: holds still long enough to satisfy
/// [ReorderableDelayedDragStartListener]'s long-press recognizer, then moves.
Future<void> _longPressDrag(
  WidgetTester tester,
  Finder finder,
  Offset moveBy,
) async {
  final gesture = await tester.startGesture(tester.getCenter(finder));
  await tester.pump(const Duration(milliseconds: 600));
  await gesture.moveBy(moveBy);
  await tester.pump(const Duration(milliseconds: 50));
  await gesture.moveBy(moveBy);
  await tester.pump(const Duration(milliseconds: 50));
  await gesture.up();
  await tester.pumpAndSettle();
}

Exercise _exercise(String name, int reps) =>
    Exercise(name: name, reps: reps, sets: 1, restTime: Duration.zero);

/// Finds [value] inside a REPS picker field.
Finder _repsFieldShowing(String value) => find.descendant(
      of: find.ancestor(
        of: find.text('REPS'),
        matching: find.byType(PickerField),
      ),
      matching: find.text(value),
    );

/// Finds the total [value] in the same row as the section title [title].
Finder _sectionTotal(String title, String value) => find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(Row)),
      matching: find.text(value),
    );

Exercise _timedExercise(String name, Duration duration) => Exercise(
      name: name,
      reps: 0,
      sets: 1,
      restTime: Duration.zero,
      timedDuration: duration,
    );

/// A saved workout with one group per entry of [groups].
Workout _workout({
  List<List<Exercise>> groups = const [],
  List<Exercise> warmup = const [],
}) =>
    Workout(
      id: 'w1',
      name: 'Push Day',
      exercises: [
        for (final (i, exercises) in groups.indexed)
          Superset(
            id: 's$i',
            exercises: exercises,
            sets: 3,
            restAfterSet: const Duration(seconds: 60),
          ),
      ],
      warmup: warmup,
    );

Future<void> _expandWarmup(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.expand_more_rounded));
  await tester.pumpAndSettle();
}

/// Opens the picker behind [value] and moves its first wheel on by one.
Future<void> _pickNext(WidgetTester tester, String value) async {
  await tester.tap(find.text(value));
  await tester.pumpAndSettle();
  await tester.drag(find.byType(CupertinoPicker).first, const Offset(0, -44));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

Future<void> _openPreview(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.check_rounded));
  await tester.pumpAndSettle();
}

void main() {
  late AppFakes fakes;
  late FakeWorkoutRepository fakeRepo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakes = AppFakes();
    fakeRepo = fakes.workouts;
  });

  Future<void> pumpCreateWorkout(WidgetTester tester, {Workout? existingWorkout}) => pumpApp(
        tester,
        CreateWorkoutScreen(existingWorkout: existingWorkout),
        container: fakes.container(),
      );

  Future<Workout> saveFromPreview(WidgetTester tester) async {
    await _openPreview(tester);
    await tester.tap(find.text('Save workout'));
    await tester.pumpAndSettle();
    return fakeRepo.store.values.single;
  }

  testWidgets('shows a validation error when saving without a workout name', (tester) async {
    await pumpCreateWorkout(tester);

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pump();

    expect(find.text('Please enter a workout name'), findsOneWidget);
  });

  testWidgets('shows a validation error when an exercise has no name', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');

    // Add a blank-named exercise via "Type my own" with nothing typed.
    await tester.tap(find.text('Add exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type my own'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pump();

    expect(find.text('All exercises must have a name'), findsOneWidget);
  });

  testWidgets('saves a workout with a superset and returns to the list', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');

    await _addExerciseByTyping(tester, 'Exercise A');
    await _addExerciseByTyping(tester, 'Exercise B');

    // Group the two single-exercise supersets together.
    await tester.tap(find.text('Group with next'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pumpAndSettle();

    // On the preview screen: superset badge shown, save persists.
    expect(find.text('SUPERSET'), findsWidgets);
    await tester.tap(find.text('Save workout'));
    await tester.pumpAndSettle();

    expect(fakeRepo.store, hasLength(1));
    final saved = fakeRepo.store.values.single;
    expect(saved.name, 'Push Day');
    expect(saved.exercises, hasLength(1));
    expect(saved.exercises.single.exercises.map((e) => e.name), ['Exercise A', 'Exercise B']);
    // Default weight (bodyweight) is optional — never set, defaults to 0.
    expect(saved.exercises.single.exercises.every((e) => e.weight == 0), isTrue);

    // Back on CreateWorkoutScreen (the root route in this test).
    expect(find.text('New workout'), findsOneWidget);
  });

  testWidgets('drag-and-drop reorders standalone exercises', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');

    await _addExerciseByTyping(tester, 'Exercise A');
    await _addExerciseByTyping(tester, 'Exercise B');
    await _addExerciseByTyping(tester, 'Exercise C');

    // Drag "Exercise A" down past "Exercise B" so the order becomes B, A, C.
    await _longPressDrag(tester, find.text('Exercise A'), const Offset(0, 150));

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save workout'));
    await tester.pumpAndSettle();

    final saved = fakeRepo.store.values.single;
    expect(
      saved.exercises.map((s) => s.exercises.single.name),
      ['Exercise B', 'Exercise A', 'Exercise C'],
    );
  });

  testWidgets('dragging a superset group moves it as a unit', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');

    await _addExerciseByTyping(tester, 'Exercise A');
    await _addExerciseByTyping(tester, 'Exercise B');
    await _addExerciseByTyping(tester, 'Exercise C');

    // Group A and B into a superset, then drag that group below C.
    await tester.tap(find.text('Group with next').first);
    await tester.pumpAndSettle();

    await _longPressDrag(tester, find.text('Exercise A'), const Offset(0, 320));

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save workout'));
    await tester.pumpAndSettle();

    final saved = fakeRepo.store.values.single;
    expect(saved.exercises, hasLength(2));
    expect(saved.exercises[0].exercises.map((e) => e.name), ['Exercise C']);
    expect(
      saved.exercises[1].exercises.map((e) => e.name),
      ['Exercise A', 'Exercise B'],
    );
  });

  testWidgets('every exercise row shows the same fields, and SETS/REST render once per group', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');

    await _addExerciseByTyping(tester, 'Exercise A');
    await _addExerciseByTyping(tester, 'Exercise B');
    await _addExerciseByTyping(tester, 'Exercise C');

    // Group B and C into a superset; A stays standalone.
    await tester.tap(find.text('Group with next').last);
    await tester.pumpAndSettle();

    final cards = find.byType(ExerciseSlotCard);
    expect(cards, findsNWidgets(3));

    // Every exercise row shows REPS and WEIGHT, uniformly, and never SETS/REST.
    for (final card in tester.widgetList(cards)) {
      final cardFinder = find.byWidget(card);
      expect(find.descendant(of: cardFinder, matching: find.text('REPS')), findsOneWidget);
      expect(find.descendant(of: cardFinder, matching: find.text('WEIGHT')), findsOneWidget);
      expect(find.descendant(of: cardFinder, matching: find.text('SETS')), findsNothing);
      expect(find.descendant(of: cardFinder, matching: find.text('REST')), findsNothing);
    }

    // SETS/REST render once per group: standalone A + superset (B, C) = 2 groups.
    expect(find.text('SETS'), findsNWidgets(2));
    expect(find.text('REST'), findsNWidgets(2));
  });

  testWidgets('the "EXERCISES" section label aligns to the same left edge as the exercise cards', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');
    await _addExerciseByTyping(tester, 'Exercise A');

    final label = tester.getTopLeft(find.text('EXERCISES')).dx;
    final card = tester.getTopLeft(find.byType(ExerciseSlotCard)).dx;

    expect(label, card);
  });

  testWidgets('the icon picker wraps onto a second row once there are more icons than fit on one line', (tester) async {
    await pumpCreateWorkout(tester);

    final firstRowTop = tester.getTopLeft(find.byIcon(Icons.fitness_center_rounded)).dy;
    final wrappedTop = tester.getTopLeft(find.byIcon(Icons.bolt_rounded)).dy;

    expect(wrappedTop, greaterThan(firstRowTop));
  });

  testWidgets('every icon in the catalog is selectable in the icon picker', (tester) async {
    await pumpCreateWorkout(tester);

    for (final icon in kWorkoutIcons.values) {
      expect(find.byIcon(icon), findsOneWidget);
    }
  });

  testWidgets('picking an exercise from the library defaults its category chip', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');

    await tester.tap(find.text('Add exercise'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bench Press');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bench Press').last);
    await tester.pumpAndSettle();

    expect(find.text('Chest'), findsOneWidget);
  });

  testWidgets('manually tagging a category via the picker overrides the auto-detected group on save', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');
    await _addExerciseByTyping(tester, 'Custom Move');

    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Legs'));
    await tester.pumpAndSettle();

    expect(find.text('Legs'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save workout'));
    await tester.pumpAndSettle();

    final saved = fakeRepo.store.values.single;
    expect(saved.exercises.single.exercises.single.category, 'Legs');
  });

  testWidgets('a manually tagged category is preserved when a different exercise template is later applied', (tester) async {
    await pumpCreateWorkout(tester);
    await tester.enterText(find.byType(TextField).first, 'Push Day');
    await _addExerciseByTyping(tester, 'Custom Move');

    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Legs'));
    await tester.pumpAndSettle();

    // Re-open the exercise name field and pick a different library template,
    // whose own category ("Chest") must not silently overwrite the manual tag.
    await tester.tap(find.text('Custom Move'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bench Press');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bench Press').last);
    await tester.pumpAndSettle();

    expect(find.text('Legs'), findsOneWidget);
  });

  testWidgets('removing the first exercise of a superset leaves the next card showing its own reps', (tester) async {
    final workout = Workout(
      id: 'w1',
      name: 'Push Day',
      exercises: [
        Superset(
          exercises: [_exercise('Exercise A', 5), _exercise('Exercise B', 17)],
          sets: 3,
          restAfterSet: const Duration(seconds: 60),
        ),
      ],
    );
    await pumpCreateWorkout(tester, existingWorkout: workout);

    final removeButton = find.byIcon(Icons.close_rounded).first;
    await tester.ensureVisible(removeButton);
    await tester.pumpAndSettle();
    await tester.tap(removeButton);
    await tester.pumpAndSettle();

    expect(find.text('Exercise A'), findsNothing);
    expect(_repsFieldShowing('17'), findsOneWidget);
    expect(_sectionTotal('EXERCISES', '1'), findsOneWidget);
  });

  testWidgets('removing the first warm-up exercise leaves the next card showing its own reps', (tester) async {
    final workout = Workout(
      id: 'w1',
      name: 'Push Day',
      exercises: [],
      warmup: [_exercise('Warm-up A', 5), _exercise('Warm-up B', 17)],
    );
    await pumpCreateWorkout(tester, existingWorkout: workout);
    await tester.tap(find.byIcon(Icons.expand_more_rounded));
    await tester.pumpAndSettle();

    final removeButton = find.byIcon(Icons.close_rounded).first;
    await tester.ensureVisible(removeButton);
    await tester.pumpAndSettle();
    await tester.tap(removeButton);
    await tester.pumpAndSettle();

    expect(find.text('Warm-up A'), findsNothing);
    expect(_repsFieldShowing('17'), findsOneWidget);
  });

  testWidgets('ungrouping splits a superset into two groups that keep its sets and rest', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(groups: [
        [_exercise('Exercise A', 5), _exercise('Exercise B', 17)],
      ]),
    );

    await tester.tap(find.text('Ungroup'));
    await tester.pumpAndSettle();
    expect(find.byType(SupersetFieldsRow), findsNWidgets(2));
    expect(find.text('Ungroup'), findsNothing);

    final saved = await saveFromPreview(tester);
    expect(
      saved.exercises.map((s) => (s.exercises.single.name, s.sets, s.restAfterSet.inSeconds)),
      [('Exercise A', 3, 60), ('Exercise B', 3, 60)],
    );
  });

  testWidgets('the chip on an exercise card switches it between reps and timed', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(groups: [
        [_exercise('Exercise A', 5)],
      ]),
    );

    await tester.tap(find.text('🔢 Reps'));
    await tester.pumpAndSettle();
    expect(find.text('DURATION'), findsOneWidget);
    expect(find.text('REPS'), findsNothing);
    expect(find.text('0:30'), findsOneWidget);

    await tester.tap(find.text('⏱ Timed'));
    await tester.pumpAndSettle();
    expect(find.text('DURATION'), findsNothing);
    expect(find.text('REPS'), findsOneWidget);
  });

  testWidgets('an exercise switched to timed is saved with a duration', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(groups: [
        [_exercise('Exercise A', 5)],
      ]),
    );

    await tester.tap(find.text('🔢 Reps'));
    await tester.pumpAndSettle();

    final saved = await saveFromPreview(tester);
    final exercise = saved.exercises.single.exercises.single;
    expect((exercise.timedDuration, exercise.reps), (const Duration(seconds: 30), 0));
  });

  testWidgets('an exercise switched to reps is saved without a duration', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(groups: [
        [_timedExercise('Exercise A', const Duration(seconds: 45))],
      ]),
    );

    await tester.tap(find.text('⏱ Timed'));
    await tester.pumpAndSettle();

    final saved = await saveFromPreview(tester);
    expect(saved.exercises.single.exercises.single.timedDuration, isNull);
  });

  testWidgets('the chip on a warm-up card switches it between timed and reps', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(
        warmup: [_timedExercise('Warm-up A', const Duration(seconds: 45))],
      ),
    );
    await _expandWarmup(tester);
    expect(find.text('0:45'), findsOneWidget);

    await tester.tap(find.text('⏱ Timed'));
    await tester.pumpAndSettle();
    expect(find.text('REPS'), findsOneWidget);
    expect(find.text('DURATION'), findsNothing);

    await tester.tap(find.text('🔢 Reps'));
    await tester.pumpAndSettle();
    expect(find.text('REPS'), findsNothing);
    expect(find.text('DURATION'), findsOneWidget);
  });

  testWidgets('a warm-up card switched to reps is saved without a duration', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(
        groups: [[_exercise('Squat', 6)]],
        warmup: [_timedExercise('Warm-up A', const Duration(seconds: 45))],
      ),
    );
    await _expandWarmup(tester);

    await tester.tap(find.text('⏱ Timed'));
    await tester.pumpAndSettle();

    final saved = await saveFromPreview(tester);
    expect(saved.warmup.single.timedDuration, isNull);
  });

  testWidgets('a warm-up card switched to timed is saved with a duration', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(
        groups: [[_exercise('Squat', 6)]],
        warmup: [_exercise('Warm-up A', 5)],
      ),
    );
    await _expandWarmup(tester);

    await tester.tap(find.text('🔢 Reps').first);
    await tester.pumpAndSettle();

    final saved = await saveFromPreview(tester);
    expect(saved.warmup.single.timedDuration, const Duration(seconds: 30));
  });

  testWidgets('adding a warm-up exercise adds a blank timed card that can be named', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(
        groups: [[_exercise('Squat', 6)]],
        warmup: [_exercise('Warm-up A', 5)],
      ),
    );
    await _expandWarmup(tester);

    await tester.tap(find.text('Add warm-up exercise'));
    await tester.pumpAndSettle();
    expect(find.text('0:30'), findsOneWidget);

    await tester.tap(find.text('Exercise name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Warm-up B');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use "Warm-up B"'));
    await tester.pumpAndSettle();

    final saved = await saveFromPreview(tester);
    expect(saved.warmup.map((e) => e.name), ['Warm-up A', 'Warm-up B']);
  });

  testWidgets('the warm-up total follows adding and removing an exercise', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(warmup: [_exercise('Warm-up A', 5)]),
    );
    await _expandWarmup(tester);
    expect(_sectionTotal('WARM-UP', '1'), findsOneWidget);

    await tester.tap(find.text('Add warm-up exercise'));
    await tester.pumpAndSettle();
    expect(_sectionTotal('WARM-UP', '2'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pumpAndSettle();
    expect(_sectionTotal('WARM-UP', '1'), findsOneWidget);
  });

  testWidgets('tapping the warm-up header again closes the list', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(warmup: [_exercise('Warm-up A', 5)]),
    );
    expect(find.text('Warm-up A'), findsNothing);

    await tester.tap(find.text('WARM-UP'));
    await tester.pumpAndSettle();
    expect(find.text('Warm-up A'), findsOneWidget);
    expect(find.byIcon(Icons.expand_less_rounded), findsOneWidget);

    await tester.tap(find.text('WARM-UP'));
    await tester.pumpAndSettle();
    expect(find.text('Warm-up A'), findsNothing);
    expect(find.byIcon(Icons.expand_more_rounded), findsOneWidget);
  });

  testWidgets('the SETS and REST pickers update the field and the saved group', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(groups: [
        [_exercise('Exercise A', 5)],
      ]),
    );

    await _pickNext(tester, '3');
    await _pickNext(tester, '1:00');
    expect(find.text('4'), findsOneWidget);
    expect(find.text('2:00'), findsOneWidget);

    final group = (await saveFromPreview(tester)).exercises.single;
    expect((group.sets, group.restAfterSet), (4, const Duration(minutes: 2)));
  });

  testWidgets('editing an existing workout saves the change under the same id', (tester) async {
    final original = _workout(groups: [
      [_exercise('Exercise A', 5)],
    ]);
    fakeRepo.store[original.id] = original;
    await pumpCreateWorkout(tester, existingWorkout: original);

    await tester.enterText(find.byType(TextField).first, 'Pull Day');

    final saved = await saveFromPreview(tester);
    expect((saved.id, saved.name), ('w1', 'Pull Day'));
  });

  testWidgets('saving an existing workout without changes keeps all of it', (tester) async {
    final original = Workout(
      id: 'w1',
      name: 'Push Day',
      icon: 'hiit',
      exercises: _workout(groups: [
        [_exercise('Exercise A', 5), _timedExercise('Exercise B', const Duration(seconds: 45))],
        [_exercise('Exercise C', 12)],
      ]).exercises,
      warmup: [_exercise('Warm-up A', 5)],
    );
    await pumpCreateWorkout(tester, existingWorkout: original);

    final saved = await saveFromPreview(tester);

    expect(saved.toJson(), original.toJson());
  });

  testWidgets('the chosen icon is highlighted and saved', (tester) async {
    await pumpCreateWorkout(tester, existingWorkout: _workout(groups: [[_exercise('Squat', 6)]]));

    await tester.tap(find.byIcon(Icons.bolt_rounded));
    await tester.pumpAndSettle();
    final selected = tester
        .widgetList<IconSwatch>(find.byType(IconSwatch))
        .where((swatch) => swatch.selected);
    expect(selected.map((swatch) => swatch.icon), [Icons.bolt_rounded]);

    expect((await saveFromPreview(tester)).icon, 'hiit');
  });

  testWidgets('picking a timed exercise from the library adds a timed card', (tester) async {
    await pumpCreateWorkout(tester, existingWorkout: _workout());

    await tester.tap(find.text('Add exercise'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Plank');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plank').last);
    await tester.pumpAndSettle();

    expect(find.text('DURATION'), findsOneWidget);
    expect(find.text('REPS'), findsNothing);
  });

  testWidgets('the preview shows a timed set as a hold', (tester) async {
    await pumpCreateWorkout(
      tester,
      existingWorkout: _workout(groups: [
        [_timedExercise('Plank', const Duration(seconds: 45))],
      ]),
    );

    await _openPreview(tester);

    expect(find.text('3 × 45s hold'), findsOneWidget);
    expect(find.text('45s'), findsNWidgets(3));
    expect(find.text(' reps'), findsNothing);
  });

  group('switching between timed and reps', () {
    Future<void> tapChip(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('and back keeps the reps', (tester) async {
      await pumpCreateWorkout(tester, existingWorkout: _workout(groups: [[_exercise('Squat', 6)]]));

      await tapChip(tester, '🔢 Reps');
      await tapChip(tester, '⏱ Timed');

      expect(_repsFieldShowing('6'), findsOneWidget);
    });

    testWidgets('and back saves the reps', (tester) async {
      await pumpCreateWorkout(tester, existingWorkout: _workout(groups: [[_exercise('Squat', 6)]]));

      await tapChip(tester, '🔢 Reps');
      await tapChip(tester, '⏱ Timed');
      final saved = await saveFromPreview(tester);

      expect(saved.exercises.single.exercises.single.reps, 6);
    });

    testWidgets('and back keeps the reps of a warm-up exercise', (tester) async {
      await pumpCreateWorkout(
        tester,
        existingWorkout: _workout(
          groups: [[_timedExercise('Plank', const Duration(seconds: 45))]],
          warmup: [_exercise('Arm Circles', 15)],
        ),
      );
      await _expandWarmup(tester);

      await tapChip(tester, '🔢 Reps');
      await tester.tap(find.text('⏱ Timed').first);
      await tester.pumpAndSettle();

      expect(_repsFieldShowing('15'), findsOneWidget);
    });

    testWidgets('keeps the duration while the warm-up section is opened', (tester) async {
      await pumpCreateWorkout(
        tester,
        existingWorkout: _workout(groups: [[_timedExercise('Plank', const Duration(seconds: 45))]]),
      );
      await tapChip(tester, '⏱ Timed');

      await _expandWarmup(tester);
      await tapChip(tester, '🔢 Reps');

      expect(find.text('0:45'), findsOneWidget);
    });

    testWidgets('keeps the duration when a long warm-up pushes the card off the screen', (tester) async {
      await pumpCreateWorkout(
        tester,
        existingWorkout: _workout(
          groups: [[_timedExercise('Plank', const Duration(seconds: 45))]],
          warmup: [
            for (var i = 0; i < 20; i++) _timedExercise('W$i', const Duration(seconds: 20)),
          ],
        ),
      );
      await tapChip(tester, '⏱ Timed');

      await _expandWarmup(tester);
      await tester.tap(find.byIcon(Icons.expand_less_rounded));
      await tester.pumpAndSettle();
      await tapChip(tester, '🔢 Reps');

      expect(find.text('0:45'), findsOneWidget);
    });
  });

  group('swapping a library exercise for Squat', () {
    Future<void> swap(WidgetTester tester, {required String category}) async {
      final bench = _exercise('Bench Press', 8)..category = category;
      await pumpCreateWorkout(tester, existingWorkout: _workout(groups: [[bench]]));

      await tester.tap(find.text('Bench Press'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Squat');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squat').last);
      await tester.pumpAndSettle();
    }

    testWidgets("takes the new exercise's muscle group", (tester) async {
      await swap(tester, category: 'Chest');

      expect(find.text('Legs'), findsOneWidget);
    });

    testWidgets('keeps a muscle group the user chose', (tester) async {
      await swap(tester, category: 'Arms');

      expect(find.text('Arms'), findsOneWidget);
    });
  });

  group('reps and duration of a card that is built again', () {
    Future<void> tapText(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text).first);
      await tester.tap(find.text(text).first);
      await tester.pumpAndSettle();
    }

    Future<void> link(WidgetTester tester) async {
      await tester.ensureVisible(find.byIcon(Icons.link_rounded).first);
      await tester.tap(find.byIcon(Icons.link_rounded).first);
      await tester.pumpAndSettle();
    }

    testWidgets('linking a superset keeps the reps of a card on timed', (tester) async {
      await pumpCreateWorkout(
        tester,
        existingWorkout: _workout(groups: [[_exercise('Row', 12)], [_exercise('Squat', 6)]]),
      );
      await tester.ensureVisible(find.text('🔢 Reps').last);
      await tester.tap(find.text('🔢 Reps').last);
      await tester.pumpAndSettle();

      await link(tester);
      await tapText(tester, '⏱ Timed');

      expect(_repsFieldShowing('6'), findsOneWidget);
    });

    testWidgets('linking a superset keeps the duration of a card on reps', (tester) async {
      await pumpCreateWorkout(
        tester,
        existingWorkout: _workout(groups: [
          [_timedExercise('Hang', const Duration(seconds: 20))],
          [_timedExercise('Plank', const Duration(seconds: 45))],
        ]),
      );
      await tester.ensureVisible(find.text('⏱ Timed').last);
      await tester.tap(find.text('⏱ Timed').last);
      await tester.pumpAndSettle();

      await link(tester);
      await tapText(tester, '🔢 Reps');

      expect(find.text('0:45'), findsOneWidget);
    });

    testWidgets('closing the warm-up keeps the duration of a card on reps', (tester) async {
      await pumpCreateWorkout(
        tester,
        existingWorkout: _workout(
          warmup: [_timedExercise('Arm Circles', const Duration(seconds: 45))],
        ),
      );
      await _expandWarmup(tester);
      await tapText(tester, '⏱ Timed');

      await tapText(tester, 'WARM-UP');
      await _expandWarmup(tester);
      await tapText(tester, '🔢 Reps');

      expect(find.text('0:45'), findsOneWidget);
    });
  });

  group('typing another name for Bench Press', () {
    Future<void> rename(WidgetTester tester, String name, {required String category}) async {
      final bench = _exercise('Bench Press', 8)..category = category;
      await pumpCreateWorkout(tester, existingWorkout: _workout(groups: [[bench]]));

      await tester.tap(find.text('Bench Press'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), name);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use "$name"'));
      await tester.pumpAndSettle();
    }

    testWidgets('removes its muscle group', (tester) async {
      await rename(tester, 'Sled Push', category: 'Chest');

      expect(find.text('Category'), findsOneWidget);
    });

    testWidgets('keeps a muscle group the user chose', (tester) async {
      await rename(tester, 'Sled Push', category: 'Arms');

      expect(find.text('Arms'), findsOneWidget);
    });

    testWidgets("takes the library's muscle group for a name in the library", (tester) async {
      await rename(tester, 'bulgarian split-squat', category: 'Chest');

      expect(find.text('Legs'), findsOneWidget);
    });
  });
}
