import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../domain/models/mesocycle.dart';
import '../domain/models/day_override.dart';
import '../domain/models/planned_run.dart';
import '../domain/models/workout.dart';
import '../domain/schedule/schedule_logic.dart';

const _channelId = 'workout_reminders';
const _channelName = 'Workout Reminders';

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService.instance;
});

// Decides what (if anything) a day's reminder should say. Parts already done
// are dropped: a day with a workout and a run where the workout is logged
// becomes a run-only reminder, and a day with everything logged gets none.
//
// Combines the strength workout and planned run into one body, e.g.
// "Push Day + Easy · 5 km", "Easy · 5 km", or just "Push Day".
({String title, String body})? reminderFor({
  required String? workoutName,
  required PlannedRun? plannedRun,
  required bool workoutDone,
  required bool runDone,
}) {
  final remainingWorkout = workoutDone ? null : workoutName;
  final remainingRun = runDone ? null : plannedRun;
  if (remainingWorkout == null && remainingRun == null) return null;

  final parts = <String>[];
  if (remainingWorkout != null) parts.add(remainingWorkout);
  if (remainingRun != null) parts.add(remainingRun.summaryLabel);
  return (
    title: remainingWorkout != null
        ? 'Time to prep for your workout!'
        : 'Time for your run!',
    body: parts.join(' + '),
  );
}

// Exact alarms arrive on time; inexact ones can be held back for hours while
// the phone is idle. Falls back to inexact so reminders never stop altogether.
AndroidScheduleMode scheduleModeFor(bool? canScheduleExact) =>
    canScheduleExact == true
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

class NotificationService {
  NotificationService._(this._plugin);
  static final instance =
      NotificationService._(FlutterLocalNotificationsPlugin());

  @visibleForTesting
  NotificationService.withPlugin(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    tz.initializeTimeZones();
    await _updateTimeZone();

    const androidSettings = AndroidInitializationSettings('ic_launcher_foreground');
    await _plugin.initialize(
      settings: const InitializationSettings(android: androidSettings),
    );

    // Create the notification channel (required on Android 8+).
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'Pre-workout reminders from PlateUp',
          importance: Importance.high,
        ));
  }

  // Keeps the last time zone if reading it fails (UTC before the first read).
  Future<void> _updateTimeZone() async {
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
    } catch (e) {
      debugPrint('Reading the time zone failed: $e');
    }
  }

  Future<bool> requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  // One ID per calendar day, so an ID always refers to the same day.
  static int _idFor(DateTime day) =>
      day.year * 10000 + day.month * 100 + day.day;

  // Cancels all pending notifications and re-schedules the next [horizonDays]
  // days that have a workout assigned. Notifications fire at [time] on each
  // day, exactly on time where the OS allows it.
  Future<void> rescheduleAll({
    required Mesocycle? meso,
    required DayOverride? Function(DateTime) overrideForDate,
    required PlannedRun? Function(DateTime) plannedRunForDate,
    // Whether the strength workout [workoutId] was already logged on a day.
    required bool Function(DateTime day, String workoutId) workoutDoneOn,
    // Whether any run was already logged on a day.
    required bool Function(DateTime day) runDoneOn,
    required List<Workout> workouts,
    required TimeOfDay time,
    required bool enabled,
    int horizonDays = 21,
  }) async {
    if (!enabled || meso == null) {
      await _plugin.cancelAll();
      return;
    }
    // The phone may have changed time zone since the last reschedule.
    await _updateTimeZone();
    // Leaves reminders already shown in the notification tray.
    await _plugin.cancelAllPendingNotifications();

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final scheduleMode =
        scheduleModeFor(await android?.canScheduleExactNotifications());

    final workoutMap = {for (final w in workouts) w.id: w};
    final now = tz.TZDateTime.now(tz.local);
    final today = DateTime(now.year, now.month, now.day);

    for (int i = 0; i < horizonDays; i++) {
      final day = today.add(Duration(days: i));
      final workoutId = workoutIdForDate(meso, overrideForDate(day), day);
      final plannedRun = plannedRunForDate(day);

      final reminder = reminderFor(
        workoutName: workoutId != null
            ? (workoutMap[workoutId]?.name ?? 'Workout')
            : null,
        plannedRun: plannedRun,
        workoutDone: workoutId != null && workoutDoneOn(day, workoutId),
        runDone: plannedRun != null && runDoneOn(day),
      );
      if (reminder == null) {
        // Nothing left to do today, so dismiss a reminder already shown.
        if (i == 0) await _plugin.cancel(id: _idFor(day));
        continue;
      }

      final scheduledDate = tz.TZDateTime(
        tz.local,
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      );
      if (scheduledDate.isBefore(now)) continue;

      await _plugin.zonedSchedule(
        id: _idFor(day),
        title: reminder.title,
        body: reminder.body,
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: 'Pre-workout reminders from PlateUp',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: scheduleMode,
      );
    }
  }
}
