import 'package:fitness_planner/domain/insights/insights_window.dart';
import 'package:fitness_planner/domain/insights/strength_progress.dart';
import 'package:fitness_planner/domain/insights/volume_stats.dart' show weekBucketStarts;
import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/schedule/schedule_logic.dart' show isRestWeek;

List<DateTime> _bucketStartsFor(InsightsWindow window, List<DateTime> sessionDates, DateTime now) {
  final resolvedWeeks = resolveWeeks(window, sessionDates, now);
  return weekBucketStarts(weeks: resolvedWeeks, now: now);
}

/// The earliest Monday-aligned week-start within [window] — the same cutoff
/// [rankedLiftsForWindow] slices lift series to. Exposed separately so a
/// lift detail screen can mark where the tab's currently selected window
/// begins on a lift's full, unwindowed history chart.
DateTime windowStartFor(InsightsWindow window, List<DateTime> sessionDates, DateTime now) =>
    _bucketStartsFor(window, sessionDates, now).first;

/// Every ranked lift within [window], across all three [LiftMetric] kinds —
/// concatenated by metric (weighted, then bodyweight reps, then timed
/// holds) rather than interleaved by raw percent, since cross-normalising
/// percentages across metric kinds is misleading (plan 022: a 6→9 rep jump
/// reads as +50%, dwarfing a realistic e1RM gain). Restricting the ledger to
/// weighted lifts only would silently drop bodyweight/timed-hold exercises
/// from progression tracking entirely.
///
/// The window's cutoff is the earliest Monday in the same
/// [weekBucketStarts] list used to build [excludedWeekStarts] below — not a
/// raw day-count subtraction from [now]. Those two must share one week-start
/// list, or a session dated in the few days between a raw cutoff and the
/// nearest Monday can silently escape deload-week exclusion, since its week
/// would never appear in the exclusion set at all.
List<LiftProgress> rankedLiftsForWindow(
  Map<String, LiftSeries> fullSeries, {
  required InsightsWindow window,
  required List<DateTime> sessionDates,
  required Mesocycle? mesocycle,
  required DateTime now,
}) {
  final bucketStarts = _bucketStartsFor(window, sessionDates, now);
  final cutoff = bucketStarts.first;

  final windowedSeries = {
    for (final entry in fullSeries.entries)
      entry.key: LiftSeries(
        points: [
          for (final p in entry.value.points)
            if (!p.date.isBefore(cutoff)) p,
        ],
        excludedHighRepSessions: entry.value.excludedHighRepSessions,
      ),
  };

  final excludedWeekStarts = mesocycle == null
      ? const <DateTime>{}
      : {
          for (final w in bucketStarts)
            if (isRestWeek(mesocycle, w)) w,
        };

  return [
    for (final metric in LiftMetric.values)
      ...rankedLifts(windowedSeries, only: metric, now: now, excludedWeekStarts: excludedWeekStarts),
  ];
}
