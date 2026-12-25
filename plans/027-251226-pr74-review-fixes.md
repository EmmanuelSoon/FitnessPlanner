# Plan 027: Fix the PR #74 review findings

## Context
The review found five issues. All were checked against the code and hold. Fixes go on the same branch, `fix/reminder-watch-run-and-timing`.

Findings 1 and 2 could already happen before #74 (on launch sync, or a resume after settings had loaded). #74 makes both happen on far more resumes, so they should be fixed before merging.

## Changes

### 1. Deleted watch runs stay deleted
- `RunsNotifier.deleteRun` records the ID of a Health Connect run in SharedPreferences.
- Import skips recorded IDs.
- Runs deleted before this change aren't recorded. They may come back once, and deleting them again will stick.

### 2. Rescheduling keeps a delivered reminder
In `notification_service.dart`:
- Reschedule with `cancelAllPendingNotifications()`, which leaves shown notifications alone.
- Use the date as the notification ID (`yyyymmdd`) instead of the day offset, so an ID always means the same day.
- If nothing is left to do today, `cancel(id: today)` to dismiss a shown reminder.
- When reminders are off or there's no training block, keep `cancelAll()`.
- Let the service accept a plugin in its constructor, so this can be tested.

A combined workout and run reminder already on screen keeps its original text until both are done.

### 3. Lighter resume sync
- `HealthService.fetchRuns` takes a `skip(runId)` check and applies it before reading heart rate, steps and calories.
- Read those for each new run's time range, not one range covering every run.
- The resume sync looks back 7 days. Launch and manual sync keep 90.

The review also suggested throttling. I'm not doing that: opening the app twice within a few minutes, with a run arriving in between, would miss the run.

### 4. Manual sync still asks for permission
If a silent import is running, a manual sync waits for it and then runs its own with the permission request.

### 5. One reschedule per resume
`syncOnResume` reschedules only if the import added nothing or failed, since a successful import already does.

## Tests (write first, see them fail)
- A deleted Health Connect run isn't imported again.
- Rescheduling doesn't call `cancelAll()` while reminders are on.
- Today's shown reminder is dismissed only when today's training is done.
- Known and deleted runs are skipped before metrics are read.
- Resume asks for 7 days; manual sync asks for 90.
- Manual sync during a silent import still requests permission.
- A resume that imports a run reschedules once.

## Verification
- `flutter test` and `flutter analyze` are green.
- Phone: delete a watch run, leave and return to the app, and check it stays deleted.
- Phone: let a reminder arrive, leave it in the tray, open the app, and check it's still there.
