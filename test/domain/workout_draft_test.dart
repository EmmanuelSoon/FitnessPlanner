import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/domain/models/default_warmup.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/workout_draft.dart';

Exercise _exercise(String name) =>
    Exercise(name: name, reps: 5, sets: 1, restTime: Duration.zero);

/// An exercise with a value in every field.
Exercise _fullExercise(String name) => Exercise(
      name: name,
      reps: 7,
      sets: 2,
      restTime: const Duration(seconds: 15),
      weight: 42.5,
      timedDuration: const Duration(seconds: 45),
      category: 'Legs',
    );

Superset _group(String id, List<String> names) => Superset(
      id: id,
      exercises: names.map(_exercise).toList(),
      sets: 4,
      restAfterSet: const Duration(seconds: 90),
    );

Workout _workout({List<Superset>? groups, List<Exercise>? warmup}) => Workout(
      id: 'w1',
      name: 'Push Day',
      icon: 'hiit',
      exercises: groups ?? [_group('s1', ['A', 'B', 'C']), _group('s2', ['D'])],
      warmup: warmup,
    );

List<List<String>> _names(WorkoutDraft draft) => [
      for (final s in draft.exercises) [for (final e in s.exercises) e.name],
    ];

/// The exercise objects themselves, in order, to check that none was copied.
List<Exercise> _instances(WorkoutDraft draft) =>
    [for (final s in draft.exercises) ...s.exercises];

Matcher _sameInstances(List<Object> expected) =>
    equals([for (final e in expected) same(e)]);

