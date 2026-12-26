import 'package:fitness_planner/domain/insights/volume_stats.dart' show weekStartOf;

/// How far back an Insights chart or ledger looks. [all] has no fixed
/// length — it's resolved against the user's actual history by
/// [resolveWeeks].
enum InsightsWindow { eightWeeks, sixMonths, oneYear, all }

/// How many weeks a chart bucket covers. Beyond 26 weeks a weekly bar
/// chart has too many bars to read, so longer windows roll up into
/// four-week buckets instead. This is a domain decision, not a chart
/// concern, so every consumer of a window agrees on where the switch
/// happens.
enum Bucketing { weekly, fourWeekly }

const int _kMinWeeks = 8;
const int _kMaxWeeks = 156;

/// Resolves [window] to a concrete week count. The fixed windows are
/// literal; [InsightsWindow.all] counts the Monday weeks from the earliest
/// of [dates] to [now], including both, so the earliest date is never left
/// out by its weekday. The count is clamped to `[8, 156]` — the floor keeps a
/// brand-new account from rendering a near-empty chart, and the ceiling keeps
/// years of history from producing an unbounded scan.
int resolveWeeks(InsightsWindow window, List<DateTime> dates, DateTime now) {
  switch (window) {
    case InsightsWindow.eightWeeks:
      return 8;
    case InsightsWindow.sixMonths:
      return 26;
    case InsightsWindow.oneYear:
      return 52;
    case InsightsWindow.all:
      if (dates.isEmpty) return _kMinWeeks;
      final earliest = dates.reduce((a, b) => a.isBefore(b) ? a : b);
      final weeks = _weeksBetween(weekStartOf(earliest), weekStartOf(now)) + 1;
      return weeks.clamp(_kMinWeeks, _kMaxWeeks);
  }
}

/// Whole weeks between two Mondays. Uses UTC dates, because a local week with
/// a clock change isn't exactly seven days long.
int _weeksBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays ~/
    7;

/// The bucketing a chart covering [weeks] should use.
Bucketing bucketingFor(int weeks) => weeks <= 26 ? Bucketing.weekly : Bucketing.fourWeekly;
