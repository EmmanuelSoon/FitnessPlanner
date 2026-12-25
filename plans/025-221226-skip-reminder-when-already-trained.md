# Plan 025: Skip the daily reminder when you've already trained


## Context
Reminders are local notifications scheduled with the OS up to 21 days ahead (`NotificationService.rescheduleAll`, `lib/services/notification_service.dart:65`). When one fires, none of the app's code runs, so the app can't check anything at that moment. The only way to skip a reminder is to cancel or rewrite it before it fires. Today:
- `rescheduleAll` decides whether to remind using only the plan (`workoutIdForDate` and `plannedRunForDate`). It never looks at logged sessions or runs.
- The schedule refreshes when the app starts or resumes (`main.dart:75`) and when the meso, overrides or reminder settings change. Saving a workout or run does **not** refresh it. So if you finish today's workout before the reminder time, it still fires.

Outcome: if today's planned training is already logged, today's reminder is cancelled. On combo days it is rewritten to cover only what's left.

## Agreed rules
- **Strength:** done when a `WorkoutSession` that day has `workoutId` == the **scheduled** workout for that day. A different workout doesn't count.
- **Partial saves count:** any saved session counts, whatever its `completed` flag. This matches how the calendar marks days.
- **Combo days:** remind only for what's left. If lifting is done and the run isn't, the reminder becomes "Time for your run! · Easy · 5 km". When both are done, there's no reminder.
- **Run (my assumption, flagged):** any `RunSession` that day counts as the planned run, whatever its type or distance. Runs imported from Health Connect don't reliably carry our run types, so matching on type would miss real runs. Tell me if you want stricter matching.

## Changes

### 1. `lib/services/notification_service.dart`: `rescheduleAll`
- Add two required params, matching the existing callback style:
  `bool Function(DateTime day, String workoutId) workoutDoneOn` and `bool Function(DateTime day) runDoneOn`.
- In the per-day loop, after resolving `workoutId` and `plannedRun`:
  - if `workoutId != null && workoutDoneOn(day, workoutId)`, set `workoutId = null`
  - if `plannedRun != null && runDoneOn(day)`, set `plannedRun = null`
  - the existing `if (workoutId == null && plannedRun == null) continue;` then skips the day. The existing title and body logic produces the "run only" reminder on its own.
- Only today can actually be affected, since you can't log sessions for future days. The check runs on every day anyway so the logic stays uniform.
- Optional refactor for testability: move the per-day "what to remind" decision into a pure function (e.g. `reminderFor(...)` returning `({String title, String body})?`). Then it can be unit-tested without the plugin. The service currently calls `FlutterLocalNotificationsPlugin` directly, so the loop body can't be tested as-is. **I recommend doing this.** It's small and stays inside the file.

### 2. `lib/providers/mesocycle_providers.dart`: `rescheduleNotifications` (line 268)
- Read `sessionRepositoryProvider` and `runRepositoryProvider`. Their `getAll()` is synchronous (Hive), like the override repos already used here.
- Pass `workoutDoneOn` and `runDoneOn`. Each matches on the local calendar day of `startedAt`, the same way `calendar_screen.dart:78-86` groups by day. Reuse `normalizeDate` (already used in this file) to compare days.

### 3. Trigger a reschedule when the logged history changes
- `SessionsNotifier.saveSession` / `deleteSession` (`lib/providers/session_providers.dart`) and `RunsNotifier.saveRun` / `deleteRun` (`lib/providers/run_providers.dart`) call `rescheduleNotifications(ref, ref.read(mesocyclesProvider).asData?.value ?? [])` after `await future`. This is the same pattern `OverridesNotifier._reschedule` uses.
- Deleting today's session restores today's reminder (if it's still in the future), which is correct.
- This covers the in-app workout finish (`workout_session_screen.dart:335`), recorded runs (`record_run_screen.dart:169`) and Health Connect imports (`run_list_screen.dart:166`). The existing on-resume reschedule is the safety net.

## Tests (TDD: write first, see them fail)
- **Pure decision function** (new `test/services/reminder_for_test.dart`, if the refactor in step 1 is accepted):
  1. scheduled workout done, no run → null
  2. different workout done → still reminds with the workout
  3. workout + run planned, workout done → run-only title and body
  4. workout + run planned, run done → workout-only body
  5. both done → null
  6. nothing done → unchanged combined body (regression guard)
- **`test/providers/mesocycle_providers_test.dart`:** capture the `workoutDoneOn` and `runDoneOn` passed to the mock. Check they return true for a session or run seeded today in the fake repos and false otherwise.
- **Session and run provider tests:** `saveSession`, `deleteSession`, `saveRun` and `deleteRun` each trigger `rescheduleAll`. This needs the notification mock plus meso, reminder and repo overrides in those tests' containers.
- Update the existing `when(...rescheduleAll(...))` stubs in the 4 test files to include the two new named params (`any(named: ...)`).

## Verification
- `flutter test` and `flutter analyze`, both green.
- On device (release-phone skill): set the reminder a few minutes ahead and finish today's scheduled workout. Check the reminder doesn't fire. Then delete that session and check it's rescheduled. With adb, `adb shell dumpsys alarm | grep fitness` can show pending alarms before and after saving.
