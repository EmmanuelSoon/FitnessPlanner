# Fix reminders that survive a watch run and arrive late

## Context
A run was recorded on a watch, but the 4:30pm reminder still fired, at about 3am. #73 was meant to prevent the reminder.

## Findings
**Confirmed in code: a watch run often fails to cancel the reminder.**

| After the run, you... | What happens |
|---|---|
| Launch the app fresh | The run imports, but the reschedule can exit early because `reminderProvider` hasn't loaded (`mesocycle_providers.dart:271`). Nothing else loads it at startup. |
| Return to the app while it's still in memory | It reschedules, but doesn't import the run. Sync runs only in `RunListScreen.initState` or manually. |
| Don't open the app | It can't know about the run. |

#73's tests hid the first case: they load the settings beforehand, with a comment saying the reschedule is otherwise silently skipped (`run_providers_test.dart:84`).

**Also found: overlapping reschedules can undo each other.** `rescheduleAll` cancels everything, then schedules one day at a time. An older call still running can re-add a reminder that a newer call just dropped. No evidence this happened here.

**Not confirmed: why 3am.** Most likely Android held back the inexact alarm while the phone was idle. A reboot alone doesn't explain it, since a delivered reminder is removed from the plugin's saved list. A US time zone on the phone could: 4:30pm in Singapore is 3:30am in New York.

## Changes
1. **Wait for data** (`lib/providers/mesocycle_providers.dart`): `rescheduleNotifications` awaits the `.future` of `reminderProvider`, `activeMesoIdProvider`, `workoutsProvider` and `mesocyclesProvider`. Read sessions and runs after those awaits.
2. **Run reschedules one at a time**: queue calls so the newest data is always applied last. A failed call must not block the queue.
3. **Import on resume** (`run_list_screen.dart`, `run_providers.dart`, `main.dart`): move fetch, dedup and save into a shared `RunsNotifier` method. On resume, import, then reschedule even if the import fails. Ignore a sync request while one is running.
   - Add a parameter to `HealthService.fetchRuns` to skip `requestAuthorization()`. It's called on every fetch today, and a permission screen on resume could loop.
4. **Exact alarms** (`notification_service.dart`, `AndroidManifest.xml`): use `exactAllowWhileIdle` when `canScheduleExactNotifications()` is true, otherwise keep the inexact mode.
   - **Assumption:** the app is for personal use, so declare `USE_EXACT_ALARM` (granted automatically on Android 13+). Google Play restricts it. If you plan to publish, use `SCHEDULE_EXACT_ALARM` plus a settings prompt instead.

## Tests (write first, see them fail)
- Saving a run in a container with nothing preloaded calls `rescheduleAll` with the right meso, time and workouts.
- Two overlapping reschedules finish in order, and a failure doesn't block the next.
- Import saves only new runs and skips the permission request when told to.
- Resume imports then reschedules, including when the import fails.
- Exact mode is chosen when allowed, inexact otherwise.

## Verification
- `flutter test` and `flutter analyze` are green.
- Phone, before the fix if possible: `adb shell dumpsys alarm` to see the pending alarm's time and window, and check the phone's time zone.
- Phone, after: do a short watch run, open the app before the reminder time, and check today's alarm is gone. Test both a fresh launch and a return to the app.
- Set a reminder a few minutes ahead, lock the phone, and check it arrives on time.

## Not covered
If the app isn't opened between the run syncing and the reminder time, the reminder still fires, though on time. Fixing that needs background sync, as a separate plan.
