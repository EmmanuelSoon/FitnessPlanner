import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/data/mesocycle_repository.dart';
import 'package:fitness_planner/data/override_repository.dart';
import 'package:fitness_planner/data/run_override_repository.dart';
import 'package:fitness_planner/data/run_repository.dart';
import 'package:fitness_planner/data/session_repository.dart';
import 'package:fitness_planner/data/workout_repository.dart';
import 'package:fitness_planner/domain/models/day_override.dart';
import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/models/planned_run.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/providers/clock_provider.dart';
import 'package:fitness_planner/services/health_service.dart';
import 'package:fitness_planner/services/notification_service.dart';

import 'fake_repositories.dart';
import 'pump_app.dart';

/// Records every reschedule. Can be slow, fail, or refuse the permission.
class RecordingNotificationService extends Fake implements NotificationService {
  final List<({String? mesoId, List<String> workoutNames})> reschedules = [];
  Object? error;
  Duration delay = Duration.zero;
  bool grantsPermission = true;

  @override
  Future<bool> requestPermissions() async => grantsPermission;

  @override
  Future<void> rescheduleAll({
    required Mesocycle? meso,
    required DayOverride? Function(DateTime) overrideForDate,
    required PlannedRun? Function(DateTime) plannedRunForDate,
    required bool Function(DateTime day, String workoutId) workoutDoneOn,
    required bool Function(DateTime day) runDoneOn,
    required List<Workout> workouts,
    required TimeOfDay time,
    required bool enabled,
    int horizonDays = 21,
  }) async {
    reschedules.add((mesoId: meso?.id, workoutNames: [for (final w in workouts) w.name]));
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (error case final error?) throw error;
  }
}

/// Finds no runs, and records whether each fetch could ask for permission.
class RecordingHealthService extends Fake implements HealthService {
  final List<bool> requestedPermission = [];

  @override
  Future<List<RunSession>> fetchRuns({
    required DateTime since,
    bool requestPermission = true,
    bool Function(String runId)? skip,
  }) async {
    requestedPermission.add(requestPermission);
    return [];
  }
}

/// Every repository and service the app uses, as fakes that share one clock.
class AppFakes {
  DateTime now = DateTime(2026, 1, 5, 10); // A Monday.
  final workouts = FakeWorkoutRepository();
  final sessions = FakeSessionRepository();
  final mesocycles = FakeMesocycleRepository();
  final overrides = FakeOverrideRepository();
  final runOverrides = FakeRunOverrideRepository();
  final runs = FakeRunRepository();
  final notifications = RecordingNotificationService();
  final health = RecordingHealthService();

  /// Untyped, like the `overrides` of [pumpApp].
  dynamic get all => [
        clockProvider.overrideWithValue(() => now),
        workoutRepositoryProvider.overrideWithValue(workouts),
        sessionRepositoryProvider.overrideWithValue(sessions),
        mesocycleRepositoryProvider.overrideWithValue(mesocycles),
        overrideRepositoryProvider.overrideWithValue(overrides),
        runOverrideRepositoryProvider.overrideWithValue(runOverrides),
        runRepositoryProvider.overrideWithValue(runs),
        notificationServiceProvider.overrideWithValue(notifications),
        healthServiceProvider.overrideWithValue(health),
      ];

  ProviderContainer container() {
    final container = ProviderContainer(overrides: all);
    addTearDown(container.dispose);
    return container;
  }
}

/// Opens [screen] from a first screen that shows only an "open" button, so a
/// test can tell whether closing it went back exactly one screen.
Future<void> pumpPushed(
  WidgetTester tester,
  Widget screen, {
  required ProviderContainer container,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => screen)),
          child: const Text('open'),
        ),
      ),
    ),
    container: container,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// Sends the app to the background and back.
Future<void> leaveAndResume(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}
