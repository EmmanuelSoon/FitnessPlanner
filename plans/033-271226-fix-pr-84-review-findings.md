# Plan 033: Fix the review findings of PR 84

## Context
The review of #84 found seven bugs and one test to split. #84 was merged before they were fixed, so they ship separately.

## Changes
1. **"LAST TIME" after a switch between timed and reps.** Keep the newest timed set and the newest reps set of each exercise, and show the one that matches how the exercise is set up now.
2. **Health Connect access without workouts.** The request succeeds when any one type is allowed. Check access to workouts alone. On Android the plugin answers that with true or false.
3. **Insights after a new week starts.** Use `clockProvider` and rebuild when the app resumes. Lift details use the time that the screen shows.
4. **Reps and duration lost when a card is built again.** Keep them in the draft, for exercise and warm-up cards.
5. **A typed exercise name keeps the old muscle group.** Take the library's, or none, unless the user chose the group.
6. **Pace card with only runs without a distance.** Say that, instead of "No runs logged".
7. **A reps set in a timed lift shows "0s".** Show its reps.
8. **One test checked two things.** Split it.

No change: a day that was set to a deleted workout goes back to the weekly plan.

## Verification
- A failing test first for each bug. `flutter analyze` and `flutter test` are green.
- Phone: in Health Connect, allow heart rate but not exercise, then tap Sync.
