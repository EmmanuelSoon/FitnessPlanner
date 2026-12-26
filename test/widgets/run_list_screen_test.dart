import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/data/run_repository.dart';
import 'package:fitness_planner/presentation/run_detail_screen.dart';
import 'package:fitness_planner/presentation/run_list_screen.dart';
import 'package:fitness_planner/services/health_service.dart';
import 'package:fitness_planner/theme/app_theme.dart';
import 'package:fitness_planner/data/mesocycle_repository.dart';
import 'package:fitness_planner/data/override_repository.dart';
import 'package:fitness_planner/data/run_override_repository.dart';
import 'package:fitness_planner/data/session_repository.dart';
import 'package:fitness_planner/data/workout_repository.dart';
import 'package:fitness_planner/services/notification_service.dart';

import '../support/app_fakes.dart';
import '../support/fake_repositories.dart';
import '../support/fixtures.dart';
import '../support/pump_app.dart';
import '../support/reminder_fakes.dart';

class MockHealthService extends Mock implements HealthService {}

void main() {
  late FakeRunRepository fakeRunRepo;
  late MockHealthService mockHealthService;

  setUpAll(() {
    registerFallbackValue(DateTime(2026, 1, 1));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeRunRepo = FakeRunRepository();
    mockHealthService = MockHealthService();
    when(() => mockHealthService.fetchRuns(
          since: any(named: 'since'),
          requestPermission: any(named: 'requestPermission'),
          skip: any(named: 'skip'),
        ))
        .thenAnswer((_) async => []);
  });

  Future<void> pumpList(WidgetTester tester) => pumpApp(
        tester,
        const RunListScreen(),
        overrides: [
          runRepositoryProvider.overrideWithValue(fakeRunRepo),
          healthServiceProvider.overrideWithValue(mockHealthService),
          sessionRepositoryProvider.overrideWithValue(FakeSessionRepository()),
          mesocycleRepositoryProvider.overrideWithValue(FakeMesocycleRepository()),
          overrideRepositoryProvider.overrideWithValue(FakeOverrideRepository()),
          runOverrideRepositoryProvider.overrideWithValue(FakeRunOverrideRepository()),
          workoutRepositoryProvider.overrideWithValue(FakeWorkoutRepository()),
          notificationServiceProvider.overrideWithValue(SilentNotificationService()),
        ],
      );

  testWidgets('shows the empty state and its log CTA when there are no runs', (tester) async {
    await pumpList(tester);
    await tester.pumpAndSettle();

    expect(find.text('No runs yet'), findsOneWidget);
  });

  testWidgets('renders saved runs as cards', (tester) async {
    fakeRunRepo.store['r1'] = buildRunSession(id: 'r1');

    await pumpList(tester);
    await tester.pumpAndSettle();

    expect(find.text('Easy Run'), findsOneWidget);
    expect(find.text('No runs yet'), findsNothing);
  });

  testWidgets('silently imports new runs from Health Connect on open', (tester) async {
    when(() => mockHealthService.fetchRuns(
          since: any(named: 'since'),
          requestPermission: any(named: 'requestPermission'),
          skip: any(named: 'skip'),
        ))
        .thenAnswer((_) async => [buildRunSession(id: 'hc_1', startedAt: DateTime(2026, 2, 1))]);

    await pumpList(tester);
    await tester.pumpAndSettle();

    expect(fakeRunRepo.store.containsKey('hc_1'), isTrue);
    // Silent sync suppresses the "imported" snackbar unless something changed —
    // here something did change, so it should surface.
    expect(find.text('1 run imported.'), findsOneWidget);
  });

  testWidgets('tapping the sync button re-syncs and shows "Already up to date." when nothing new', (tester) async {
    await pumpList(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.sync_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Already up to date.'), findsOneWidget);
  });

  testWidgets('tapping a run card navigates to its detail screen', (tester) async {
    fakeRunRepo.store['r1'] = buildRunSession(id: 'r1');

    await pumpList(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Easy Run'));
    await tester.pumpAndSettle();

    expect(find.byType(RunDetailScreen), findsOneWidget);
  });

  testWidgets('deleting a run from its card removes it from the list', (tester) async {
    fakeRunRepo.store['r1'] = buildRunSession(id: 'r1');

    await pumpList(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Delete run?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(fakeRunRepo.store.containsKey('r1'), isFalse);
    expect(find.text('No runs yet'), findsOneWidget);
  });

  testWidgets('the "Runs" headline aligns to the same left edge as the cards, not centred', (tester) async {
    fakeRunRepo.store['r1'] = buildRunSession(id: 'r1');
    await pumpList(tester);
    await tester.pumpAndSettle();

    final headline = tester.getTopLeft(find.text('Runs')).dx;
    final card = tester.getTopLeft(
      find.byWidgetPredicate((w) => w.runtimeType.toString() == '_RunCard'),
    ).dx;

    expect(headline, card);
  });

  testWidgets('the "Runs" headline uses the shared headline text scale', (tester) async {
    await pumpList(tester);
    await tester.pumpAndSettle();

    final headline = tester.widget<Text>(find.text('Runs'));

    expect(headline.style?.fontSize, kTextHeadline);
  });

  group('asking for Health Connect access', () {
    late AppFakes fakes;

    Future<void> pumpRuns(WidgetTester tester) =>
        pumpApp(tester, const RunListScreen(), container: fakes.container());

    setUp(() => fakes = AppFakes());

    testWidgets('does not happen when the app opens', (tester) async {
      await pumpRuns(tester);

      expect(fakes.health.requestedPermission, [false]);
    });

    testWidgets('happens when Sync is tapped', (tester) async {
      await pumpRuns(tester);

      await tester.tap(find.byIcon(Icons.sync_rounded));
      await tester.pumpAndSettle();

      expect(fakes.health.requestedPermission.last, isTrue);
    });
  });
}
