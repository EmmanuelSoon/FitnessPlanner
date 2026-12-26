import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/presentation/workout_list_screen.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/theme/app_theme.dart';

import '../support/app_fakes.dart';
import '../support/fake_repositories.dart';
import '../support/fixtures.dart';
import '../support/pump_app.dart';

void main() {
  late AppFakes fakes;
  late FakeWorkoutRepository fakeRepo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakes = AppFakes();
    fakeRepo = fakes.workouts;
  });

  Future<void> pumpList(WidgetTester tester) => pumpApp(
        tester,
        const WorkoutListScreen(),
        container: fakes.container(),
      );

  testWidgets('shows the empty state and its create CTA when there are no workouts', (tester) async {
    await pumpList(tester);

    expect(find.text('Nothing here yet.'), findsOneWidget);

    await tester.tap(find.text('Create your first workout'));
    await tester.pumpAndSettle();

    expect(find.text('New workout'), findsOneWidget);
  });

  testWidgets('renders saved workouts as cards', (tester) async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1', name: 'Push Day');

    await pumpList(tester);

    expect(find.text('Push Day'), findsOneWidget);
    expect(find.text('Nothing here yet.'), findsNothing);
  });

  testWidgets('renders the workout\'s chosen icon on its card instead of the generic dumbbell', (tester) async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1', name: 'Cardio Day', icon: 'cardio');

    await pumpList(tester);

    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(find.byIcon(Icons.fitness_center_rounded), findsNothing);
  });

  testWidgets('edit action opens CreateWorkoutScreen pre-filled for that workout', (tester) async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1', name: 'Push Day');
    await pumpList(tester);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Edit workout'), findsOneWidget);
    expect(find.text('Push Day'), findsOneWidget);
  });

  testWidgets('delete action confirms then removes the workout', (tester) async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1', name: 'Push Day');
    await pumpList(tester);

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Delete "Push Day"?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(fakeRepo.store.containsKey('w1'), isFalse);
    expect(find.text('Nothing here yet.'), findsOneWidget);
  });

  testWidgets('the "Workouts" headline aligns to the same left edge as the cards', (tester) async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1', name: 'Push Day');
    await pumpList(tester);

    final headline = tester.getTopLeft(find.text('Workouts')).dx;
    final card = tester.getTopLeft(find.byType(WorkoutListCard).first).dx;

    expect(headline, card);
  });

  testWidgets('the "Workouts" headline uses the shared headline text scale', (tester) async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1', name: 'Push Day');
    await pumpList(tester);

    final headline = tester.widget<Text>(find.text('Workouts'));

    expect(headline.style?.fontSize, kTextHeadline);
  });

  testWidgets('the date eyebrow label uses the shared label text scale', (tester) async {
    fakeRepo.store['w1'] = buildWorkout(id: 'w1', name: 'Push Day');
    await pumpList(tester);

    final dateLabel = tester.widget<Text>(
      find.byWidgetPredicate(
        (w) => w is Text && (w.data?.contains(RegExp(r'^[A-Z]+ · ')) ?? false),
      ),
    );

    expect(dateLabel.style?.fontSize, kTextLabel);
  });

  testWidgets('returning to the app the next day shows the new date', (tester) async {
    fakeRepo.store['w1'] = buildWorkout();
    await pumpList(tester);
    fakes.now = fakes.now.add(const Duration(days: 1));

    await leaveAndResume(tester);

    expect(find.text('TUESDAY · JAN 6'), findsOneWidget);
  });

  group('the delete dialog', () {
    Future<void> openDialog(WidgetTester tester) async {
      fakeRepo.store['w1'] = buildWorkout(); // One group of two exercises.
      await pumpList(tester);
      await tester.tap(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();
    }

    testWidgets('counts exercises, not groups', (tester) async {
      await openDialog(tester);

      expect(find.textContaining('its 2 exercises'), findsOneWidget);
    });

    testWidgets('says that the workout leaves the plan', (tester) async {
      await openDialog(tester);

      expect(find.textContaining('removed from your plan'), findsOneWidget);
    });
  });
}
