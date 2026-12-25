# 029 — Prevent duplicate session saves

## Bugs

Both are in `lib/presentation/workout_session_screen.dart`.

1. Tapping "Set complete" again while the final save is running logs the last set again and saves a second session. `_finishWorkout` has no guard.
2. The rest and hold timers keep running behind the "Exit workout?" sheet. If the last timed hold ends while the sheet is open, `pushReplacement` replaces the sheet instead of the session screen.

## Fix

- Add an `_isFinishing` flag. `_finishSet`, `_skipSet`, `_finishWorkout` and `_handleBackPressed` return early while it is set.
- If the final save throws, keep the finished session and show a "Could not save workout" screen with "Try again". A retry saves that same session, so no set is lost, logged twice or changed. Closing that screen offers to save it, still as complete.
- If "Save progress" throws, show a message, clear the flag and restart the timers. The message is removed when a save starts or the workout is discarded, so it can't show on the next screen.
- Block all input on the screen while a save is running. A picker opened then would be closed in place of the session screen. The reps and weight numbers also check the flag, because a finger already on them gets past the block.
- When leaving after a save, close anything on top of the session screen first, so leaving always removes the session screen itself.
- Use one session ID for every attempt, so a retry after the session was stored overwrites it.
- `SessionsNotifier.saveSession` completes once the session is stored. The list reload and the reminder reschedule continue afterwards and log their errors, so neither can keep the screen blocked.
- Catch and log reminder errors in the shared `_reschedule()`, so they no longer count as a failed save or a failed delete. `deleteSession` still waits for both steps.
- Stop the rest and hold timers before showing the sheet. If it is dismissed, or the save from it fails, restart the active one unless the user had paused it. The elapsed time keeps running, as it does during a normal pause.

## Tests (write first)

- Two taps on the last set save one session with one set.
- A hold stops while the sheet is open and continues after it is dismissed. The same for rest.
- A timer the user paused stays paused after the sheet is dismissed. This already passes on the current code; it protects the resume logic.
- A failed final save can be retried without a duplicate set, and without a second session if it was already stored.
- Closing after a failed final save offers to save, including for a one-set workout, and saves every set as complete.
- The reps picker can't be opened while a save is running.
- A skipped final hold stays skipped after a retry.
- The failed-save message doesn't carry over to the next screen.
- `saveSession` and `deleteSession` succeed when rescheduling reminders fails.
- The workout finishes even if rescheduling never does, or if reloading the sessions fails.
- A finger already on the reps or weight number doesn't open its picker during a save.
- A route left on top during the save is closed along with the session screen.
- A failed "Save progress" restarts the rest timer and the elapsed time.
- Finishing after a "Save progress" that failed once stored keeps one session.
- System back does nothing while a save is running.
- Discarding after a failed save clears its message.

## Verification

- `flutter analyze` and `flutter test` are green.
- Phone: open the exit sheet during a rest and a hold, dismiss it, and check the timer continues from the same value.
- Phone: a failed save can't be triggered there by hand, so only the widget tests cover it.
