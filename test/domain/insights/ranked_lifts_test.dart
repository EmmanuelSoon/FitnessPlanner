import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/domain/insights/insights_window.dart';
import 'package:fitness_planner/domain/insights/ranked_lifts.dart';
import 'package:fitness_planner/domain/insights/strength_progress.dart';

import '../../support/fixtures.dart';

LiftSessionPoint _point(
  DateTime date, {
  double value = 60,
  LiftMetric metric = LiftMetric.weighted,
}) => LiftSessionPoint(
  date: date,
  sessionId: date.toIso8601String(),
  value: value,
  best: value,
  setsCounted: 1,
  setsPerformed: 1,
  metric: metric,
);

void main() {
  group('rankedLiftsForWindow', () {
    test('the window cutoff is Monday-aligned, not a raw day-count subtraction from now', () {
      // now = Wed Jan 7 2026. For an 8-week window the raw day-count cutoff
      // (now - 56d) is Nov 12 2025, but the Monday-aligned week start used
      // for rest-week exclusion is Nov 17 2025 — a point dated in that 5-day
      // gap must not be included, or it can silently escape deload-week
      // exclusion (whose lookup only ever checks aligned week starts).
      final now = DateTime(2026, 1, 7);
      final points = [
        _point(DateTime(2025, 11, 14)), // in the misalignment gap
        _point(DateTime(2025, 11, 20)),
        _point(DateTime(2025, 11, 27)),
        _point(DateTime(2025, 12, 4)),
        _point(DateTime(2025, 12, 11)),
        _point(DateTime(2025, 12, 18)),
      ];
      final series = {'Bench Press': LiftSeries(points: points, excludedHighRepSessions: 0)};

      final ranked = rankedLiftsForWindow(
        series,
        window: InsightsWindow.eightWeeks,
        sessionDates: [for (final p in points) p.date],
        mesocycle: null,
        now: now,
      );

      expect(ranked.single.sessionCount, 5);
    });

    test('a point on the cutoff Monday itself is kept', () {
      final points = [
        _point(DateTime(2025, 11, 17)),
        _point(DateTime(2025, 11, 27)),
        _point(DateTime(2025, 12, 4)),
        _point(DateTime(2025, 12, 11)),
      ];

      final ranked = rankedLiftsForWindow(
        {'Bench Press': LiftSeries(points: points, excludedHighRepSessions: 0)},
        window: InsightsWindow.eightWeeks,
        sessionDates: const [],
        mesocycle: null,
        now: DateTime(2026, 1, 7),
      );

      expect(ranked.single.firstDate, DateTime(2025, 11, 17));
    });

    test("a session in the mesocycle's rest week does not count towards the current value", () {
      // The fixture trains for four weeks from Jan 5 2026 and rests in the
      // week of Feb 2, so the light Feb 5 session is left out: the current
      // value is the mean of 110 and 115.
      final points = [
        _point(DateTime(2026, 1, 8), value: 100),
        _point(DateTime(2026, 1, 15), value: 105),
        _point(DateTime(2026, 1, 22), value: 110),
        _point(DateTime(2026, 1, 29), value: 115),
        _point(DateTime(2026, 2, 5), value: 60),
      ];

      final ranked = rankedLiftsForWindow(
        {'Bench Press': LiftSeries(points: points, excludedHighRepSessions: 0)},
        window: InsightsWindow.eightWeeks,
        sessionDates: const [],
        mesocycle: buildMesocycle(),
        now: DateTime(2026, 2, 6),
      );

      expect(ranked.single.currentValue, 112.5);
    });

    test('lists weighted lifts first, then reps, then holds, whatever their percent', () {
      LiftSeries series(LiftMetric metric, double gain) => LiftSeries(
        points: [
          for (var i = 0; i < 4; i++)
            _point(DateTime(2025, 12, 4 + 7 * i), value: 60 + i * gain, metric: metric),
        ],
        excludedHighRepSessions: 0,
      );

      final ranked = rankedLiftsForWindow(
        {
          'Plank': series(LiftMetric.holdSeconds, 20),
          'Pull-up': series(LiftMetric.repsPerSet, 10),
          'Bench Press': series(LiftMetric.weighted, 2),
        },
        window: InsightsWindow.eightWeeks,
        sessionDates: const [],
        mesocycle: null,
        now: DateTime(2026, 1, 7),
      );

      expect(ranked.map((l) => l.exerciseName), ['Bench Press', 'Pull-up', 'Plank']);
    });

    test('keeps the count of sessions excluded for high reps', () {
      final points = [for (var i = 0; i < 4; i++) _point(DateTime(2025, 12, 4 + 7 * i))];

      final ranked = rankedLiftsForWindow(
        {'Bench Press': LiftSeries(points: points, excludedHighRepSessions: 2)},
        window: InsightsWindow.eightWeeks,
        sessionDates: const [],
        mesocycle: null,
        now: DateTime(2026, 1, 7),
      );

      expect(ranked.single.excludedHighRepSessions, 2);
    });
  });

  group('windowStartFor', () {
    test('resolves to the same Monday-aligned cutoff rankedLiftsForWindow slices to', () {
      // Same `now` and window as the 'Monday-aligned' test above: an 8-week
      // window's Monday-aligned cutoff for this `now` is Nov 17 2025, not
      // the raw day-count Nov 12 2025.
      final now = DateTime(2026, 1, 7);

      final start = windowStartFor(InsightsWindow.eightWeeks, const [], now);

      expect(start, DateTime(2025, 11, 17));
    });

    test('the all window reaches back to the earliest session', () {
      // Wed Sep 10 2025 is in the week of Mon Sep 8.
      final start = windowStartFor(
        InsightsWindow.all,
        [DateTime(2025, 12, 1), DateTime(2025, 9, 10)],
        DateTime(2026, 1, 7),
      );

      expect(start, DateTime(2025, 9, 8));
    });
  });
}
