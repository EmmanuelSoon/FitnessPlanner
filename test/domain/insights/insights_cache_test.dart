import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/domain/insights/insights_cache.dart';
import 'package:fitness_planner/domain/insights/insights_window.dart';
import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';

import '../../support/fixtures.dart';

void main() {
  late InsightsCache cache;
  late List<WorkoutSession> sessions;
  late List<RunSession> runs;

  // Wed Jan 7 2026; its week starts on Mon Jan 5.
  final wednesday = DateTime(2026, 1, 7, 9);
  final thursday = DateTime(2026, 1, 8, 9);
  final sunday = DateTime(2026, 1, 11, 23, 59);
  final nextMonday = DateTime(2026, 1, 12);

  setUp(() {
    cache = InsightsCache();
    sessions = [
      for (final (i, day) in [4, 11, 18, 25].indexed)
        buildWorkoutSession(id: 'ws$i', startedAt: DateTime(2025, 12, day)),
    ];
    runs = [buildRunSession(startedAt: DateTime(2026, 1, 6))];
  });

  Object ranked({
    DateTime? now,
    InsightsWindow window = InsightsWindow.eightWeeks,
    Mesocycle? mesocycle,
  }) =>
      cache.rankedLiftsFor(sessions, runs, mesocycle, window: window, now: now ?? wednesday);

  Object pace({DateTime? now, RunType? type = RunType.easy}) =>
      cache.paceWeeksFor(sessions, runs, type: type, now: now ?? wednesday);

  // Every value the cache holds, read at [now] with the same selections.
  Map<String, Object> readAll(DateTime now) => {
    'records': cache.recordsFor(sessions, runs),
    'runTypes': cache.runTypesFor(sessions, runs),
    'allLiftSeries': cache.allLiftSeriesFor(sessions, runs),
    'weeklyRunStats': cache.weeklyRunStatsFor(sessions, runs, now: now),
    'paceWeeks': pace(now: now),
    'rankedLifts': ranked(now: now),
    'weekLoads': cache.weekLoadsFor(sessions, runs, now: now),
  };

  /// The names of the values that [change] made the cache compute again.
  Set<String> recomputedBy(void Function() change, {DateTime? nowAfter}) {
    final before = readAll(wednesday);
    change();
    final after = readAll(nowAfter ?? wednesday);
    return {
      for (final name in before.keys)
        if (!identical(before[name], after[name])) name,
    };
  }

  test('returns the same objects for the same input', () {
    expect(recomputedBy(() {}), isEmpty);
  });

  test('a new day in the same week recomputes only the ranked lifts', () {
    expect(recomputedBy(() {}, nowAfter: thursday), {'rankedLifts'});
  });

  test('the last minute of the week still counts as the same week', () {
    expect(recomputedBy(() {}, nowAfter: sunday), {'rankedLifts'});
  });

  test('a new week also recomputes everything grouped by week', () {
    expect(
      recomputedBy(() {}, nowAfter: nextMonday),
      {'weeklyRunStats', 'paceWeeks', 'rankedLifts', 'weekLoads'},
    );
  });

  test('a new sessions list recomputes only what depends on sessions', () {
    expect(
      recomputedBy(() => sessions = [...sessions]),
      {'records', 'allLiftSeries', 'rankedLifts', 'weekLoads'},
    );
  });

  test('a new runs list recomputes only what depends on runs', () {
    expect(
      recomputedBy(() => runs = [...runs]),
      {'records', 'runTypes', 'weeklyRunStats', 'paceWeeks'},
    );
  });

  test('the week buckets end with the week of the given time', () {
    final lastWeekStarts = [
      cache.weeklyRunStatsFor(sessions, runs, now: nextMonday).last.weekStart,
      cache.paceWeeksFor(sessions, runs, type: RunType.easy, now: nextMonday).last.weekStart,
      cache.weekLoadsFor(sessions, runs, now: nextMonday).last.weekStart,
    ];

    expect(lastWeekStarts, everyElement(nextMonday));
  });

  test('the week loads cover this week and the four before it', () {
    expect(cache.weekLoadsFor(sessions, runs, now: wednesday), hasLength(5));
  });

  test('another window recomputes the ranked lifts', () {
    final before = ranked();

    expect(ranked(window: InsightsWindow.sixMonths), isNot(same(before)));
  });

  test('another mesocycle recomputes the ranked lifts', () {
    final before = ranked();

    expect(ranked(mesocycle: buildMesocycle()), isNot(same(before)));
  });

  test('another run type recomputes the pace weeks', () {
    final easy = cache.paceWeeksFor(sessions, runs, type: RunType.easy, now: wednesday);
    final tempo = cache.paceWeeksFor(sessions, runs, type: RunType.tempo, now: wednesday);

    expect((easy.last.runCount, tempo.last.runCount), (1, 0));
  });

  test('without a run type, the pace weeks are the weekly run stats themselves', () {
    final weekly = cache.weeklyRunStatsFor(sessions, runs, now: wednesday);

    expect(pace(type: null), same(weekly));
  });
}
