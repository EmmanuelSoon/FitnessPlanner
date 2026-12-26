# Plan 032: Fix the repo scan findings

## Context
A scan of the whole repo listed 34 bugs. This plan fixes 28 of them and 3 older create-workout bugs. It ships in the same PR as plan 031. The numbers follow the scan's list.

Not in this plan: timers that fall behind while the phone sleeps, moving a workout onto a busy day, plans with a future start date, changed training weeks that rewrite past rest weeks, doubled imported cadence, and imported runs stuck at 0 km.

## Changes

### Reminders and stored data
- **4. A reminder error looks like a failed save.** `ReminderScheduler.refresh()` reschedules in the background and only logs an error. Every notifier uses it. The run screen keeps one id per screen and shows a message when the store fails.
- **5. A deleted workout stays in the plan.** Deleting one clears it from every plan's weekdays, deletes the day changes that set it, and reschedules. Saving a workout reschedules too. The grid shows "Workout", never the id. The delete dialog says it leaves the plan.
- **31. Deleting a plan keeps its day changes.** Delete both kinds, for that plan only.
- **32. A launch doesn't extend reminders.** Reschedule once after launch.
- **33. The time zone is read once per launch.** Read it at the start of every reschedule. Keep the last one if reading fails.

### Plan setup and the reminder sheet
- **1. A new plan has no reminders.** `save(meso, activate: true)` stores the plan, activates it, then reschedules. The scan suggested activating first, but a failed save would then leave no active plan.
- **2. A double tap on Save.** Both screens ignore taps while saving. The plan id is created once per screen.
- **9. The start date can't be edited.** Show it read-only when editing, with a line that points to "Adjust".
- **25. No message for a missing name.** Show one.
- **34. The permission message is behind the sheet.** Show it in the sheet.

### Runs
- **3. A second edit loses the first.** The run screen reads the stored run by id.
- **6. Health Connect may never ask.** Ask only for types that Health Connect has. When nothing is granted, say so. The sync at launch doesn't ask.
- **23. Runs on future days.** Hide both log buttons on future days, and limit the date to today.
- **24. The pace preview shows "5:60".** Round the total first.

### Calendar
- **7. The date goes stale.** Read a `clockProvider` in build and in the two actions, and rebuild when the app resumes. The Workouts tab does the same.
- **10. Another workout hides the scheduled one.** List every session of the day. Hide the actions only when the scheduled workout was done.
- **11. The wrong name on a completed day.** Show the session's name. If the scheduled workout was done that day, show that session.
- **12. "Add a workout" without a plan.** Show "Set up mesocycle" instead.

### Insights
- **8. StateError.** Fewer than two sessions outside rest weeks: use the whole series.
- **14. One timed set.** Sets without a hold time give no value, and those sessions don't count as "too many reps". The lift still changes to hold time, as plan 022 decided, so its reps history is hidden.
- **15. Weekly pace.** Leave out the time of runs without a distance.
- **29. "Estimated 1RM" for other lifts.** Name what the lifts are measured by.
- **30. "0y ago".** Use months until 365 days.

### Workouts
- **13. Beeps stop other apps' music.** One `BeepPlayer` for both screens. It asks Android to lower other audio for a moment.
- **22. "LAST TIME" is empty.** Search older sessions of the same workout.
- **26. A workout without exercises.** Add a validation error.
- **27. The delete dialog counts groups.** Count exercises.
- **28. 0:00 rest shows SUPERSET.** Each set in the sequence says whether it is in a superset and whether the next set continues that round.

### Create workout
- **35. Timed and back resets reps to 10.** Keep the reps, also on warm-up cards.
- **36. Swapping an exercise keeps the old muscle group.** Take it from the new exercise, unless the user chose a group that differs from the library's. An existing test protects a group the user chose.
- **37. The warm-up section resets the cards below.** The list only keeps what is near the screen, so it dropped the cards. Build all of it instead.

## Verification
- A failing test first for each fix. `flutter analyze` and `flutter test` are green.
- Deletes (5, 31): test that other plans, days and workouts stay.
- Phone: Health Connect permission on a new install, beeps while music plays, reminders after creating a plan, and after a time zone change.
