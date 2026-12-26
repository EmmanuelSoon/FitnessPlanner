import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter/services.dart';

import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/schedule/schedule_logic.dart';
import 'package:fitness_planner/services/notification_service.dart';

import '../support/fixtures.dart';

class MockPlugin extends Mock implements FlutterLocalNotificationsPlugin {}

void main() {
  late MockPlugin plugin;
  late NotificationService service;

  setUpAll(() {
    tz.initializeTimeZones();
    registerFallbackValue(tz.TZDateTime.utc(2026));
    registerFallbackValue(const NotificationDetails());
    registerFallbackValue(AndroidScheduleMode.exact);
  });

  setUp(() {
    plugin = MockPlugin();
    service = NotificationService.withPlugin(plugin);
    when(() => plugin.cancelAll()).thenAnswer((_) async {});
    when(() => plugin.cancelAllPendingNotifications()).thenAnswer((_) async {});
    when(() => plugin.cancel(id: any(named: 'id'))).thenAnswer((_) async {});
    when(() => plugin.zonedSchedule(
          id: any(named: 'id'),
          title: any(named: 'title'),
          body: any(named: 'body'),
          scheduledDate: any(named: 'scheduledDate'),
          notificationDetails: any(named: 'notificationDetails'),
          androidScheduleMode: any(named: 'androidScheduleMode'),
        )).thenAnswer((_) async {});
  });

  int todayId() {
    final now = tz.TZDateTime.now(tz.local);
    return now.year * 10000 + now.month * 100 + now.day;
  }

  // A workout every day. The reminder time is midnight, so today's has passed.
  Future<void> reschedule({bool enabled = true, bool doneToday = false}) =>
      service.rescheduleAll(
        meso: Mesocycle(
          id: 'm1',
          name: 'Block',
          trainingWeeks: 4,
          restWeeks: 1,
          originalAnchor: mondayOf(DateTime.now()),
          weekdayWorkouts: {for (var d = 1; d <= 7; d++) d: 'w1'},
        ),
        overrideForDate: (_) => null,
        plannedRunForDate: (_) => null,
        workoutDoneOn: (day, _) =>
            doneToday &&
            day.day == tz.TZDateTime.now(tz.local).day &&
            day.month == tz.TZDateTime.now(tz.local).month,
        runDoneOn: (_) => false,
        workouts: [buildWorkout()],
        time: const TimeOfDay(hour: 0, minute: 0),
        enabled: enabled,
      );

  test('rescheduling leaves shown notifications alone', () async {
    await reschedule();

    verifyNever(() => plugin.cancelAll());
  });

  test("today's shown reminder stays while the training is not done", () async {
    await reschedule();

    verifyNever(() => plugin.cancel(id: any(named: 'id')));
  });

  test("today's shown reminder is dismissed once the training is done", () async {
    await reschedule(doneToday: true);

    verify(() => plugin.cancel(id: todayId())).called(1);
  });

  test('turning reminders off clears everything', () async {
    await reschedule(enabled: false);

    verify(() => plugin.cancelAll()).called(1);
  });

  group('the time zone', () {
    const channel = MethodChannel('flutter_timezone');

    void phoneTimeZone(Object? Function() zone) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => zone());
    }

    List<String> scheduledZones() => verify(() => plugin.zonedSchedule(
          id: any(named: 'id'),
          title: any(named: 'title'),
          body: any(named: 'body'),
          scheduledDate: captureAny(named: 'scheduledDate'),
          notificationDetails: any(named: 'notificationDetails'),
          androidScheduleMode: any(named: 'androidScheduleMode'),
        )).captured.map((d) => (d as tz.TZDateTime).location.name).toSet().toList();

    setUp(TestWidgetsFlutterBinding.ensureInitialized);

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      tz.setLocalLocation(tz.UTC);
    });

    test('is read again at every reschedule', () async {
      tz.setLocalLocation(tz.getLocation('Asia/Singapore'));
      phoneTimeZone(() => 'Europe/London');

      await reschedule();

      expect(scheduledZones(), ['Europe/London']);
    });

    test('stays as it was when reading it fails', () async {
      tz.setLocalLocation(tz.getLocation('Asia/Singapore'));
      phoneTimeZone(() => throw PlatformException(code: 'failed'));

      await reschedule();

      expect(scheduledZones(), ['Asia/Singapore']);
    });
  });
}
