import 'package:fitness_planner/domain/models/default_warmup.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/exercise_library.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';

/// What an exercise card shows that its [Exercise] can't hold: the reps while
/// it is timed, the duration while it uses reps, and who chose the category.
class ExerciseCardValues {
  int reps;
  Duration duration;

  /// Whether the user chose the category, so that another exercise name
  /// doesn't replace it. That isn't stored for a saved exercise, so there a
  /// category other than the library's counts as chosen.
  bool categoryChosen;

  ExerciseCardValues._of(Exercise e)
    : reps = e.reps,
      duration = e.timedDuration ?? const Duration(seconds: 30),
      categoryChosen =
          e.category != null && e.category != libraryCategoryOf(e.name);
}

/// The workout being created or edited, before it is saved.
///
/// The screen edits the [Exercise] and [Superset] objects in here directly.
/// Exercise cards are keyed by their [Exercise] object, so no operation may
/// replace one with a copy. Groups are keyed by [Superset.id], so a group's id
/// must stay the same and be unique.
class WorkoutDraft {
  final String? _existingId;
  String name;
  String? icon; // key into kWorkoutIcons
  final List<Superset> exercises;
  final List<Exercise> warmup;
  final Map<Exercise, ExerciseCardValues> _cardValues = Map.identity();

  WorkoutDraft._({
    this._existingId,
    this.name = '',
    this.icon,
    required this.exercises,
    required this.warmup,
  });

  /// A draft of [existing], or of a new workout with the default warm-up.
  factory WorkoutDraft.from(Workout? existing) {
    if (existing == null) {
      return WorkoutDraft._(exercises: [], warmup: createDefaultWarmup());
    }
    return WorkoutDraft._(
      existingId: existing.id,
      name: existing.name,
      icon: existing.icon,
      // Deep-copy each superset so edits don't mutate the cached Workout.
      exercises: existing.exercises
          .map(
            (s) => Superset(
              id: s.id,
              exercises: s.exercises.map(_copyExercise).toList(),
              sets: s.sets,
              restAfterSet: s.restAfterSet,
            ),
          )
          .toList(),
      warmup: existing.warmup.map(_copyExercise).toList(),
    );
  }

  static Exercise _copyExercise(Exercise e) => Exercise(
    name: e.name,
    reps: e.reps,
    sets: e.sets,
    restTime: e.restTime,
    weight: e.weight,
    timedDuration: e.timedDuration,
    category: e.category,
  );

  /// Kept here and not in the card: linking a superset or closing the warm-up
  /// builds a new card for the same exercise.
  ExerciseCardValues cardValuesOf(Exercise e) =>
      _cardValues.putIfAbsent(e, () => ExerciseCardValues._of(e));

  // ─── Exercises ───────────────────────────────────────────────────────

  /// Adds an exercise at the end, in a group of its own.
  void addExercise({String name = '', bool isTimed = false, String? category}) {
    exercises.add(
      Superset(
        exercises: [
          Exercise(
            name: name,
            reps: isTimed ? 0 : 10,
            sets: 1,
            restTime: Duration.zero,
            weight: 0,
            timedDuration: isTimed ? const Duration(seconds: 30) : null,
            category: category,
          ),
        ],
        sets: 3,
        restAfterSet: const Duration(seconds: 60),
      ),
    );
  }

  /// Removes an exercise, and its group too if it was the only one in it.
  void removeExercise(int supersetIdx, int exIdx) {
    final s = exercises[supersetIdx];
    if (s.exercises.length == 1) {
      exercises.removeAt(supersetIdx);
    } else {
      s.exercises.removeAt(exIdx);
    }
  }

  /// Merges superset[supersetIdx] and superset[supersetIdx+1] into one group.
  void groupWithNext(int supersetIdx) {
    final current = exercises[supersetIdx];
    final next = exercises[supersetIdx + 1];
    current.exercises.addAll(next.exercises);
    exercises.removeAt(supersetIdx + 1);
  }

  /// Splits superset[supersetIdx] at [afterExIdx]:
  /// exercises[0..afterExIdx] stay; exercises[afterExIdx+1..] become a new superset.
  void ungroupAt(int supersetIdx, int afterExIdx) {
    final s = exercises[supersetIdx];
    final after = s.exercises.sublist(afterExIdx + 1);
    s.exercises.removeRange(afterExIdx + 1, s.exercises.length);
    exercises.insert(
      supersetIdx + 1,
      Superset(exercises: after, sets: s.sets, restAfterSet: s.restAfterSet),
    );
  }

  /// Moves the whole superset group at [oldIndex] to [newIndex] (groups
  /// reorder as a unit; exercises inside a group stay together).
  void reorder(int oldIndex, int newIndex) {
    final item = exercises.removeAt(oldIndex);
    exercises.insert(newIndex, item);
  }

  // ─── Warm-up ─────────────────────────────────────────────────────────

  void addWarmup() {
    warmup.add(
      Exercise(
        name: '',
        reps: 0,
        sets: 1,
        restTime: Duration.zero,
        timedDuration: const Duration(seconds: 30),
      ),
    );
  }

  void removeWarmup(int index) => warmup.removeAt(index);

  // ─── Result ──────────────────────────────────────────────────────────

  /// The first problem that stops this from being saved, or null if it's ready.
  String? validationError() {
    if (name.trim().isEmpty) return 'Please enter a workout name';
    if (exercises.isEmpty) return 'Please add at least one exercise';
    if (exercises.any((s) => s.exercises.any((e) => e.name.trim().isEmpty))) {
      return 'All exercises must have a name';
    }
    if (warmup.any((e) => e.name.trim().isEmpty)) {
      return 'All warm-up exercises must have a name';
    }
    return null;
  }

  /// The workout as it is now. An existing one keeps its id; a new one gets a
  /// new id from the current time on every call.
  Workout build() => Workout(
    id: _existingId ?? DateTime.now().millisecondsSinceEpoch.toString(),
    name: name.trim(),
    exercises: List.of(exercises),
    warmup: List.of(warmup),
    icon: icon,
  );
}
