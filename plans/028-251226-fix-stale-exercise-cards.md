# 028 — Fix stale values on exercise cards after a removal

## Bug

In the create workout screen, remove the first exercise from a superset or from the warm-up list. The next card then shows the removed exercise's reps. The stored values are correct, so only the display is wrong.

## Root cause

`_ExerciseSlotCard` and `WarmupExerciseCard` (`lib/presentation/create_workout.dart`) copy their values into `State`. The slot card's key is its position (`'${superset.id}-$ei'`), and the warm-up card has no key. After a removal, Flutter reuses the removed card's `State` for the next exercise.

## Fix

- Slot card: `key: ObjectKey(superset.exercises[ei])`.
- Warm-up list: `key: ObjectKey(ex)` on the `Padding` that wraps the card.

## Tests

Two regression tests in `test/widgets/create_workout_test.dart`, written first. Each removes the first of two exercises and expects the remaining card to show its own reps: one in a superset, one in the warm-up list.

## Verification

- `flutter analyze` and `flutter test` are green.
