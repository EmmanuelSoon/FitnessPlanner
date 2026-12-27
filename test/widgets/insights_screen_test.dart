import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/data/run_repository.dart';
import 'package:fitness_planner/data/session_repository.dart';
import 'package:fitness_planner/domain/insights/ranked_lifts.dart';
import 'package:fitness_planner/domain/models/logged_set.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';
import 'package:fitness_planner/presentation/insights_screen.dart';
import 'package:fitness_planner/presentation/lift_detail_screen.dart';
import 'package:fitness_planner/presentation/widgets/insights/insights_common.dart';
import 'package:fitness_planner/providers/run_providers.dart';
import 'package:fitness_planner/data/mesocycle_repository.dart';
import 'package:fitness_planner/data/override_repository.dart';
import 'package:fitness_planner/data/run_override_repository.dart';
import 'package:fitness_planner/data/workout_repository.dart';
import 'package:fitness_planner/services/notification_service.dart';
import 'package:fitness_planner/domain/insights/insights_window.dart';

import '../support/fake_repositories.dart';
import '../support/fixtures.dart';
import '../support/pump_app.dart';
import '../support/reminder_fakes.dart';
import '../support/app_fakes.dart';

DateTime _mondayOf(DateTime dt) {
  final day = DateTime(dt.year, dt.month, dt.day);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

// The page is a single vertical ListView, so `scrollUntilVisible`'s default
// (find.byType(Scrollable)) pins to it without ambiguity.
final Finder _outerScrollable = find.byType(Scrollable).first;

WorkoutSession _liftSession({
  required String id,
  required DateTime startedAt,
  String exerciseName = 'Bench Press',
  required double weight,
  int reps = 5,
}) => WorkoutSession(
  id: id,
  workoutId: 'w1',
  workoutName: 'Push Day',
  startedAt: startedAt,
  endedAt: startedAt.add(const Duration(minutes: 45)),
  completed: true,
  sets: [
    LoggedSet(
      exerciseName: exerciseName,
      targetReps: reps,
      targetWeight: weight,
      actualReps: reps,
      actualWeight: weight,
      skipped: false,
    ),
  ],
);

WorkoutSession _categorySession({
  required String id,
  required DateTime startedAt,
  required String category,
  required int setCount,
  String exerciseName = 'Squat',
}) => WorkoutSession(
  id: id,
  workoutId: 'w1',
  workoutName: 'Leg Day',
  startedAt: startedAt,
  endedAt: startedAt.add(const Duration(minutes: 45)),
  completed: true,
  sets: [
    for (var i = 0; i < setCount; i++)
      LoggedSet(
        exerciseName: exerciseName,
        targetReps: 8,
        targetWeight: 60,
        actualReps: 8,
        actualWeight: 60,
        skipped: false,
        category: category,
      ),
  ],
);

void main() {
  late FakeSessionRepository fakeRepo;
  late FakeRunRepository fakeRunRepo;

  setUp(() {
    fakeRepo = FakeSessionRepository();
    fakeRunRepo = FakeRunRepository();
  });

  Future<void> pumpInsights(WidgetTester tester) => pumpApp(
        tester,
        const InsightsScreen(),
        overrides: [
          sessionRepositoryProvider.overrideWithValue(fakeRepo),
          runRepositoryProvider.overrideWithValue(fakeRunRepo),
        ],
      );

  testWidgets('shows the empty state when there are no sessions', (tester) async {
    await pumpInsights(tester);

    expect(find.text('No sessions yet'), findsOneWidget);
  });

  testWidgets('does not show the empty state when there are no workout sessions but a run is logged',
      (tester) async {
    fakeRunRepo.store['r1'] = buildRunSession(id: 'r1', startedAt: DateTime(2026, 1, 5));

    await pumpInsights(tester);

    expect(find.text('No sessions yet'), findsNothing);
    expect(find.text('Strength'), findsOneWidget); // the mode toggle is showing
  });

  testWidgets('defaults to Running mode when there are runs but no workout sessions', (tester) async {
    final thisWeek = _mondayOf(DateTime.now());
    fakeRunRepo.store['r1'] = buildRunSession(
      id: 'r1',
      startedAt: thisWeek.add(const Duration(days: 1, hours: 7)),
    );

    await pumpInsights(tester);

    expect(find.text('Distance over time'.toUpperCase()), findsOneWidget);
    expect(find.text('5.0'), findsWidgets); // distance: strip cell + distance card
  });

  testWidgets('shows insufficient-data copy and an empty ledger message when no lift has enough sessions',
      (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));

    await pumpInsights(tester);

    expect(find.textContaining('Not enough data yet.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('liftLedger')),
        matching: find.textContaining('Log four sessions'),
      ),
      findsOneWidget,
    );
  });

  // Four sessions, reps==1 (so estimatedOneRm is exactly the logged weight),
  // spanning 24 days: start window mean(60,65)=62.5, current window
  // mean(70,75)=72.5 — a +16.0% single progressing lift.
  void seedFourSessionProgressingLift(FakeSessionRepository fakeRepo) {
    final start = DateTime.now().subtract(const Duration(days: 24));
    for (var i = 0; i < 4; i++) {
      fakeRepo.store['ws$i'] = _liftSession(
        id: 'ws$i',
        startedAt: start.add(Duration(days: i * 8)),
        weight: 60 + i * 5,
        reps: 1,
      );
    }
  }

  testWidgets('the lift ledger shows a lift once it has four sessions spanning three weeks', (tester) async {
    seedFourSessionProgressingLift(fakeRepo);

    await pumpInsights(tester);

    final ledger = find.byKey(const ValueKey('liftLedger'));
    expect(find.descendant(of: ledger, matching: find.text('Bench Press')), findsOneWidget);
  });

  testWidgets('the ledger shows the averaged start and current values for a lift', (tester) async {
    seedFourSessionProgressingLift(fakeRepo);

    await pumpInsights(tester);

    final ledger = find.byKey(const ValueKey('liftLedger'));
    expect(find.descendant(of: ledger, matching: find.text('62.5→72.5')), findsOneWidget);
  });

  testWidgets('the ledger shows the percent change for a progressing lift', (tester) async {
    seedFourSessionProgressingLift(fakeRepo);

    await pumpInsights(tester);

    final ledger = find.byKey(const ValueKey('liftLedger'));
    expect(find.descendant(of: ledger, matching: find.text('+16.0%')), findsOneWidget);
  });

  testWidgets('the verdict headline counts a single progressing lift', (tester) async {
    seedFourSessionProgressingLift(fakeRepo);

    await pumpInsights(tester);

    expect(find.textContaining('One of one lift is moving.'), findsOneWidget);
  });

  testWidgets('tapping a ledger row opens that lift\'s detail screen', (tester) async {
    seedFourSessionProgressingLift(fakeRepo);

    await pumpInsights(tester);
    final ledger = find.byKey(const ValueKey('liftLedger'));
    await tester.tap(find.descendant(of: ledger, matching: find.text('Bench Press')));
    await tester.pumpAndSettle();

    expect(find.byType(LiftDetailScreen), findsOneWidget);
    expect(find.text('Bench Press'), findsWidgets);
  });

  testWidgets("a lift's detail screen gets only that lift's sets and records, and the window start", (tester) async {
    seedFourSessionProgressingLift(fakeRepo);
    fakeRepo.store['other'] = _liftSession(
      id: 'other',
      startedAt: DateTime.now().subtract(const Duration(days: 2)),
      exerciseName: 'Squat',
      weight: 100,
    );

    await pumpInsights(tester);
    final ledger = find.byKey(const ValueKey('liftLedger'));
    await tester.tap(find.descendant(of: ledger, matching: find.text('Bench Press')));
    await tester.pumpAndSettle();

    final detail = tester.widget<LiftDetailScreen>(find.byType(LiftDetailScreen));
    final monday = _mondayOf(DateTime.now());
    expect(detail.setsBySessionId.keys, unorderedEquals(['ws0', 'ws1', 'ws2', 'ws3']));
    expect(detail.records.map((r) => r.label).toSet(), {'Bench Press'});
    expect(detail.windowStart, DateTime(monday.year, monday.month, monday.day - 7 * 7));
  });

  testWidgets('a bodyweight (reps-only) lift also appears in the ledger, not just weighted lifts', (tester) async {
    final start = DateTime.now().subtract(const Duration(days: 24));
    for (var i = 0; i < 4; i++) {
      fakeRepo.store['ws$i'] = _liftSession(
        id: 'ws$i',
        exerciseName: 'Pull-up',
        startedAt: start.add(Duration(days: i * 8)),
        weight: 0,
        reps: 6 + i,
      );
    }

    await pumpInsights(tester);

    expect(
      find.descendant(of: find.byKey(const ValueKey('liftLedger')), matching: find.text('Pull-up')),
      findsOneWidget,
    );
  });

  testWidgets('a lift with fewer than four sessions is excluded from the ledger', (tester) async {
    final start = DateTime.now().subtract(const Duration(days: 16));
    for (var i = 0; i < 3; i++) {
      fakeRepo.store['ws$i'] = _liftSession(
        id: 'ws$i',
        startedAt: start.add(Duration(days: i * 8)),
        weight: 60,
      );
    }

    await pumpInsights(tester);

    expect(
      find.descendant(of: find.byKey(const ValueKey('liftLedger')), matching: find.text('Bench Press')),
      findsNothing,
    );
  });

  testWidgets('switching the window to 6M reveals a lift whose sessions are older than 8 weeks', (tester) async {
    final start = DateTime.now().subtract(const Duration(days: 100));
    for (var i = 0; i < 4; i++) {
      fakeRepo.store['ws$i'] =
          _liftSession(id: 'ws$i', startedAt: start.add(Duration(days: i * 8)), weight: 60 + i * 5);
    }

    await pumpInsights(tester);
    expect(
      find.descendant(of: find.byKey(const ValueKey('liftLedger')), matching: find.text('Bench Press')),
      findsNothing,
    );

    await tester.tap(find.text('6M'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: find.byKey(const ValueKey('liftLedger')), matching: find.text('Bench Press')),
      findsOneWidget,
    );
  });

  testWidgets("this week's sets card shows a category's working-set count and load band", (tester) async {
    final thisWeekStart = _mondayOf(DateTime.now());
    fakeRepo.store['ws-2'] = _categorySession(
      id: 'ws-2',
      startedAt: thisWeekStart.subtract(const Duration(days: 14, hours: -9)),
      category: 'Legs',
      setCount: 4,
    );
    fakeRepo.store['ws-1'] = _categorySession(
      id: 'ws-1',
      startedAt: thisWeekStart.subtract(const Duration(days: 7, hours: -9)),
      category: 'Legs',
      setCount: 4,
    );
    fakeRepo.store['ws-0'] = _categorySession(
      id: 'ws-0',
      startedAt: thisWeekStart.add(const Duration(days: 1, hours: 9)),
      category: 'Legs',
      setCount: 8,
    );

    await pumpInsights(tester);

    expect(find.textContaining('8 working sets'), findsOneWidget);
    expect(find.text('Legs'), findsOneWidget);
    expect(find.text('heavy'), findsOneWidget);
  });

  testWidgets("this week's sets header also shows this week's session count", (tester) async {
    final thisWeekStart = _mondayOf(DateTime.now());
    fakeRepo.store['ws-0'] = _categorySession(
      id: 'ws-0',
      startedAt: thisWeekStart.add(const Duration(days: 1, hours: 9)),
      category: 'Legs',
      setCount: 8,
    );

    await pumpInsights(tester);

    expect(find.textContaining('1 session ·'), findsOneWidget);
  });

  testWidgets('the All sessions row navigates to the full session list', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1');

    await pumpInsights(tester);

    // The row sits below the fold once Recent records is on screen, so it
    // isn't built yet — scroll it into the sliver's cache extent first.
    await tester.scrollUntilVisible(find.text('All sessions'), 300, scrollable: _outerScrollable);
    await tester.tap(find.text('All sessions'));
    await tester.pumpAndSettle();

    expect(find.text('Push Day'), findsOneWidget);
  });

  testWidgets('shows a no-records message under Recent records when every set was skipped', (tester) async {
    fakeRepo.store['ws1'] = WorkoutSession(
      id: 'ws1',
      workoutId: 'w1',
      workoutName: 'Push Day',
      startedAt: DateTime(2026, 1, 5),
      endedAt: DateTime(2026, 1, 5, 1),
      completed: true,
      sets: [
        LoggedSet(
          exerciseName: 'Bench Press',
          targetReps: 8,
          targetWeight: 60,
          actualReps: 8,
          actualWeight: 60,
          skipped: true,
        ),
      ],
    );

    await pumpInsights(tester);

    expect(find.text('Recent records'.toUpperCase()), findsOneWidget);
    expect(find.textContaining('No records yet'), findsOneWidget);
  });

  testWidgets('shows the top personal records under Recent records', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));

    await pumpInsights(tester);

    expect(find.text('Recent records'.toUpperCase()), findsOneWidget);
    expect(find.text('HEAVIEST WEIGHT'), findsOneWidget);
    expect(find.text('Bench Press'), findsWidgets);
  });

  testWidgets('See all navigates to the full records screen', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));

    await pumpInsights(tester);

    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();

    expect(find.text('Records'), findsOneWidget);
  });

  testWidgets(
      'switching to Running mode shows the weekly running stats, distance/pace charts, and a fastest-pace record',
      (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));
    final thisWeek = _mondayOf(DateTime.now());
    fakeRunRepo.store['r1'] = buildRunSession(
      id: 'r1',
      startedAt: thisWeek.add(const Duration(days: 1, hours: 7)),
    ); // 5km / 30min = 6:00/km, per buildRunSession's defaults

    await pumpInsights(tester);

    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();

    expect(find.text('Distance over time'.toUpperCase()), findsOneWidget);
    expect(find.text('Pace trend'.toUpperCase()), findsOneWidget);
    expect(find.text('5.0'), findsWidgets); // distance: strip cell + distance card
    expect(find.text('6:00'), findsWidgets); // avg pace: strip cell + fastest-pace PR card
    expect(find.text('FASTEST PACE'), findsOneWidget);
  });

  for (final (label, caption) in [
    ('8W', 'last 8 weeks'),
    ('6M', 'last 6 months'),
    ('1Y', 'last year'),
    ('All', 'your full history'),
  ]) {
    testWidgets('the $label window is described as "$caption"', (tester) async {
      seedFourSessionProgressingLift(fakeRepo);

      await pumpInsights(tester);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      expect(find.textContaining('top three sets averaged, $caption.'), findsOneWidget);
    });
  }

  /// One run in the first week of the distance chart, and 5 km this week.
  void seedDistanceChange({required double firstWeekMeters}) {
    final monday = _mondayOf(DateTime.now());
    final firstWeek = DateTime(monday.year, monday.month, monday.day - 7 * 7, 7);
    fakeRunRepo.store['first'] = RunSession(
      id: 'first',
      startedAt: firstWeek,
      endedAt: firstWeek.add(const Duration(minutes: 30)),
      distanceMeters: firstWeekMeters,
      runType: RunType.easy,
    );
    fakeRunRepo.store['now'] = buildRunSession(id: 'now', startedAt: monday); // 5 km
  }

  for (final (change, firstWeekMeters, arrow, percent) in [
    ('an increase', 4000.0, Icons.arrow_upward_rounded, '25%'),
    ('a decrease', 10000.0, Icons.arrow_downward_rounded, '50%'),
  ]) {
    testWidgets('$change in distance shows the matching arrow', (tester) async {
      seedDistanceChange(firstWeekMeters: firstWeekMeters);

      await pumpInsights(tester);

      expect(find.byIcon(arrow), findsOneWidget);
    });

    testWidgets('$change in distance shows the percentage', (tester) async {
      seedDistanceChange(firstWeekMeters: firstWeekMeters);

      await pumpInsights(tester);

      expect(find.text(percent), findsOneWidget);
    });
  }

  testWidgets('the distance change is compared with seven weeks ago', (tester) async {
    seedDistanceChange(firstWeekMeters: 4000);

    await pumpInsights(tester);

    expect(find.text('vs 7w ago'), findsOneWidget);
  });

  test('counts are grouped in thousands', () {
    expect([999, 1000, 1234567].map(fmtCount), ['999', '1,000', '1,234,567']);
  });

  testWidgets('Strength mode filters the fastest-pace record out of Recent records', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));
    fakeRunRepo.store['r1'] = buildRunSession(id: 'r1', startedAt: DateTime(2026, 1, 5));

    await pumpInsights(tester);

    expect(find.text('FASTEST PACE'), findsNothing);
  });

  testWidgets('shows a no-records message for Running when no runs are logged', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));

    await pumpInsights(tester);

    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();

    expect(find.textContaining('No records yet — log a run'), findsOneWidget);
  });

  testWidgets('without any runs, the pace trend says so without naming a type', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));

    await pumpInsights(tester);
    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();

    expect(find.text('No runs logged in the last 8 weeks.'), findsOneWidget);
  });

  testWidgets('no run-type selector shows when every logged run shares one type', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));
    fakeRunRepo.store['r1'] = buildRunSession(id: 'r1', startedAt: DateTime(2026, 1, 5));

    await pumpInsights(tester);
    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();

    expect(find.text('Easy'), findsNothing);
  });

  testWidgets('a run-type selector appears once more than one type is logged', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));
    fakeRunRepo.store['r1'] =
        buildRunSession(id: 'r1', startedAt: DateTime(2026, 1, 5)); // easy, per the fixture default
    fakeRunRepo.store['r2'] = RunSession(
      id: 'r2',
      startedAt: DateTime(2026, 1, 12, 7),
      endedAt: DateTime(2026, 1, 12, 7, 20),
      distanceMeters: 4000,
      runType: RunType.tempo,
    );

    await pumpInsights(tester);
    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Easy'), findsOneWidget);
    expect(find.text('Tempo'), findsOneWidget);
  });

  testWidgets('selecting a run type filters the pace trend to only that type\'s runs', (tester) async {
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));
    final thisWeek = _mondayOf(DateTime.now());
    fakeRunRepo.store['r1'] = buildRunSession(
      id: 'r1',
      startedAt: thisWeek.add(const Duration(days: 1, hours: 7)),
    ); // easy, inside the 8-week window
    fakeRunRepo.store['r2'] = RunSession(
      id: 'r2',
      // Outside the 8-week window, so filtering to Tempo alone leaves the
      // pace trend with no data in range, unlike the unfiltered "All" view.
      startedAt: thisWeek.subtract(const Duration(days: 100)),
      endedAt: thisWeek.subtract(const Duration(days: 100)).add(const Duration(minutes: 20)),
      distanceMeters: 4000,
      runType: RunType.tempo,
    );

    await pumpInsights(tester);
    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();
    expect(find.textContaining('logged in the last 8 weeks.'), findsNothing);

    await tester.tap(find.text('Tempo'));
    await tester.pumpAndSettle();

    expect(find.textContaining('No "Tempo" runs logged in the last 8 weeks.'), findsOneWidget);
  });

  testWidgets('the run-type filter resets once the selected type has no runs left', (tester) async {
    final thisWeek = _mondayOf(DateTime.now());
    fakeRepo.store['ws1'] = buildWorkoutSession(id: 'ws1', startedAt: DateTime(2026, 1, 5));
    fakeRunRepo.store['r1'] =
        buildRunSession(id: 'r1', startedAt: thisWeek.add(const Duration(days: 1, hours: 7))); // easy
    fakeRunRepo.store['r2'] = RunSession(
      id: 'r2',
      startedAt: thisWeek.add(const Duration(days: 2, hours: 7)),
      endedAt: thisWeek.add(const Duration(days: 2, hours: 7, minutes: 20)),
      distanceMeters: 4000,
      runType: RunType.tempo,
    );

    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        sessionRepositoryProvider.overrideWithValue(fakeRepo),
        runRepositoryProvider.overrideWithValue(fakeRunRepo),
        mesocycleRepositoryProvider.overrideWithValue(FakeMesocycleRepository()),
        overrideRepositoryProvider.overrideWithValue(FakeOverrideRepository()),
        runOverrideRepositoryProvider.overrideWithValue(FakeRunOverrideRepository()),
        workoutRepositoryProvider.overrideWithValue(FakeWorkoutRepository()),
        notificationServiceProvider.overrideWithValue(SilentNotificationService()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(runsProvider.future);
    await pumpApp(tester, const InsightsScreen(), container: container);

    await tester.tap(find.text('Running'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tempo'));
    await tester.pumpAndSettle();
    expect(find.text('Tempo'), findsOneWidget);

    // The only Tempo run is deleted out from under the current selection —
    // simulating the run being edited/removed while its filter is active.
    await container.read(runsProvider.notifier).deleteRun('r2');
    await tester.pumpAndSettle();

    expect(find.text('Tempo'), findsNothing);
    expect(find.textContaining('logged in the last 8 weeks.'), findsNothing);
  });

  group('the summary caption', () {
    /// Four weekly sessions, with one exercise per entry of [weights].
    Future<void> pumpLifts(WidgetTester tester, Map<String, double> weights) async {
      final thisWeek = _mondayOf(DateTime.now());
      weights.forEach((name, weight) {
        for (var i = 0; i < 4; i++) {
          fakeRepo.store['$name$i'] = _liftSession(
            id: '$name$i',
            startedAt: thisWeek.subtract(Duration(days: 7 * i)),
            exerciseName: name,
            weight: weight,
            reps: 10 - i,
          );
        }
      });
      await pumpInsights(tester);
    }

    testWidgets('says "Estimated 1RM" for weighted lifts', (tester) async {
      await pumpLifts(tester, {'Bench Press': 60});

      expect(find.text('Estimated 1RM, top three sets averaged, last 8 weeks.'), findsOneWidget);
    });

    testWidgets('says "Reps" for bodyweight lifts', (tester) async {
      await pumpLifts(tester, {'Pull-up': 0});

      expect(find.text('Reps, top three sets averaged, last 8 weeks.'), findsOneWidget);
    });

    testWidgets('names no measure when the lifts have different ones', (tester) async {
      await pumpLifts(tester, {'Bench Press': 60, 'Pull-up': 0});

      expect(find.text('Top three sets averaged, last 8 weeks.'), findsOneWidget);
    });
  });

  group('after a new week starts', () {
    late AppFakes fakes;

    // Sunday evening, then Monday morning.
    Future<void> passSunday(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      fakes = AppFakes()..now = DateTime(2026, 2, 1, 22);
      for (var i = 0; i < 4; i++) {
        fakes.sessions.store['s$i'] = _liftSession(
          id: 's$i',
          startedAt: DateTime(2026, 1, 31 - 7 * i, 9),
          weight: 60,
        );
      }
      await pumpApp(tester, const InsightsScreen(), container: fakes.container());
      fakes.now = DateTime(2026, 2, 2, 8);
    }

    testWidgets("returning to the app no longer counts last week's sessions", (tester) async {
      await passSunday(tester);
      await tester.scrollUntilVisible(find.textContaining('1 session ·'), 200,
          scrollable: _outerScrollable);

      await leaveAndResume(tester);

      expect(find.textContaining('0 sessions ·'), findsOneWidget);
    });

    testWidgets('lift details use the time that the screen shows', (tester) async {
      await passSunday(tester);

      await tester.tap(find.text('Bench Press').first);
      await tester.pumpAndSettle();

      final detail = tester.widget<LiftDetailScreen>(find.byType(LiftDetailScreen));
      expect(detail.windowStart,
          windowStartFor(InsightsWindow.eightWeeks, const [], DateTime(2026, 2, 1, 22)));
    });
  });

  group('the pace trend with only runs without a distance', () {
    Future<void> pumpRunning(WidgetTester tester) async {
      final now = DateTime.now();
      fakeRunRepo.store['r1'] = RunSession(
        id: 'r1',
        startedAt: now,
        endedAt: now.add(const Duration(minutes: 30)),
        distanceMeters: 0,
        runType: RunType.tempo,
      );
      fakeRunRepo.store['r2'] = buildRunSession(
        id: 'r2',
        startedAt: DateTime.now().subtract(const Duration(days: 100)),
      );
      await pumpInsights(tester);
      await tester.scrollUntilVisible(find.text('Average pace'), 200, scrollable: _outerScrollable);
      await tester.pumpAndSettle();
    }

    testWidgets('says that they have no distance', (tester) async {
      await pumpRunning(tester);

      expect(find.text('No runs with a distance in the last 8 weeks.'), findsOneWidget);
    });

    testWidgets('names the selected type', (tester) async {
      await pumpRunning(tester);

      await tester.tap(find.text('Tempo').first);
      await tester.pumpAndSettle();

      expect(find.text('No "Tempo" runs with a distance in the last 8 weeks.'), findsOneWidget);
    });
  });
}
