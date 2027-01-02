import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/data/mesocycle_repository.dart';
import 'package:fitness_planner/data/override_repository.dart';
import 'package:fitness_planner/data/run_override_repository.dart';
import 'package:fitness_planner/data/run_repository.dart';
import 'package:fitness_planner/data/session_repository.dart';
import 'package:fitness_planner/data/workout_repository.dart';
import 'package:fitness_planner/domain/models/day_override.dart';
import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/models/planned_run.dart';
import 'package:fitness_planner/domain/models/run_override.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/schedule/schedule_logic.dart';
import 'package:fitness_planner/presentation/calendar_screen.dart';
import 'package:fitness_planner/presentation/mesocycle_setup_screen.dart';
import 'package:fitness_planner/presentation/record_run_screen.dart';
import 'package:fitness_planner/presentation/run_detail_screen.dart';
import 'package:fitness_planner/presentation/workout_start_preview_screen.dart';
import 'package:fitness_planner/providers/mesocycle_providers.dart';
import 'package:fitness_planner/providers/reminder_provider.dart';
import 'package:fitness_planner/providers/run_providers.dart';
import 'package:fitness_planner/providers/workout_providers.dart';
import 'package:fitness_planner/services/notification_service.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';
import 'package:fitness_planner/presentation/widgets/month_grid.dart';
import 'package:fitness_planner/presentation/widgets/session_breakdown.dart';

import '../support/app_fakes.dart';
import '../support/fake_repositories.dart';
import '../support/fixtures.dart';
import '../support/pump_app.dart';

class MockNotificationService extends Mock implements NotificationService {}

DayOverride? _fallbackOverrideFn(DateTime d) => null;
PlannedRun? _fallbackPlannedRunFn(DateTime d) => null;
bool _fallbackWorkoutDoneFn(DateTime d, String workoutId) => false;
bool _fallbackRunDoneFn(DateTime d) => false;

/// Every weekday mapped to [workoutId] (or null for a rest template), so the
/// grid cell under today's date is deterministic regardless of which real
/// weekday the test suite happens to run on.
Mesocycle _meso({
  String id = 'm1',
  String name = 'Push Pull Legs',
  int trainingWeeks = 4,
  int restWeeks = 1,
  String? workoutId,
  PlannedRun? run,
  List<CycleAdjustment> adjustments = const [],
}) => Mesocycle(
      id: id,
      name: name,
      trainingWeeks: trainingWeeks,
      restWeeks: restWeeks,
      originalAnchor: mondayOf(DateTime.now()),
      weekdayWorkouts: {for (var d = 1; d <= 7; d++) d: workoutId},
      weekdayRuns: {if (run != null) for (var d = 1; d <= 7; d++) d: run},
      adjustments: adjustments,
    );

