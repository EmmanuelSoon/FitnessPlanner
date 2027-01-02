import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/logged_set.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/session_progress.dart';

void main() {
  Superset group(List<String> names, {required int sets}) => Superset(
        exercises: [
          for (final name in names) Exercise(name: name, reps: 5, sets: 1, restTime: Duration.zero),
        ],
        sets: sets,
        restAfterSet: Duration.zero,
      );

  // Squat, Curl, Dip, Curl, Dip.
  final sequence = Workout(
    id: 'w1',
    name: 'Test',
    exercises: [
      group(['Squat'], sets: 1),
      group(['Curl', 'Dip'], sets: 2),
    ],
  ).generateWorkoutSequence();

  LoggedSet logged(String name, {bool skipped = false}) => LoggedSet(
        exerciseName: name,
        targetReps: 5,
        targetWeight: 0,
        actualReps: 5,
        actualWeight: 0,
        skipped: skipped,
      );

  test('exerciseNumberAt() keeps the number of an exercise in later rounds', () {
    final numbers = [for (var i = 0; i < sequence.length; i++) exerciseNumberAt(sequence, i)];

    expect(numbers, [1, 2, 3, 2, 3]);
  });

  test('exerciseCountOf() counts each exercise once', () {
    expect(exerciseCountOf(sequence), 3);
  });

  test('setCountOf() counts the sets of one exercise', () {
    expect(setCountOf(sequence, 'Curl'), 2);
  });

  test('nextSetNumber() is 1 before any set of the exercise', () {
    expect(nextSetNumber([logged('Squat')], 'Curl'), 1);
  });

  test('nextSetNumber() counts skipped sets', () {
    expect(nextSetNumber([logged('Curl', skipped: true), logged('Dip')], 'Curl'), 2);
  });
}
