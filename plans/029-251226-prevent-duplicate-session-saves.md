# 029 — Prevent duplicate session saves

028 is in PR #76.

## Bugs

Both are in `lib/presentation/workout_session_screen.dart`.

1. Tapping "Set complete" again while the final save is running logs the last set again and saves a second session. `_finishWorkout` has no guard.
2. The rest and hold timers keep running behind the "Exit workout?" sheet. If the last timed hold ends while the sheet is open, `pushReplacement` replaces the sheet instead of the session screen.

## Fix

- Add an `_isFinishing` flag. `_finishSet`, `_skipSet`, `_finishWorkout` and `_handleBackPressed` return early while it is set.
- If the save throws: clear the flag, show a message, restart what `_finishWorkout` stopped, and remove the last set from the log so a retry logs it once.
- Use one session ID for every attempt. `saveSession` can throw after the session is stored (while rescheduling reminders), and a new ID would then store a duplicate.
- Stop the rest and hold timers before showing the sheet. If it is dismissed, or the save from it fails, restart the active one unless the user had paused it. The elapsed time keeps running, as it does during a normal pause.

## Tests (write first)

- Two taps on the last set save one session with one set.
- A hold stops while the sheet is open and continues after it is dismissed. The same for rest.
- A timer the user paused stays paused after the sheet is dismissed. This already passes on the current code; it protects the resume logic.
- A failed save can be retried without a duplicate set.
- A retry after the session was already stored doesn't add a second session.
- A failed "Save progress" restarts the rest timer.

## Verification

- `flutter analyze` and `flutter test` are green.
- Phone: open the exit sheet during a rest and a hold, dismiss it, and check the timer continues from the same value.
