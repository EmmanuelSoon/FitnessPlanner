import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show Icons, MaterialPageRoute, Scaffold, TextButton;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/data/mesocycle_repository.dart';
import 'package:fitness_planner/data/override_repository.dart';
import 'package:fitness_planner/data/run_override_repository.dart';
import 'package:fitness_planner/data/run_repository.dart';
import 'package:fitness_planner/data/session_repository.dart';
import 'package:fitness_planner/data/workout_repository.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';
import 'package:fitness_planner/presentation/widgets/timer_ring.dart';
import 'package:fitness_planner/presentation/workout_complete_screen.dart';
import 'package:fitness_planner/presentation/workout_session_screen.dart';
import 'package:fitness_planner/services/notification_service.dart';

import '../support/fake_repositories.dart';
import '../support/pump_app.dart';
import '../support/reminder_fakes.dart';

/// A single exercise, 2 sets, 45s rest between them — big enough to exercise
/// rest/pause/skip without a giant test.
Workout _twoSetWorkout({Duration restTime = const Duration(seconds: 45)}) => Workout(
      id: 'w1',
      name: 'Test Workout',
      exercises: [
        Superset(
          id: 's1',
          exercises: [
            Exercise(name: 'Squat', reps: 10, sets: 2, restTime: restTime, weight: 50),
          ],
          sets: 2,
          restAfterSet: restTime,
        ),
      ],
    );

/// One set of squats with no rest, so completing it finishes the workout.
Workout _oneSetWorkout() => Workout(
      id: 'w1',
      name: 'Test Workout',
      exercises: [
        Superset(
          id: 's1',
          exercises: [Exercise(name: 'Squat', reps: 10, sets: 1, restTime: Duration.zero, weight: 50)],
          sets: 1,
          restAfterSet: Duration.zero,
        ),
      ],
    );

/// One set of squats, then a final 20s plank with no rest between them.
Workout _squatThenHoldWorkout() => Workout(
      id: 'w1',
      name: 'Test Workout',
      exercises: [
        ..._oneSetWorkout().exercises,
        Superset(
          id: 's2',
          exercises: [
            Exercise(
              name: 'Plank',
              reps: 0,
              sets: 1,
              restTime: Duration.zero,
              timedDuration: const Duration(seconds: 20),
            ),
          ],
          sets: 1,
          restAfterSet: Duration.zero,
        ),
      ],
    );

/// Records every save attempt, and can hold a save open or make it fail.
class _ControlledSessionRepository extends FakeSessionRepository {
  final List<WorkoutSession> attempts = [];
  Completer<void>? gate;
  bool failBeforeStoring = false;
  bool failAfterStoring = false;
  bool failReload = false;

  @override
  List<WorkoutSession> getAll() =>
      failReload ? throw Exception('reload failed') : super.getAll();

  @override
  Future<void> save(WorkoutSession session) async {
    attempts.add(session);
    await gate?.future;
    if (failBeforeStoring) throw Exception('save failed');
    await super.save(session);
    if (failAfterStoring) throw Exception('failed after storing');
  }
}

/// Never finishes rescheduling reminders.
class _HangingNotificationService extends Fake implements NotificationService {
  @override
  dynamic noSuchMethod(Invocation invocation) => Completer<void>().future;
}

/// The big number on the rest and hold views. The font size tells it apart
/// from the elapsed time.
String _timerLabel(WidgetTester tester) => tester
    .widget<Text>(find.byWidgetPredicate((w) => w is Text && w.style?.fontSize == 72))
    .data!;

double _ringProgress(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((w) => w.painter)
    .whereType<TimerRingPainter>()
    .single
    .progress;

Future<void> _openExitSheet(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.close_rounded));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.text('Exit workout?'), findsOneWidget);
}

Future<void> _dismissExitSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(10, 10));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.text('Exit workout?'), findsNothing);
}

