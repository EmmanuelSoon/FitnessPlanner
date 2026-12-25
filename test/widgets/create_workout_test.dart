import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/data/workout_repository.dart';
import 'package:fitness_planner/presentation/create_workout.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/models/workout_icons.dart';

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
        matching: find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_PickerField',
        ),
      ),
      matching: find.text(value),
    );

void main() {
  late FakeWorkoutRepository fakeRepo;

  setUp(() {
    fakeRepo = FakeWorkoutRepository();
  });

  Future<void> pumpCreateWorkout(WidgetTester tester, {Workout? existingWorkout}) => pumpApp(
        tester,
        CreateWorkoutScreen(existingWorkout: existingWorkout),
        overrides: [workoutRepositoryProvider.overrideWithValue(fakeRepo)],
      );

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

    final cards = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_ExerciseSlotCard',
    );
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
    final card = tester.getTopLeft(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == '_ExerciseSlotCard'),
    ).dx;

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
}
