import 'package:fitness_planner/domain/models/logged_set.dart';
import 'package:fitness_planner/domain/models/superset.dart';

// Where the user is in a workout. Exercises are told apart by name, so that
// the sets of one exercise count together when a superset alternates them.

/// The 1-based number of the exercise at [index], in the order in which the
/// exercises first appear.
int exerciseNumberAt(List<WorkoutSlot> sequence, int index) =>
    _exerciseNames(sequence).toList().indexOf(sequence[index].name) + 1;

int exerciseCountOf(List<WorkoutSlot> sequence) => _exerciseNames(sequence).length;

int setCountOf(List<WorkoutSlot> sequence, String name) =>
    sequence.where((s) => s.name == name).length;

/// The 1-based number of the next set of the exercise [name]. Skipped sets
/// count too.
int nextSetNumber(List<LoggedSet> logged, String name) =>
    logged.where((l) => l.exerciseName == name).length + 1;

Set<String> _exerciseNames(List<WorkoutSlot> sequence) =>
    {for (final slot in sequence) slot.name};