void main() {
  late FakeSessionRepository fakeSessionRepo;

  setUp(() {
    // Saving a session also reschedules reminders, which reads these. Without
    // them the save never finishes.
    SharedPreferences.setMockInitialValues({});
    fakeSessionRepo = FakeSessionRepository();
  });

  /// With [fromHome], the session is opened from another screen, as in the app.
  Future<void> pumpSession(
    WidgetTester tester,
    Workout workout, {
    NotificationService? notifications,
    bool fromHome = false,
  }) async {
    final session = WorkoutSessionScreen(workout: workout);
    await pumpApp(
        tester,
        fromHome
            ? Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => session)),
                    child: const Text('open'),
                  ),
                ),
              )
            : session,
        overrides: [
          sessionRepositoryProvider.overrideWithValue(fakeSessionRepo),
          mesocycleRepositoryProvider.overrideWithValue(FakeMesocycleRepository()),
          overrideRepositoryProvider.overrideWithValue(FakeOverrideRepository()),
          runOverrideRepositoryProvider.overrideWithValue(FakeRunOverrideRepository()),
          runRepositoryProvider.overrideWithValue(FakeRunRepository()),
          workoutRepositoryProvider.overrideWithValue(FakeWorkoutRepository()),
          notificationServiceProvider
              .overrideWithValue(notifications ?? SilentNotificationService()),
        ],
      );
    if (fromHome) {
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> skipCountdown(WidgetTester tester) => tester.pump(const Duration(seconds: 6));

  testWidgets('finishing a set with rest time starts the rest timer', (tester) async {
    await pumpSession(tester, _twoSetWorkout());
    await skipCountdown(tester);

    expect(find.text('Set complete'), findsOneWidget);
    await tester.tap(find.text('Set complete'));
    await tester.pump();

    expect(find.text('Skip rest'), findsOneWidget);
    expect(find.textContaining('of 45s rest'), findsOneWidget);
  });

  testWidgets('skip set logs a skipped set and advances without waiting', (tester) async {
    await pumpSession(tester, _twoSetWorkout());
    await skipCountdown(tester);

    await tester.tap(find.text('Skip set'));
    await tester.pump();

    // Still moves into the rest view (skip set doesn't skip the rest period).
    expect(find.text('Skip rest'), findsOneWidget);
  });

  testWidgets('pause/resume toggles the rest label and halts the countdown', (tester) async {
    await pumpSession(tester, _twoSetWorkout());
    await skipCountdown(tester);
    await tester.tap(find.text('Set complete'));
    await tester.pump();

    expect(find.text('RESTING'), findsOneWidget);
    await tester.tap(find.text('RESTING'));
    await tester.pump();
    expect(find.text('RESUME'), findsOneWidget);

    // Paused: waiting 3s should not move the remaining-time text. Matched by
    // font size (72) to disambiguate from the elapsed-time text (28), which
    // also matches the m:ss pattern and keeps ticking regardless of pause.
    final countdownFinder = find.byWidgetPredicate(
      (w) =>
          w is Text &&
          w.style?.fontSize == 72 &&
          RegExp(r'^\d+:\d{2}$').hasMatch(w.data ?? ''),
    );
    String remainingLabel() => (countdownFinder.evaluate().single.widget as Text).data!;
    final before = remainingLabel();
    await tester.pump(const Duration(seconds: 3));
    final after = remainingLabel();
    expect(after, equals(before));

    await tester.tap(find.text('RESUME'));
    await tester.pump();
    expect(find.text('RESTING'), findsOneWidget);
  });

  testWidgets('skip rest advances immediately to the next set', (tester) async {
    await pumpSession(tester, _twoSetWorkout());
    await skipCountdown(tester);
    await tester.tap(find.text('Set complete'));
    await tester.pump();

    await tester.tap(find.text('Skip rest'));
    await tester.pump();

    // Second (final) set of the same exercise — back to the exercise view.
    expect(find.text('Set complete'), findsOneWidget);
    expect(find.text('EXERCISE 1 / 1'), findsOneWidget);
    expect(find.text('Set 2 / 2'), findsOneWidget);
  });

  testWidgets('adjusting reps via the wheel picker updates the hero number', (tester) async {
    await pumpSession(tester, _twoSetWorkout());
    await skipCountdown(tester);

    expect(find.text('10'), findsOneWidget); // prefilled reps

    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();

    // Wheel picker starts centred on the current value (10); drag up by one
    // itemExtent (44px) to select 11, then confirm.
    await tester.drag(find.byType(CupertinoPicker), const Offset(0, -44));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('11'), findsOneWidget);
  });

  testWidgets('completing the last set saves a completed session', (tester) async {
    final workout = Workout(
      id: 'w1',
      name: 'Test Workout',
      exercises: [
        Superset(
          id: 's1',
          exercises: [Exercise(name: 'Squat', reps: 10, sets: 1, restTime: Duration.zero, weight: 50)],
          sets: 1,
          restAfterSet: Duration.zero,
        ),
      ],
    );
    await pumpSession(tester, workout);
    await skipCountdown(tester);

    await tester.tap(find.text('Set complete'));
    await tester.pumpAndSettle();

    expect(fakeSessionRepo.store, hasLength(1));
    final saved = fakeSessionRepo.store.values.single;
    expect(saved.completed, isTrue);
    expect(saved.sets, hasLength(1));
    expect(saved.sets.single.exerciseName, 'Squat');
    expect(saved.sets.single.skipped, isFalse);
  });

  testWidgets('a logged set carries its exercise\'s category', (tester) async {
    final workout = Workout(
      id: 'w1',
      name: 'Test Workout',
      exercises: [
        Superset(
          id: 's1',
          exercises: [
            Exercise(
              name: 'Squat',
              reps: 10,
              sets: 1,
              restTime: Duration.zero,
              weight: 50,
              category: 'Legs',
            ),
          ],
          sets: 1,
          restAfterSet: Duration.zero,
        ),
      ],
    );
    await pumpSession(tester, workout);
    await skipCountdown(tester);

    await tester.tap(find.text('Set complete'));
    await tester.pumpAndSettle();

    final saved = fakeSessionRepo.store.values.single;
    expect(saved.sets.single.category, 'Legs');
  });

  group('finishing and leaving', () {
    late _ControlledSessionRepository repo;

    setUp(() => fakeSessionRepo = repo = _ControlledSessionRepository());

    testWidgets('tapping "Set complete" twice on the last set saves one session with one set', (tester) async {
      repo.gate = Completer<void>();
      await pumpSession(tester, _oneSetWorkout());
      await skipCountdown(tester);

      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await tester.tap(find.text('Set complete'), warnIfMissed: false);
      await tester.pump();
      repo.gate!.complete();
      await tester.pumpAndSettle();

      expect(repo.attempts.map((s) => s.sets.length), [1]);
    });

    testWidgets('a hold stops while the exit sheet is open and continues after it is dismissed', (tester) async {
      await pumpSession(tester, _squatThenHoldWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));

      await _openExitSheet(tester);
      await tester.pump(const Duration(seconds: 30));
      expect(repo.attempts, isEmpty);
      await _dismissExitSheet(tester);
      expect(_timerLabel(tester), '15');

      await tester.pump(const Duration(seconds: 3));
      expect(_timerLabel(tester), '12');
    });

    testWidgets('a rest stops while the exit sheet is open and continues after it is dismissed', (tester) async {
      await pumpSession(tester, _twoSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));

      await _openExitSheet(tester);
      await tester.pump(const Duration(seconds: 30));
      await _dismissExitSheet(tester);
      expect(_timerLabel(tester), '0:40');

      await tester.pump(const Duration(seconds: 3));
      expect(_timerLabel(tester), '0:37');
    });

    testWidgets('a timer the user paused stays paused after the exit sheet is dismissed', (tester) async {
      await pumpSession(tester, _twoSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await tester.tap(find.text('RESTING'));
      await tester.pump();

      await _openExitSheet(tester);
      await _dismissExitSheet(tester);
      await tester.pump(const Duration(seconds: 3));

      expect(_timerLabel(tester), '0:45');
      expect(find.text('RESUME'), findsOneWidget);
    });

    testWidgets('a failed save can be retried without logging the last set twice', (tester) async {
      repo.failBeforeStoring = true;
      await pumpSession(tester, _oneSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();

      repo.failBeforeStoring = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(repo.store.values.map((s) => s.sets.length), [1]);
    });

    testWidgets('retrying after the session was already stored does not store a second one', (tester) async {
      repo.failAfterStoring = true;
      await pumpSession(tester, _oneSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();

      repo.failAfterStoring = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(repo.attempts.map((s) => s.id).toSet(), hasLength(1));
      expect(repo.attempts, hasLength(2));
    });

    testWidgets('a failed "Save progress" restarts the rest timer', (tester) async {
      repo.failBeforeStoring = true;
      await pumpSession(tester, _twoSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await _openExitSheet(tester);
      final before = _timerLabel(tester);

      await tester.tap(find.text('Save progress'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 3));

      expect(before, '0:45');
      expect(_timerLabel(tester), '0:42');
    });

    testWidgets('closing after a failed final save still saves the whole workout as complete', (tester) async {
      repo.failBeforeStoring = true;
      await pumpSession(tester, _twoSetWorkout(restTime: Duration.zero));
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await tester.tap(find.text('Set complete'));
      await tester.pump();

      repo.failBeforeStoring = false;
      await _openExitSheet(tester);
      await tester.tap(find.textContaining(RegExp('^Save (progress|workout)\$')));
      await tester.pumpAndSettle();

      final saved = repo.store.values.single;
      expect((saved.completed, saved.sets.length), (true, 2));
    });

    testWidgets('closing after a failed final save of a one-set workout offers to save', (tester) async {
      repo.failBeforeStoring = true;
      await pumpSession(tester, _oneSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Exit workout?'), findsOneWidget);
    });

    testWidgets('the reps picker cannot be opened while the session is being saved', (tester) async {
      repo.gate = Completer<void>();
      await pumpSession(tester, _oneSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();

      await tester.tap(find.text('10'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoPicker), findsNothing);

      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutCompleteScreen), findsOneWidget);
    });

    testWidgets('a skipped final hold stays skipped when its failed save is retried', (tester) async {
      repo.failBeforeStoring = true;
      await pumpSession(tester, _squatThenHoldWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await tester.tap(find.text('Skip'));
      await tester.pump();
      expect(find.text('Set complete'), findsNothing);

      repo.failBeforeStoring = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(repo.store.values.single.sets.last.skipped, isTrue);
    });

    testWidgets('the failed-save message does not carry over to the next screen', (tester) async {
      repo.failBeforeStoring = true;
      await pumpSession(tester, _twoSetWorkout(restTime: const Duration(seconds: 2)));
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await _openExitSheet(tester);
      await tester.tap(find.text('Save progress'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Could not save workout'), findsOneWidget);

      repo.failBeforeStoring = false;
      await tester.pump(const Duration(seconds: 2)); // The rest ends.
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(WorkoutCompleteScreen), findsOneWidget);
      expect(find.textContaining('Could not save workout'), findsNothing);
    });

    testWidgets('the workout finishes even if rescheduling reminders never does', (tester) async {
      await pumpSession(tester, _oneSetWorkout(), notifications: _HangingNotificationService());
      await skipCountdown(tester);

      await tester.tap(find.text('Set complete'));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutCompleteScreen), findsOneWidget);
    });

    testWidgets('the workout finishes even if reloading the sessions fails', (tester) async {
      repo.failReload = true;
      await pumpSession(tester, _oneSetWorkout());
      await skipCountdown(tester);

      await tester.tap(find.text('Set complete'));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutCompleteScreen), findsOneWidget);
    });

    for (final number in ['10', '50']) {
      testWidgets('a finger already on the number $number does not open its picker during a save', (tester) async {
        repo.gate = Completer<void>();
        await pumpSession(tester, _oneSetWorkout());
        await skipCountdown(tester);

        final finger = await tester.startGesture(tester.getCenter(find.text(number)));
        await tester.tap(find.text('Set complete'), pointer: 2);
        await tester.pump();
        await finger.up();
        await tester.pumpAndSettle();

        expect(find.byType(CupertinoPicker), findsNothing);
      });
    }

    testWidgets('a route left on top during the save is closed along with the session screen', (tester) async {
      repo.gate = Completer<void>();
      await pumpSession(tester, _oneSetWorkout(), fromHome: true);
      await skipCountdown(tester);

      await tester.tap(find.text('Set complete'));
      await tester.pump();
      tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(builder: (_) => const Text('on top')));
      await tester.pumpAndSettle();
      expect(find.text('on top'), findsOneWidget);
      repo.gate!.complete();
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutCompleteScreen), findsOneWidget);
      expect(find.text('on top', skipOffstage: false), findsNothing);
      expect(find.byType(WorkoutSessionScreen, skipOffstage: false), findsNothing);
    });

    testWidgets('finishing after a "Save progress" that failed once stored keeps one session', (tester) async {
      repo.failAfterStoring = true;
      await pumpSession(tester, _twoSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await _openExitSheet(tester);
      await tester.tap(find.text('Save progress'));
      await tester.pump();
      // Wait for the message to go away: it covers "Skip rest".
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }

      repo.failAfterStoring = false;
      await tester.tap(find.text('Skip rest'));
      await tester.pump();
      await tester.tap(find.text('Set complete'));
      await tester.pumpAndSettle();

      expect(repo.store.values.map((s) => (s.completed, s.sets.length)), [(true, 2)]);
    });

    testWidgets('a failed "Save progress" restarts the elapsed time', (tester) async {
      String elapsed() => tester
          .widget<Text>(find.byWidgetPredicate((w) => w is Text && w.style?.fontSize == 28))
          .data!;
      repo.failBeforeStoring = true;
      await pumpSession(tester, _twoSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await _openExitSheet(tester);
      final before = elapsed();

      await tester.tap(find.text('Save progress'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      expect((before, elapsed()), ('00:01', '00:04'));
    });

    testWidgets('system back does nothing while the session is being saved', (tester) async {
      repo.gate = Completer<void>();
      await pumpSession(tester, _oneSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Exit workout?'), findsNothing);
    });

    testWidgets('discarding after a failed save clears its message', (tester) async {
      repo.failBeforeStoring = true;
      await pumpSession(tester, _twoSetWorkout(), fromHome: true);
      await skipCountdown(tester);
      await tester.tap(find.text('Set complete'));
      await tester.pump();
      await _openExitSheet(tester);
      await tester.tap(find.text('Save progress'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Could not save workout'), findsOneWidget);

      await _openExitSheet(tester);
      await tester.tap(find.text('Discard'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('open'), findsOneWidget);
      expect(find.textContaining('Could not save workout'), findsNothing);
    });
  });

  group('the SUPERSET label', () {
    Superset group(List<String> names) => Superset(
          id: names.join(),
          exercises: [
            for (final name in names) Exercise(name: name, reps: 5, sets: 1, restTime: Duration.zero),
          ],
          sets: 1,
          restAfterSet: Duration.zero,
        );

    Future<void> pumpGroups(WidgetTester tester, List<List<String>> groups) async {
      await pumpSession(tester,
          Workout(id: 'w1', name: 'Test', exercises: [for (final g in groups) group(g)]));
      await skipCountdown(tester);
    }

    testWidgets('is not shown for single exercises with 0:00 rest', (tester) async {
      await pumpGroups(tester, [['Squat'], ['Row']]);

      expect(find.text('SUPERSET'), findsNothing);
    });

    testWidgets('is shown on the badge and the next-exercise hint inside a superset', (tester) async {
      await pumpGroups(tester, [['Squat', 'Row']]);

      expect(find.text('SUPERSET'), findsNWidgets(2));
    });
  });

  Superset single(Exercise e, {Duration rest = Duration.zero}) =>
      Superset(exercises: [e], sets: e.sets, restAfterSet: rest);

  Exercise reps(String name, {int reps = 5, int sets = 1, double weight = 0}) => Exercise(
      name: name, reps: reps, sets: sets, restTime: Duration.zero, weight: weight);

  Exercise hold(String name, {int seconds = 20, double weight = 0}) => Exercise(
      name: name,
      reps: 0,
      sets: 1,
      restTime: Duration.zero,
      weight: weight,
      timedDuration: Duration(seconds: seconds));

  Workout workoutOf(List<Superset> groups) =>
      Workout(id: 'w1', name: 'Test Workout', exercises: groups);

  Future<void> completeSet(WidgetTester tester) async {
    await tester.tap(find.text('Set complete'));
    await tester.pump();
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  group('the countdown', () {
    testWidgets('shows the workout name', (tester) async {
      await pumpSession(tester, _oneSetWorkout());

      expect(find.text('Test Workout'), findsOneWidget);
    });

    testWidgets('counts down every second', (tester) async {
      await pumpSession(tester, _oneSetWorkout());

      await tester.pump(const Duration(seconds: 2));

      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('back leaves without asking', (tester) async {
      await pumpSession(tester, _oneSetWorkout(), fromHome: true);

      await systemBack(tester);

      expect(find.byType(WorkoutSessionScreen), findsNothing);
    });
  });

  group('the exercise view', () {
    testWidgets('closing before any set is logged leaves without asking', (tester) async {
      await pumpSession(tester, _oneSetWorkout(), fromHome: true);
      await skipCountdown(tester);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutSessionScreen), findsNothing);
    });

    testWidgets('hides the weight of an exercise without one', (tester) async {
      await pumpSession(tester, workoutOf([single(reps('Push-up'))]));
      await skipCountdown(tester);

      expect(find.text('WEIGHT'), findsNothing);
    });

    testWidgets('logs the weight picked on the wheel', (tester) async {
      await pumpSession(tester, _oneSetWorkout());
      await skipCountdown(tester);
      await tester.tap(find.text('50'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CupertinoPicker).first, const Offset(0, -44));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Set complete'));
      await tester.pumpAndSettle();

      expect(fakeSessionRepo.store.values.single.sets.single.actualWeight, greaterThan(50));
    });

    testWidgets('names the next exercise', (tester) async {
      await pumpSession(tester, workoutOf([single(reps('Squat')), single(reps('Row'))]));
      await skipCountdown(tester);

      expect(find.text('Next: Row'), findsOneWidget);
    });
  });

  group('a superset of two exercises and two sets', () {
    Future<void> pumpPair(WidgetTester tester) async {
      await pumpSession(
        tester,
        workoutOf([
          Superset(
            exercises: [reps('Curl'), reps('Dip')],
            sets: 2,
            restAfterSet: const Duration(seconds: 30),
          ),
        ]),
      );
      await skipCountdown(tester);
    }

    testWidgets('goes to the second exercise without a rest', (tester) async {
      await pumpPair(tester);

      await completeSet(tester);

      expect(find.text('EXERCISE 2 / 2'), findsOneWidget);
    });

    testWidgets('rests after the last exercise of the round', (tester) async {
      await pumpPair(tester);

      await completeSet(tester);
      await completeSet(tester);

      expect(find.text('of 30s rest'), findsOneWidget);
    });

    testWidgets('goes back to the first exercise number in the next round', (tester) async {
      await pumpPair(tester);
      await completeSet(tester);
      await completeSet(tester);

      await tester.tap(find.text('Skip rest'));
      await tester.pump();

      expect(find.text('EXERCISE 1 / 2'), findsOneWidget);
    });

    testWidgets('counts the sets of each exercise apart', (tester) async {
      await pumpPair(tester);
      await completeSet(tester);
      await completeSet(tester);

      await tester.tap(find.text('Skip rest'));
      await tester.pump();

      expect(find.text('Set 2 / 2'), findsOneWidget);
    });
  });

  group('the rest view', () {
    Future<void> pumpRest(WidgetTester tester, {int seconds = 45, Exercise? next}) async {
      final rest = Duration(seconds: seconds);
      await pumpSession(
        tester,
        workoutOf([single(reps('Squat'), rest: rest), single(next ?? reps('Row'))]),
      );
      await skipCountdown(tester);
      await completeSet(tester);
    }

    testWidgets('goes to the next exercise when the rest ends', (tester) async {
      await pumpRest(tester, seconds: 3);

      await tester.pump(const Duration(seconds: 3));

      expect(find.text('EXERCISE 2 / 2'), findsOneWidget);
    });

    testWidgets('+15s adds 15 seconds', (tester) async {
      await pumpRest(tester);

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();

      expect(_timerLabel(tester), '1:00');
    });

    testWidgets('-15s takes 15 seconds off', (tester) async {
      await pumpRest(tester);

      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();

      expect(_timerLabel(tester), '0:30');
    });

    testWidgets('-15s stops at zero', (tester) async {
      await pumpRest(tester, seconds: 10);

      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();

      expect(_timerLabel(tester), '0:00');
    });

    testWidgets('the ring shows how much of the rest has passed', (tester) async {
      await pumpRest(tester, seconds: 40);

      await tester.pump(const Duration(seconds: 10));

      expect(_ringProgress(tester), 0.25);
    });

    testWidgets('shows which set of the next exercise comes up', (tester) async {
      await pumpSession(tester, _twoSetWorkout());
      await skipCountdown(tester);

      await completeSet(tester);

      expect(find.text('SET 2'), findsOneWidget);
    });

    for (final (next, text) in [
      (reps('Row', reps: 8), '8 reps'),
      (reps('Row', reps: 8, weight: 20), '8 × 20kg'),
      (hold('Plank', seconds: 30), '30s hold'),
      (hold('Plank', seconds: 30, weight: 20), '30s · 20kg'),
    ]) {
      testWidgets('shows "$text" for the next set', (tester) async {
        await pumpRest(tester, next: next);

        expect(find.text(text), findsOneWidget);
      });
    }
  });

  group('the hold view', () {
    Future<void> pumpHold(WidgetTester tester, {double weight = 0}) async {
      await pumpSession(tester, workoutOf([single(hold('Plank', weight: weight))]));
      await skipCountdown(tester);
    }

    testWidgets('starts by itself after the countdown', (tester) async {
      await pumpHold(tester);

      expect(find.text('HOLDING'), findsOneWidget);
    });

    testWidgets('shows the length of the hold', (tester) async {
      await pumpHold(tester);

      expect(find.text('of 20s'), findsOneWidget);
    });

    testWidgets('shows the weight', (tester) async {
      await pumpHold(tester, weight: 8);

      expect(find.text('8kg'), findsOneWidget);
    });

    testWidgets('hides a weight of zero', (tester) async {
      await pumpHold(tester);

      expect(find.textContaining('kg'), findsNothing);
    });

    testWidgets('the ring shows how much of the hold has passed', (tester) async {
      await pumpHold(tester); // 1 second of the hold has passed.

      await tester.pump(const Duration(seconds: 4));

      expect(_ringProgress(tester), 0.25);
    });

    testWidgets('pausing stops the hold', (tester) async {
      await pumpHold(tester);
      await tester.tap(find.text('HOLDING'));
      await tester.pump();
      final before = _timerLabel(tester);

      await tester.pump(const Duration(seconds: 3));

      expect(_timerLabel(tester), before);
    });

    testWidgets('resuming continues the hold', (tester) async {
      await pumpHold(tester);
      await tester.tap(find.text('HOLDING'));
      await tester.pump();

      await tester.tap(find.text('RESUME'));
      await tester.pump(const Duration(seconds: 3));

      expect(_timerLabel(tester), '16');
    });

    testWidgets('logs the held time when it ends', (tester) async {
      await pumpHold(tester);

      await tester.pump(const Duration(seconds: 20));
      await tester.pumpAndSettle();

      expect(fakeSessionRepo.store.values.single.sets.single.heldSeconds, 20);
    });

    testWidgets('"Skip" logs a skipped set', (tester) async {
      await pumpHold(tester);

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(fakeSessionRepo.store.values.single.sets.single.skipped, isTrue);
    });
  });

  group('the exit sheet', () {
    Future<void> openSheet(WidgetTester tester) async {
      await pumpSession(tester, _twoSetWorkout(), fromHome: true);
      await skipCountdown(tester);
      await completeSet(tester);
      await _openExitSheet(tester);
    }

    testWidgets('opens on system back', (tester) async {
      await pumpSession(tester, _twoSetWorkout());
      await skipCountdown(tester);
      await completeSet(tester);

      await systemBack(tester);

      expect(find.text('Save your partial progress to history?'), findsOneWidget);
    });

    testWidgets('"Save progress" saves an incomplete session', (tester) async {
      await openSheet(tester);

      await tester.tap(find.text('Save progress'));
      await tester.pumpAndSettle();

      expect(fakeSessionRepo.store.values.map((s) => (s.completed, s.sets.length)), [(false, 1)]);
    });

    testWidgets('"Save progress" leaves the session', (tester) async {
      await openSheet(tester);

      await tester.tap(find.text('Save progress'));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutSessionScreen), findsNothing);
    });

    testWidgets('"Discard" saves nothing', (tester) async {
      await openSheet(tester);

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(fakeSessionRepo.store, isEmpty);
    });

    testWidgets('"Discard" leaves the session', (tester) async {
      await openSheet(tester);

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutSessionScreen), findsNothing);
    });
  });

  group('a workout without sets', () {
    testWidgets('says that there is nothing to do', (tester) async {
      await pumpSession(tester, workoutOf([]));

      expect(find.text('No sets to perform'), findsOneWidget);
    });

    testWidgets('goes back', (tester) async {
      await pumpSession(tester, workoutOf([]), fromHome: true);

      await tester.tap(find.text('Go back'));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutSessionScreen), findsNothing);
    });
  });
}
