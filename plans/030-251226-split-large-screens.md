# 030: Split the four large screens

## Progress

- [x] PR 1: Fix stale values on exercise cards (#76, plan 028)
- [x] PR 2: Fix double save and exit sheet in the workout session (#78, plan 029)
- [x] PR 3: Move the create-workout widgets into their own files (#80)
- [x] PR 4: Move the create-workout form logic into `WorkoutDraft` (#81)
- [x] PR 5: Move the insights logic into `domain/insights` (#82)
- [x] PR 6: Move the insights widgets into their own files (#83)
- [x] PR 7: Move the workout-session views into their own files (#87)
- [x] PR 8: Move the calendar sheets into their own files

## Context

This plan covers finding 2 in `auditor_findings.md`. It is based on `main` at `e8d576c`.
Line numbers refer to that commit. PRs 1 and 2 have since been merged.

| File | Lines now | Target (estimate) | Line coverage from its own widget test |
|---|---|---|---|
| `create_workout.dart` | 1,723 | ~350 | 72% |
| `insights_screen.dart` | 1,348 | ~350 | 95% |
| `workout_session_screen.dart` | 1,318 | ~480 | 64% |
| `calendar_screen.dart` | 1,001 | ~250 | 83% |

Baseline with Flutter 3.50.1: `flutter analyze` has 0 issues and `flutter test` has 518 passing.

## Bugs found while reading the code

I reproduced each one with a temporary widget test. They are fixed first, so the later PRs only move code.

1. **Wrong values after removing an exercise from a superset.** Group A (5 reps) and B (12 reps),
   then remove A. B's card shows 5 reps. The stored value is still 12.
   Cause: the card copies its values into `State`, and its key is the position (`'${superset.id}-$ei'`, line 266).
2. **Same bug in the warm-up list.** Those cards have no key (line 465).
3. **The last set can be saved twice.** Tapping "Set complete" again while the save is running creates a
   second `WorkoutSession`. `_finishWorkout` has no guard. Since #73, `saveSession` also waits for the
   reminder reschedule, so the save takes longer. How long it takes on your phone: (unverified).
4. **Timers keep running behind the "Exit workout?" sheet.** If the last timed hold ends while the sheet is
   open, `pushReplacement` replaces the sheet instead of the session screen. The finished session screen
   stays underneath the complete screen.

## Decisions

- **Folders:** widgets used by one screen go in `lib/presentation/widgets/<screen>/`. Shared widgets stay in `widgets/`.
- **Public classes, not `part` files.** Tests can then use `find.byType`. Today `create_workout_test.dart`
  finds `_ExerciseSlotCard` by its name as a string (lines 170 and 195).
- **Move PRs do not change behaviour.** Missing tests are added first, and must pass on the old code.

### Where I disagree with the review

- **Do not merge the two exercise cards into one widget.** They are less alike than the review says. Only the slot
  card has weight, category and superset styling, and it sets `reps = 0` when timed. The warm-up card does not.
  One widget would need a flag for each difference. Share the small parts instead (PR 3).
- **Do not use a Riverpod notifier for the create-workout form.** One screen uses this state, and the cards edit
  the `Exercise` objects directly. A plain class is enough, and can be unit tested.
- **Do not extract the session timers.** After PR 7 they are about 250 lines in one place. They depend on
  audio, vibration, wakelock and `mounted`. Extract them only when a feature needs to change them.

## PR 1: `fix: show the right values after removing an exercise`

- Slot card: change the key to `ObjectKey(superset.exercises[ei])`.
- Warm-up card: add `key: ObjectKey(ex)` on the `Padding` in the list.
- **Tests first:** remove the first of two exercises, in a superset and in the warm-up list. Expect the
  remaining card to show its own reps.

I tried this change in a temporary copy. The new tests and the existing `create_workout_test.dart` passed.

## PR 2: `fix: prevent duplicate session saves`

- Add an `_isFinishing` flag. Return early from `_finishSet`, `_skipSet`, `_finishWorkout` and `_handleBackPressed`.
  Clear the flag if the save throws, so the user can try again.
- Cancel the rest and hold timers before showing the exit sheet. Restart the active one if the sheet is
  dismissed and the user had not paused.
- **Tests first:** two taps on the last set save one session with one set. A hold does not finish while the
  sheet is open, and continues after the sheet is dismissed.

I tried this change too, without the reset on a failed save. The new tests and the existing `workout_session_screen_test.dart` passed.

## PR 3: `refactor: split create_workout widgets into files`

| Moves | To |
|---|---|
| `WorkoutPreviewScreen`, `_SetRow`, `_SetRowTile` | `presentation/workout_preview_screen.dart` |
| `WarmupExerciseCard` | `widgets/create_workout/warmup_exercise_card.dart` |
| `_ExerciseSlotCard` | `widgets/create_workout/exercise_slot_card.dart` |
| `_SupersetFieldsRow`, `_LinkRow` | `widgets/create_workout/superset_rows.dart` |
| `_ExerciseNameField`, `_IconSwatch` | `widgets/create_workout/` (one file each) |
| `_PickerField` | `widgets/picker_field.dart` |

Duplicates to merge:
- `_PickerField` is the same widget as `_TappableField` in `workout_start_preview_screen.dart`. Use one for both.
- `_fmtDuration` is in both files. Replace it with `formatClock(d.inSeconds)`.
- The timed/reps chip is in both cards. Extract it as one small widget.

**Tests first:** ungroup, the timed/reps toggle on both card types, adding a warm-up exercise, sets and rest
pickers, editing an existing workout (keeps its id), and a timed set in the preview.

## PR 4: `refactor: extract WorkoutDraft from CreateWorkoutScreen`

New `lib/domain/workout_draft.dart`, a plain class that holds the name, icon, exercises and warm-up:
- `WorkoutDraft.from(Workout?)`: the deep copy now in `initState` (lines 32-77).
- `addExercise`, `removeExercise`, `groupWithNext`, `ungroupAt`, `reorder`, `addWarmup`, `removeWarmup`.
- `validationError()`: the three checks in `_goToPreview`.
- `build()`: returns the `Workout`.

The screen calls these inside `setState`. Also move the name/icon and warm-up parts of `build` into two widgets.

**Tests first:** `test/domain/workout_draft_test.dart`. Include one that checks that editing a draft does not
change the original workout.

## PR 5: `refactor: move insights logic to domain`

| Moves | To |
|---|---|
| `Verdict`, `VerdictKind`, `computeVerdict` and its text helpers | `domain/insights/verdict.dart` |
| `windowStartFor`, `rankedLiftsForWindow`, `_bucketStartsFor` | `domain/insights/ranked_lifts.dart` |
| `_recordsForExercise` | `domain/insights/personal_records.dart` |
| `_setsForExercise` | `domain/insights/strength_progress.dart` |

- `ranked_lifts.dart` imports `schedule_logic`. This keeps `strength_progress.dart` free of it, as plan 022 requires.
- Move the existing unit tests for these functions out of `insights_screen_test.dart` to `test/domain/insights/`.
- The doc comment for `rankedLiftsForWindow` currently sits above `_bucketStartsFor` (line 140). Put it back.

## PR 6: `refactor: split insights widgets into files`

To `widgets/insights/`:
- `verdict_section.dart`
- `lift_ledger.dart` (with `_DumbbellRowPainter` and its constants)
- `weekly_sets_card.dart`
- `running_cards.dart` (`_RunThisWeekStrip`, `_DistanceCard`, `_PaceTrendCard`, `fmtPace`)
- `insights_common.dart` (`_SectionLabel`, `_RowLink`, `_EmptyState`, `fmtCount`)

Move the cache fields and `_sync` (lines 211-341) into a plain `InsightsCache` class. Pass `now` and the selected
window and run type as arguments. Do not convert it to providers in this PR: the cache also resets when the day or
week changes, and a provider would not do that by itself.

**Tests first:** the cache returns the same list for the same input, and recomputes when the day or week changes.

## PR 7: `refactor: split workout session views into files`

To `widgets/workout_session/`, as stateless widgets that take values and callbacks:
- `countdown_view.dart`, `exercise_view.dart` (with `_BigNumber`), `rest_view.dart`, `hold_view.dart`
- `exit_workout_sheet.dart` (from `_showExitDialog`)

Other moves:
- `_RingPainter` goes to `widgets/timer_ring.dart`. `_WarmupRingPainter` in `warmup_screen.dart` draws the same ring, so use one.
- Exercise number, set number and superset detection go to `domain/session_progress.dart` as pure functions.
- `fmtSec` in the rest view becomes `formatClock`. Keep `_fmtElapsed`: it shows `05:00`, not `5:00`.

The screen keeps the timers, sound, saving and navigation.

**Tests first:** this screen has the lowest coverage. Add tests for the hold view, rest reaching zero, +15s and −15s,
the exit sheet (save and discard), back during the countdown, a superset with no rest, and an empty workout.

## PR 8: `refactor: split calendar sheets into files`

| Moves | To |
|---|---|
| `_showDaySheet`, `_formatDate` | `widgets/calendar/day_sheet.dart` |
| `_confirmEarlyRest`, `_showSetCurrentWeekSheet` | `widgets/calendar/week_sheets.dart` |
| `_WeekBanner`, `_NoMesoState` | `widgets/calendar/` (one file each) |

Inside `day_sheet.dart`, split the sheet into workout actions, planned run and logged runs.

**Main risk:** the buttons that change data close the sheet first, then use `ref`. This works because `ref` belongs to the screen.
A `ConsumerWidget` sheet would use its own `ref` after it closes, and Riverpod 3.5 throws an error for that.
Keep the actions as callbacks passed in from the screen.

**Tests first:** move a workout, reset to scheduled, move, clear and reset a run, a completed session in the sheet, and
"Log a run".

## Order, and why

1. **PRs 1-2 first:** they fix bugs users can see, and they are small.
2. **PRs 3-4 next:** `create_workout.dart` is the largest file and has the most duplicate code.
3. **PRs 5-6:** low risk, because this screen has the best tests.
4. **PR 7:** needs the most new tests.
5. **PR 8 last:** it has the `ref` risk. It is also simpler if finding 3 (`dateKey`) is merged before it.

PR 2 must come before PR 7, PR 1 before PR 3, PR 3 before PR 4, and PR 5 before PR 6. The four screens do not depend on each other.

The review advises against one refactor sprint, and I agree. I recommend doing PRs 1-3 now, and the others
when you next change that screen.

## Not in this plan

- The date-key function (finding 3).
- One shared bottom-sheet handle. It is repeated in 11 files, so it needs its own PR.
- The other `_SectionLabel` copies in `record_run_screen.dart`, `mesocycle_setup_screen.dart` and `lift_detail_screen.dart`.
- `mesocycle_setup_screen.dart`. The review mentions it, but it is 721 lines and not one of the four.

## Verification for each PR

- `flutter analyze` and `flutter test` are green.
- Move PRs: compare with `git diff --color-moved`. Only imports, class names and passed-in values should differ.
- On your phone: PR 2 and PR 7 need one full workout with a timed hold, because tests do not cover sound, vibration
  or the screen staying on.