void main() {
  late FakeMesocycleRepository fakeMesoRepo;
  late FakeOverrideRepository fakeOverrideRepo;
  late FakeRunOverrideRepository fakeRunOverrideRepo;
  late FakeWorkoutRepository fakeWorkoutRepo;
  late FakeRunRepository fakeRunRepo;
  late FakeSessionRepository fakeSessionRepo;
  late MockNotificationService mockNotificationService;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(_fallbackOverrideFn);
    registerFallbackValue(_fallbackPlannedRunFn);
    registerFallbackValue(_fallbackWorkoutDoneFn);
    registerFallbackValue(_fallbackRunDoneFn);
    registerFallbackValue(<Workout>[]);
    registerFallbackValue(const TimeOfDay(hour: 0, minute: 0));
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fakeMesoRepo = FakeMesocycleRepository();
    fakeOverrideRepo = FakeOverrideRepository();
    fakeRunOverrideRepo = FakeRunOverrideRepository();
    fakeWorkoutRepo = FakeWorkoutRepository();
    fakeRunRepo = FakeRunRepository();
    fakeSessionRepo = FakeSessionRepository();
    mockNotificationService = MockNotificationService();
    when(() => mockNotificationService.rescheduleAll(
          meso: any(named: 'meso'),
          overrideForDate: any(named: 'overrideForDate'),
          plannedRunForDate: any(named: 'plannedRunForDate'),
          workoutDoneOn: any(named: 'workoutDoneOn'),
          runDoneOn: any(named: 'runDoneOn'),
          workouts: any(named: 'workouts'),
          time: any(named: 'time'),
          enabled: any(named: 'enabled'),
        )).thenAnswer((_) async {});

    container = ProviderContainer(overrides: [
      mesocycleRepositoryProvider.overrideWithValue(fakeMesoRepo),
      overrideRepositoryProvider.overrideWithValue(fakeOverrideRepo),
      runOverrideRepositoryProvider.overrideWithValue(fakeRunOverrideRepo),
      workoutRepositoryProvider.overrideWithValue(fakeWorkoutRepo),
      runRepositoryProvider.overrideWithValue(fakeRunRepo),
      sessionRepositoryProvider.overrideWithValue(fakeSessionRepo),
      notificationServiceProvider.overrideWithValue(mockNotificationService),
    ]);
    addTearDown(container.dispose);

    await container.read(reminderProvider.future);
    await container.read(workoutsProvider.future);
  });

  Future<void> activateMeso(Mesocycle meso) async {
    fakeWorkoutRepo.store.putIfAbsent('w1', () => buildWorkout(id: 'w1', name: 'Push Day'));
    // workoutsProvider was already warmed (empty) in setUp before the store
    // above was seeded — invalidate so it re-reads the fixture.
    container.invalidate(workoutsProvider);
    await container.read(workoutsProvider.future);
    await container.read(mesocyclesProvider.notifier).save(meso);
    await container.read(activeMesoIdProvider.notifier).setActive(meso.id);
  }

  Future<void> pumpCalendar(WidgetTester tester) =>
      pumpApp(tester, const CalendarScreen(), container: container);

  // The month grid sits inside the screen's SingleChildScrollView — today's
  // cell can be scrolled out of the fixed test surface, in which case a tap
  // at its (off-screen) center silently misses. Scroll it into view first.
  Future<void> tapTodayCell(WidgetTester tester) async {
    final finder = find.text('${DateTime.now().day}').first;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('with no mesocycle and no runs, shows the empty state and its setup CTA', (tester) async {
    await pumpCalendar(tester);

    expect(find.text('No mesocycle set up.'), findsOneWidget);
    await tester.tap(find.text('Set up mesocycle'));
    await tester.pumpAndSettle();

    expect(find.byType(MesocycleSetupScreen), findsOneWidget);
  });

  testWidgets('shows the training-week banner and navigates months with the chevrons', (tester) async {
    await activateMeso(_meso(workoutId: 'w1'));
    await pumpCalendar(tester);

    expect(find.text('WEEK 1 OF 4 · TRAINING'), findsOneWidget);
    expect(find.text('Push Pull Legs'), findsOneWidget);

    final now = DateTime.now();
    const months = [
      'JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE',
      'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER',
    ];
    final currentLabel = '${months[now.month - 1]} ${now.year}';
    expect(find.text(currentLabel), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text(currentLabel), findsNothing);

    // Tapping the month label (whatever month it currently shows) snaps
    // back to the current month.
    final monthLabelFinder = find.byWidgetPredicate(
      (w) => w is Text && w.style?.fontSize == 13 && w.style?.letterSpacing == 1.0,
    );
    await tester.tap(monthLabelFinder);
    await tester.pumpAndSettle();
    expect(find.text(currentLabel), findsOneWidget);
  });

  testWidgets('tapping a day with a scheduled workout opens the day sheet with Start workout', (tester) async {
    await activateMeso(_meso(workoutId: 'w1'));
    await pumpCalendar(tester);

    await tapTodayCell(tester);

    expect(find.text('Push Day'), findsWidgets);
    expect(find.text('Start workout'), findsOneWidget);
    expect(find.text('Move to another date'), findsOneWidget);
    expect(find.text('Clear — make it a rest day'), findsOneWidget);

    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();

    expect(find.byType(WorkoutStartPreviewScreen), findsOneWidget);
  });

  testWidgets('"Clear — make it a rest day" saves a rest override for that date', (tester) async {
    final meso = _meso(workoutId: 'w1');
    await activateMeso(meso);
    await pumpCalendar(tester);

    await tapTodayCell(tester);
    await tester.tap(find.text('Clear — make it a rest day'));
    await tester.pumpAndSettle();

    final today = normalizeDate(DateTime.now());
    expect(fakeOverrideRepo.get(meso.id, today)?.kind, OverrideKind.rest);
  });

  testWidgets('on a rest day, "Add a workout" opens the workout picker and saves a setWorkout override', (tester) async {
    final meso = _meso(); // every weekday null -> rest day template
    await activateMeso(meso);
    await pumpCalendar(tester);

    await tapTodayCell(tester);
    expect(find.text('Rest day'), findsWidgets);

    await tester.tap(find.text('Add a workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Push Day'));
    await tester.pumpAndSettle();

    final today = normalizeDate(DateTime.now());
    final saved = fakeOverrideRepo.get(meso.id, today);
    expect(saved?.kind, OverrideKind.setWorkout);
    expect(saved?.workoutId, 'w1');
  });

  testWidgets('"Rest early" confirms and appends an earlyRest adjustment', (tester) async {
    final meso = _meso(workoutId: 'w1');
    await activateMeso(meso);
    await pumpCalendar(tester);

    await tester.tap(find.text('Rest early'));
    await tester.pumpAndSettle();
    expect(find.text('Start rest week early?'), findsOneWidget);

    await tester.tap(find.text('Start rest week'));
    await tester.pumpAndSettle();

    final saved = fakeMesoRepo.store[meso.id]!;
    expect(saved.adjustments, hasLength(1));
    expect(saved.adjustments.single.type, AdjustmentType.earlyRest);
    expect(saved.adjustments.single.effectiveDate, mondayOf(DateTime.now()));
  });

  testWidgets('"Adjust" opens the set-current-week sheet and appends a setCurrentWeek adjustment', (tester) async {
    final meso = _meso(workoutId: 'w1');
    await activateMeso(meso);
    await pumpCalendar(tester);

    await tester.tap(find.text('Adjust'));
    await tester.pumpAndSettle();
    expect(find.text("I'm currently on…"), findsOneWidget);
    expect(find.byType(CupertinoPicker), findsOneWidget);

    await tester.tap(find.text('Set week'));
    await tester.pumpAndSettle();

    final saved = fakeMesoRepo.store[meso.id]!;
    expect(saved.adjustments, hasLength(1));
    expect(saved.adjustments.single.type, AdjustmentType.setCurrentWeek);
  });

  testWidgets('a day with a planned run shows it in the sheet and Log this run opens RecordRunScreen', (tester) async {
    const run = PlannedRun(type: RunType.easy, targetDistanceMeters: 5000);
    await activateMeso(_meso(run: run));
    await pumpCalendar(tester);

    await tapTodayCell(tester);

    expect(find.text('PLANNED RUN'), findsOneWidget);
    expect(find.text('Log this run'), findsOneWidget);

    await tester.tap(find.text('Log this run'));
    await tester.pumpAndSettle();

    expect(find.byType(RecordRunScreen), findsOneWidget);
  });

  testWidgets('a day with a logged run lists it and navigates to RunDetailScreen on tap', (tester) async {
    await activateMeso(_meso());
    final today = DateTime.now();
    final run = buildRunSession(
      id: 'r1',
      startedAt: DateTime(today.year, today.month, today.day, 7),
    );
    fakeRunRepo.store['r1'] = run;
    await container.read(runsProvider.notifier).saveRun(run);

    await pumpCalendar(tester);
    await tapTodayCell(tester);

    expect(find.text('RUNS'), findsOneWidget);
    expect(find.textContaining('5.00 km'), findsOneWidget);

    await tester.tap(find.textContaining('5.00 km'));
    await tester.pumpAndSettle();

    expect(find.byType(RunDetailScreen), findsOneWidget);
  });

  group('with a fixed clock', () {
    late AppFakes fakes;
    late ProviderContainer container;
    final monday = DateTime(2026, 1, 5, 10);

    Future<void> pumpDay(WidgetTester tester) async {
      container = fakes.container();
      await container.read(activeMesoIdProvider.future);
      await pumpApp(tester, const CalendarScreen(), container: container);
    }

    Future<void> tapDay(WidgetTester tester, int day) async {
      final cell = find.descendant(of: find.byType(MonthGrid), matching: find.text('$day'));
      await tester.ensureVisible(cell);
      await tester.pumpAndSettle();
      await tester.tap(cell);
      await tester.pumpAndSettle();
    }

    Finder inSheet(String text) =>
        find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

    void logSession(String id, String workoutId, String name, {int hour = 9}) {
      final start = DateTime(2026, 1, 5, hour);
      fakes.sessions.store[id] = WorkoutSession(
        id: id,
        workoutId: workoutId,
        workoutName: name,
        startedAt: start,
        endedAt: start.add(const Duration(hours: 1)),
        completed: true,
        sets: buildWorkoutSession().sets,
      );
    }

    setUp(() {
      SharedPreferences.setMockInitialValues({'active_mesocycle_id': 'm1'});
      fakes = AppFakes()
        ..now = monday
        ..workouts.store['w1'] = buildWorkout(id: 'w1', name: 'Push Day')
        ..mesocycles.store['m1'] = buildMesocycle().copyWith(
          weekdayWorkouts: {1: 'w1'},
          weekdayRuns: {
            for (var d = 1; d <= 7; d++)
              d: const PlannedRun(type: RunType.easy, targetDistanceMeters: 5000),
          },
        );
    });

    group('after Sunday midnight', () {
      setUp(() => fakes.now = DateTime(2026, 1, 11, 23));

      Future<void> passMidnight(WidgetTester tester) async {
        await pumpDay(tester);
        fakes.now = DateTime(2026, 1, 12, 0, 10);
      }

      testWidgets('returning to the app shows the new week', (tester) async {
        await passMidnight(tester);

        await leaveAndResume(tester);

        expect(find.text('WEEK 2 OF 4 · TRAINING'), findsOneWidget);
      });

      testWidgets('"Rest early" applies to the new week', (tester) async {
        await passMidnight(tester);

        await tester.tap(find.text('Rest early'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start rest week'));
        await tester.pumpAndSettle();

        expect(fakes.mesocycles.store['m1']!.adjustments.single.effectiveDate, DateTime(2026, 1, 12));
      });

      testWidgets('"Adjust" applies to the new week', (tester) async {
        await passMidnight(tester);

        await tester.tap(find.text('Adjust'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Set week'));
        await tester.pumpAndSettle();

        expect(fakes.mesocycles.store['m1']!.adjustments.single.effectiveDate, DateTime(2026, 1, 12));
      });

      testWidgets('"Adjust" starts at the new week', (tester) async {
        await passMidnight(tester);

        await tester.tap(find.text('Adjust'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Set week'));
        await tester.pumpAndSettle();

        expect(fakes.mesocycles.store['m1']!.adjustments.single.targetCycleWeekIndex, 1);
      });
    });

    group('after another workout on a scheduled day', () {
      setUp(() => logSession('ws1', 'w2', 'Core'));

      for (final action in [
        'Start workout',
        'Move to another date',
        'Clear — make it a rest day',
        'Log a run',
      ]) {
        testWidgets('the sheet still offers "$action"', (tester) async {
          await pumpDay(tester);

          await tapDay(tester, 5);

          expect(inSheet(action), findsOneWidget);
        });
      }

      testWidgets('the sheet names the scheduled workout', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 5);

        expect(inSheet('Push Day'), findsOneWidget);
      });

      testWidgets('the sheet names the workout that was done', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 5);

        expect(inSheet('Core'), findsOneWidget);
      });

      testWidgets('the grid names the workout that was done', (tester) async {
        await pumpDay(tester);

        expect(find.text('Core'), findsOneWidget);
      });
    });

    group('after the scheduled workout and another one', () {
      setUp(() {
        logSession('ws1', 'w1', 'Push Day', hour: 8);
        logSession('ws2', 'w2', 'Core', hour: 18);
      });

      testWidgets('the sheet no longer offers to start it', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 5);

        expect(inSheet('Start workout'), findsNothing);
      });

      testWidgets('the sheet lists both sessions', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 5);

        expect(
          find.descendant(of: find.byType(BottomSheet), matching: find.byType(SessionBreakdown)),
          findsNWidgets(2),
        );
      });

      testWidgets('the grid names the scheduled one', (tester) async {
        await pumpDay(tester);

        expect(find.text('Core'), findsNothing);
      });
    });

    testWidgets('one session of the scheduled workout is named once', (tester) async {
      logSession('ws1', 'w1', 'Push Day');
      await pumpDay(tester);

      await tapDay(tester, 5);

      expect(inSheet('Push Day'), findsOneWidget);
    });

    testWidgets('a plan with a deleted workout never shows its id', (tester) async {
      fakes.workouts.store.clear();

      await pumpDay(tester);

      expect(find.text('w1'), findsNothing);
    });

    for (final label in ['Log a run', 'Log this run']) {
      testWidgets('a future day does not offer "$label"', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 6);

        expect(inSheet(label), findsNothing);
      });

      testWidgets('today offers "$label"', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 5);

        expect(inSheet(label), findsOneWidget);
      });
    }

    group('without a plan', () {
      setUp(() {
        SharedPreferences.setMockInitialValues({});
        fakes.runs.store['r1'] = buildRunSession(); // Without one, only the empty state shows.
      });

      testWidgets('a day does not offer "Add a workout"', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 6);

        expect(inSheet('Add a workout'), findsNothing);
      });

      testWidgets('a day offers to set up a plan', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 6);
        await tester.tap(inSheet('Set up mesocycle'));
        await tester.pumpAndSettle();

        expect(find.byType(MesocycleSetupScreen), findsOneWidget);
      });
    });

    Future<void> tapAction(WidgetTester tester, String label) async {
      await tester.ensureVisible(inSheet(label));
      await tester.pumpAndSettle();
      await tester.tap(inSheet(label));
      await tester.pumpAndSettle();
    }

    /// Opens the sheet of 5 January, the Monday with Push Day and a run.
    Future<void> tapMondayAction(WidgetTester tester, String label) async {
      await pumpDay(tester);
      await tapDay(tester, 5);
      await tapAction(tester, label);
    }

    Future<void> pickDate(WidgetTester tester, int day) async {
      await tester.tap(
          find.descendant(of: find.byType(DatePickerDialog), matching: find.text('$day')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    Future<void> cancelDate(WidgetTester tester) async {
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }

    group('the workout of a day', () {
      DayOverride? savedOn(int day) => fakes.overrides.get('m1', DateTime(2026, 1, day));

      testWidgets('moves to the picked date', (tester) async {
        await tapMondayAction(tester, 'Move to another date');

        await pickDate(tester, 8);

        expect(savedOn(8)?.workoutId, 'w1');
      });

      testWidgets('leaves a rest day behind when it moves', (tester) async {
        await tapMondayAction(tester, 'Move to another date');

        await pickDate(tester, 8);

        expect(savedOn(5)?.kind, OverrideKind.rest);
      });

      testWidgets('shows on the new date after it moves', (tester) async {
        await tapMondayAction(tester, 'Move to another date');

        await pickDate(tester, 8);
        await tapDay(tester, 8);

        expect(inSheet('Push Day'), findsOneWidget);
      });

      testWidgets('stays when the date picker is cancelled', (tester) async {
        await tapMondayAction(tester, 'Move to another date');

        await cancelDate(tester);

        expect(fakes.overrides.store, isEmpty);
      });

      testWidgets('goes back to the plan with "Reset to scheduled"', (tester) async {
        await fakes.overrides.save(buildDayOverride(date: DateTime(2026, 1, 5)));

        await tapMondayAction(tester, 'Reset to scheduled');

        expect(savedOn(5), isNull);
      });

      testWidgets('cannot be reset when it follows the plan', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 5);

        expect(inSheet('Reset to scheduled'), findsNothing);
      });
    });

    group('the planned run of a day', () {
      const tempo = PlannedRun(type: RunType.tempo, targetDistanceMeters: 8000);

      RunOverride? savedOn(int day) => fakes.runOverrides.get('m1', DateTime(2026, 1, day));

      Future<void> saveOverride({PlannedRun? run}) => fakes.runOverrides.save(RunOverride(
            mesocycleId: 'm1',
            date: DateTime(2026, 1, 5),
            kind: run == null ? RunOverrideKind.clearRun : RunOverrideKind.setRun,
            plannedRun: run,
          ));

      testWidgets('moves to the picked date', (tester) async {
        await tapMondayAction(tester, 'Move run to another date');

        await pickDate(tester, 8);

        expect(savedOn(8)?.plannedRun?.targetDistanceMeters, 5000);
      });

      testWidgets('leaves no run behind when it moves', (tester) async {
        await tapMondayAction(tester, 'Move run to another date');

        await pickDate(tester, 8);

        expect(savedOn(5)?.kind, RunOverrideKind.clearRun);
      });

      testWidgets('stays when the date picker is cancelled', (tester) async {
        await tapMondayAction(tester, 'Move run to another date');

        await cancelDate(tester);

        expect(fakes.runOverrides.store, isEmpty);
      });

      testWidgets('is removed with "Clear run"', (tester) async {
        await tapMondayAction(tester, 'Clear run');

        expect(savedOn(5)?.kind, RunOverrideKind.clearRun);
      });

      testWidgets('goes back to the plan with "Reset run to scheduled"', (tester) async {
        await saveOverride(run: tempo);

        await tapMondayAction(tester, 'Reset run to scheduled');

        expect(savedOn(5), isNull);
      });

      testWidgets('comes back with "Restore scheduled run" after it was cleared', (tester) async {
        await saveOverride();

        await tapMondayAction(tester, 'Restore scheduled run');

        expect(savedOn(5), isNull);
      });

      testWidgets('cannot be reset when it follows the plan', (tester) async {
        await pumpDay(tester);

        await tapDay(tester, 5);

        expect(inSheet('Reset run to scheduled'), findsNothing);
      });

      testWidgets('fills in the record screen with "Log this run"', (tester) async {
        await saveOverride(run: tempo);

        await tapMondayAction(tester, 'Log this run');

        final screen = tester.widget<RecordRunScreen>(find.byType(RecordRunScreen));
        expect((screen.initialRunType, screen.initialDistanceMeters), (RunType.tempo, 8000));
      });
    });

    testWidgets('"Log a run" opens the record screen on that date', (tester) async {
      fakes.now = DateTime(2026, 1, 7, 10);

      await tapMondayAction(tester, 'Log a run');

      final screen = tester.widget<RecordRunScreen>(find.byType(RecordRunScreen));
      expect(screen.initialDate, DateTime(2026, 1, 5));
    });

    testWidgets('a completed workout shows its sets', (tester) async {
      logSession('ws1', 'w1', 'Push Day');
      await pumpDay(tester);

      await tapDay(tester, 5);

      expect(find.descendant(of: find.byType(BottomSheet), matching: find.byType(SessionBreakdown)),
          findsOneWidget);
    });

    testWidgets('a completed workout can no longer be moved', (tester) async {
      logSession('ws1', 'w1', 'Push Day');
      await pumpDay(tester);

      await tapDay(tester, 5);

      expect(inSheet('Move to another date'), findsNothing);
    });

    testWidgets('the sheet shows its date', (tester) async {
      await pumpDay(tester);

      await tapDay(tester, 5);

      expect(inSheet('MONDAY, JAN 5'), findsOneWidget);
    });

    group('the week sheets', () {
      Future<void> tapBanner(WidgetTester tester, String label, {int restWeeks = 1}) async {
        fakes.mesocycles.store['m1'] =
            fakes.mesocycles.store['m1']!.copyWith(restWeeks: restWeeks);
        await pumpDay(tester);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      testWidgets('cancelling "Rest early" changes nothing', (tester) async {
        await tapBanner(tester, 'Rest early');

        await tester.tap(inSheet('Cancel'));
        await tester.pumpAndSettle();

        expect(fakes.mesocycles.store['m1']!.adjustments, isEmpty);
      });

      for (final (weeks, text) in [
        (1, 'After it passes,'),
        (2, 'After 2 rest weeks pass,'),
      ]) {
        testWidgets('"Rest early" says "$text" for $weeks rest week(s)', (tester) async {
          await tapBanner(tester, 'Rest early', restWeeks: weeks);

          expect(find.textContaining(text), findsOneWidget);
        });
      }

      testWidgets('"Adjust" numbers the rest weeks when there are two', (tester) async {
        await tapBanner(tester, 'Adjust', restWeeks: 2);

        await tester.drag(find.byType(CupertinoPicker), const Offset(0, -44 * 5));
        await tester.pumpAndSettle();

        expect(find.text('Rest week 2'), findsOneWidget);
      });

      testWidgets('"Adjust" saves the picked week', (tester) async {
        await tapBanner(tester, 'Adjust');
        await tester.drag(find.byType(CupertinoPicker), const Offset(0, -44 * 2));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Set week'));
        await tester.pumpAndSettle();

        expect(fakes.mesocycles.store['m1']!.adjustments.single.targetCycleWeekIndex, 2);
      });
    });
  });
}
