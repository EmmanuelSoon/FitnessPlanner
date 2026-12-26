import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitness_planner/data/run_repository.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/presentation/run_detail_screen.dart';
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

void main() {
  late FakeRunRepository fakeRunRepo;

  setUp(() {
    fakeRunRepo = FakeRunRepository();
  });

  Future<void> pumpDetail(WidgetTester tester, RunSession run) => pumpApp(
        tester,
        RunDetailScreen(run: run),
        overrides: [
          runRepositoryProvider.overrideWithValue(fakeRunRepo),
          sessionRepositoryProvider.overrideWithValue(FakeSessionRepository()),
          mesocycleRepositoryProvider.overrideWithValue(FakeMesocycleRepository()),
          overrideRepositoryProvider.overrideWithValue(FakeOverrideRepository()),
          runOverrideRepositoryProvider.overrideWithValue(FakeRunOverrideRepository()),
          workoutRepositoryProvider.overrideWithValue(FakeWorkoutRepository()),
          notificationServiceProvider.overrideWithValue(SilentNotificationService()),
        ],
      );

  testWidgets('shows distance, pace, duration and manual source badge', (tester) async {
    final run = buildRunSession(id: 'r1');
    fakeRunRepo.store['r1'] = run;

    await pumpDetail(tester, run);

    // Distance/pace stat tiles render as one RichText (value + unit spans).
    expect(find.text('5.00 km', findRichText: true), findsOneWidget);
    expect(find.text('6:00 /km', findRichText: true), findsOneWidget); // 30min / 5km pace
    expect(find.text('Manual'), findsOneWidget);
    expect(find.text('30:00'), findsOneWidget); // 30-minute duration
  });

  testWidgets('shows optional fields only when present', (tester) async {
    final start = DateTime(2026, 1, 5, 7);
    final withExtras = RunSession(
      id: 'r1',
      startedAt: start,
      endedAt: start.add(const Duration(minutes: 30)),
      distanceMeters: 5000,
      avgHeartRate: 150,
      calories: 320,
      cadenceSpm: 170,
      notes: 'Felt great',
    );

    await pumpDetail(tester, withExtras);

    expect(find.text('150 bpm'), findsOneWidget);
    expect(find.text('320 kcal'), findsOneWidget);
    expect(find.text('170 spm'), findsOneWidget);
    expect(find.text('Felt great'), findsOneWidget);
  });

  testWidgets('deleting the run removes it and pops back', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final run = buildRunSession(id: 'r1');
    fakeRunRepo.store['r1'] = run;

    await pumpDetail(tester, run);
    await tester.tap(find.text('Delete run'));
    await tester.pumpAndSettle();

    expect(find.text('Delete run?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(fakeRunRepo.store.containsKey('r1'), isFalse);
    expect(find.byType(RunDetailScreen), findsNothing);
  });

  group('from another screen', () {
    late AppFakes fakes;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      fakes = AppFakes()..runs.store['r1'] = buildRunSession(id: 'r1');
    });

    Future<void> openDetail(WidgetTester tester) => pumpPushed(
          tester,
          RunDetailScreen(run: fakes.runs.store['r1']!),
          container: fakes.container(),
        );

    Future<void> edit(WidgetTester tester, {String? distance, String? notes}) async {
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      if (distance != null) {
        await tester.enterText(find.byType(TextField).first, distance);
      }
      if (notes != null) {
        await tester.ensureVisible(find.byType(TextField).last);
        await tester.enterText(find.byType(TextField).last, notes);
      }
      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows an edit after it is saved', (tester) async {
      await openDetail(tester);

      await edit(tester, distance: '6.00');

      expect(find.text('6.00 km', findRichText: true), findsOneWidget);
    });

    testWidgets('a second edit keeps the first one', (tester) async {
      await openDetail(tester);

      await edit(tester, distance: '6.00');
      await edit(tester, notes: 'Windy');

      expect(fakes.runs.store['r1']!.distanceMeters, 6000);
    });

    testWidgets('deleting closes the screen when rescheduling reminders fails', (tester) async {
      fakes.notifications.error = Exception('reminders failed');
      await openDetail(tester);

      await tester.ensureVisible(find.text('Delete run'));
      await tester.tap(find.text('Delete run'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(find.text('open'), findsOneWidget);
    });
  });
}