void main() {
  group('from', () {
    test('a new draft is empty apart from the default warm-up', () {
      final draft = WorkoutDraft.from(null);

      expect((draft.name, draft.icon, draft.exercises.length), ('', null, 0));
      expect(
        draft.warmup.map((e) => e.toJson()),
        createDefaultWarmup().map((e) => e.toJson()),
      );
    });

    test('copies every field of an existing workout', () {
      final original = _workout(
        groups: [
          Superset(
            id: 's1',
            exercises: [_fullExercise('A'), _exercise('B')],
            sets: 4,
            restAfterSet: const Duration(seconds: 90),
          ),
        ],
        warmup: [_fullExercise('W')],
      );

      expect(WorkoutDraft.from(original).build().toJson(), original.toJson());
    });

    test('an existing workout without a warm-up stays without one', () {
      expect(WorkoutDraft.from(_workout()).warmup, isEmpty);
    });

    test('editing the draft does not change the original workout', () {
      final original = _workout(warmup: [_exercise('W1'), _exercise('W2')]);
      final before = original.toJson().toString();
      final draft = WorkoutDraft.from(original);

      draft
        ..name = 'Pull Day'
        ..icon = 'core';
      draft.exercises.first
        ..sets = 9
        ..restAfterSet = Duration.zero;
      for (final e in [..._instances(draft), ...draft.warmup]) {
        e
          ..name = 'changed'
          ..reps = 99
          ..weight = 99
          ..timedDuration = const Duration(seconds: 99)
          ..category = 'Core';
      }
      draft
        ..removeExercise(0, 0)
        ..ungroupAt(0, 0)
        ..groupWithNext(1)
        ..reorder(0, 1)
        ..addExercise(name: 'new')
        ..removeWarmup(0)
        ..addWarmup();

      expect(original.toJson().toString(), before);
    });
  });

  group('addExercise', () {
    test('adds a reps exercise as its own group at the end', () {
      final draft = WorkoutDraft.from(_workout())
        ..addExercise(name: 'E', category: 'Chest');

      final group = draft.exercises.last;
      expect(_names(draft), [['A', 'B', 'C'], ['D'], ['E']]);
      expect((group.sets, group.restAfterSet), (3, const Duration(seconds: 60)));
      expect(group.exercises.single.toJson(), Exercise(
        name: 'E',
        reps: 10,
        sets: 1,
        restTime: Duration.zero,
        category: 'Chest',
      ).toJson());
    });

    test('adds a timed exercise with 30 seconds and no reps', () {
      final draft = WorkoutDraft.from(null)
        ..addExercise(name: 'Plank', isTimed: true, category: 'Core');

      final group = draft.exercises.single;
      expect((group.sets, group.restAfterSet), (3, const Duration(seconds: 60)));
      expect(group.exercises.single.toJson(), Exercise(
        name: 'Plank',
        reps: 0,
        sets: 1,
        restTime: Duration.zero,
        timedDuration: const Duration(seconds: 30),
        category: 'Core',
      ).toJson());
    });
  });

  group('removeExercise', () {
    test('removes one exercise and keeps the rest of its group', () {
      final draft = WorkoutDraft.from(_workout());
      final [a, _, c, d] = _instances(draft);

      draft.removeExercise(0, 1);

      expect(_names(draft), [['A', 'C'], ['D']]);
      expect(_instances(draft), _sameInstances([a, c, d]));
    });

    test('removes the whole group when it held one exercise', () {
      final draft = WorkoutDraft.from(_workout())..removeExercise(1, 0);

      expect(_names(draft), [['A', 'B', 'C']]);
    });
  });

  group('groupWithNext', () {
    test('moves the next group into this one, which keeps its id, sets and rest', () {
      final draft = WorkoutDraft.from(_workout(groups: [
        _group('s1', ['A']),
        Superset(
          id: 's2',
          exercises: [_exercise('B')],
          sets: 1,
          restAfterSet: Duration.zero,
        ),
        _group('s3', ['C']),
      ]));
      final first = draft.exercises.first;
      final instances = _instances(draft);

      draft.groupWithNext(0);

      expect(_names(draft), [['A', 'B'], ['C']]);
      expect(draft.exercises.first, same(first));
      expect(
        (first.id, first.sets, first.restAfterSet),
        ('s1', 4, const Duration(seconds: 90)),
      );
      expect(_instances(draft), _sameInstances(instances));
    });
  });

  group('ungroupAt', () {
    test('splits after the given exercise into a new group with the same sets and rest', () {
      final draft = WorkoutDraft.from(_workout());
      final first = draft.exercises.first;
      final instances = _instances(draft);

      draft.ungroupAt(0, 0);

      final added = draft.exercises[1];
      expect(_names(draft), [['A'], ['B', 'C'], ['D']]);
      expect(draft.exercises.first, same(first));
      expect((added.sets, added.restAfterSet), (4, const Duration(seconds: 90)));
      expect(added.id, isNot('s1'));
      expect(_instances(draft), _sameInstances(instances));
    });
  });

  group('reorder', () {
    WorkoutDraft threeGroups() => WorkoutDraft.from(_workout(groups: [
          _group('s1', ['A', 'B']),
          _group('s2', ['C']),
          _group('s3', ['D']),
        ]));

    test('moves a group down as a unit', () {
      final draft = threeGroups();
      final [s1, s2, s3] = draft.exercises;

      draft.reorder(0, 2);

      expect(draft.exercises, _sameInstances([s2, s3, s1]));
    });

    test('moves a group up as a unit', () {
      final draft = threeGroups();
      final [s1, s2, s3] = draft.exercises;

      draft.reorder(2, 0);

      expect(draft.exercises, _sameInstances([s3, s1, s2]));
    });
  });

  group('warm-up', () {
    test('addWarmup adds a blank 30-second exercise at the end', () {
      final draft = WorkoutDraft.from(_workout(warmup: [_exercise('W1')]));
      final first = draft.warmup.single;

      draft.addWarmup();

      expect(draft.warmup.length, 2);
      expect(draft.warmup.first, same(first));
      expect(draft.warmup.last.toJson(), Exercise(
        name: '',
        reps: 0,
        sets: 1,
        restTime: Duration.zero,
        timedDuration: const Duration(seconds: 30),
      ).toJson());
    });

    test('removeWarmup removes the exercise at the index', () {
      final draft = WorkoutDraft.from(
        _workout(warmup: [_exercise('W1'), _exercise('W2'), _exercise('W3')]),
      );
      final [w1, _, w3] = draft.warmup;

      draft.removeWarmup(1);

      expect(draft.warmup, _sameInstances([w1, w3]));
    });
  });

  group('validationError', () {
    const noName = 'Please enter a workout name';
    const noExerciseName = 'All exercises must have a name';
    const noWarmupName = 'All warm-up exercises must have a name';

    WorkoutDraft draftWith({
      String name = 'Push Day',
      String exercise = 'A',
      String warmup = 'W',
    }) =>
        WorkoutDraft.from(_workout(
          groups: [_group('s1', ['first', exercise])],
          warmup: [_exercise('first'), _exercise(warmup)],
        ))
          ..name = name;

    test('is null when everything has a name', () {
      expect(draftWith().validationError(), isNull);
    });

    test('is null without a warm-up', () {
      final draft = WorkoutDraft.from(_workout(warmup: []));

      expect(draft.validationError(), isNull);
    });

    test('needs at least one exercise', () {
      final draft = WorkoutDraft.from(_workout(groups: []));

      expect(draft.validationError(), 'Please add at least one exercise');
    });

    test('a blank name counts as missing in all three checks', () {
      expect(draftWith(name: '  ').validationError(), noName);
      expect(draftWith(exercise: '  ').validationError(), noExerciseName);
      expect(draftWith(warmup: '  ').validationError(), noWarmupName);
    });

    test('checks the workout name first, then exercises, then the warm-up', () {
      final draft = draftWith(name: '', exercise: '', warmup: '');
      expect(draft.validationError(), noName);

      draft.name = 'Push Day';
      expect(draft.validationError(), noExerciseName);

      draft.exercises.single.exercises.last.name = 'A';
      expect(draft.validationError(), noWarmupName);
    });
  });

  group('build', () {
    test('trims the name and uses the chosen icon', () {
      final draft = WorkoutDraft.from(null)
        ..name = '  Leg Day '
        ..icon = 'core';

      final workout = draft.build();

      expect((workout.name, workout.icon), ('Leg Day', 'core'));
    });

    test('keeps the id of an existing workout', () {
      expect(WorkoutDraft.from(_workout()).build().id, 'w1');
    });

    test('gives a new workout the time it was built as its id', () {
      final draft = WorkoutDraft.from(null);

      final before = DateTime.now().millisecondsSinceEpoch;
      final id = int.parse(draft.build().id);
      final after = DateTime.now().millisecondsSinceEpoch;

      expect(id, inInclusiveRange(before, after));
    });

    test('later adding or removing in the draft leaves the built workout alone', () {
      final draft = WorkoutDraft.from(_workout(warmup: [_exercise('W')]));
      final workout = draft.build();

      draft
        ..addExercise(name: 'E')
        ..removeWarmup(0);

      expect((workout.exercises.length, workout.warmup.length), (2, 1));
    });
  });
}
