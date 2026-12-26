import 'package:fitness_planner/domain/insights/insights_window.dart';
import 'package:fitness_planner/domain/insights/personal_records.dart';
import 'package:fitness_planner/domain/insights/ranked_lifts.dart';
import 'package:fitness_planner/domain/insights/running_trends.dart';
import 'package:fitness_planner/domain/insights/strength_progress.dart';
import 'package:fitness_planner/domain/insights/training_load.dart';
import 'package:fitness_planner/domain/insights/volume_stats.dart';
import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';

/// One current-week bucket plus enough trailing weeks to compare against —
/// "this week's sets" is always literally this week, independent of the
/// selected [InsightsWindow].
const int _kWeeklyLoadWeeks = 5;

/// The Insights screen's derived data, recomputed only when its input changes.
///
/// Memoized on the sessions and runs lists' identity: `sessionsProvider` and
/// `runsProvider` hand back the same List instance across rebuilds until
/// their data actually changes, so a mode/window toggle (which only changes
/// the screen's own state) can reuse the cached derived data instead of
/// re-scanning every session/run on every tap.
///
/// Values that depend on the date are also recomputed when it changes: the
/// ranked lifts on a new day, and everything grouped by week in a new week.
class InsightsCache {
  List<WorkoutSession>? _cachedSessions;
  List<RunSession>? _cachedRuns;
  List<WeekRunStats>? _cachedWeeklyRunStats;
  DateTime? _cachedRunWeekStart;
  List<WeekRunStats>? _cachedPaceWeeks;
  RunType? _cachedPaceWeeksType;
  DateTime? _cachedPaceWeeksWeekStart;
  List<RunType>? _cachedRunTypes;
  List<PersonalRecord>? _cachedRecords;
  Map<String, LiftSeries>? _cachedAllLiftSeries;
  List<WeekLoad>? _cachedWeekLoads;
  DateTime? _cachedWeekLoadsWeekStart;
  List<LiftProgress>? _cachedRanked;
  InsightsWindow? _cachedRankedWindow;
  DateTime? _cachedRankedDay;
  Mesocycle? _cachedRankedMeso;

  void _sync(List<WorkoutSession> sessions, List<RunSession> runs) {
    if (!identical(_cachedSessions, sessions)) {
      _cachedSessions = sessions;
      _cachedRecords = null;
      _cachedAllLiftSeries = null;
      _cachedWeekLoads = null;
      _cachedRanked = null;
    }
    if (!identical(_cachedRuns, runs)) {
      _cachedRuns = runs;
      _cachedWeeklyRunStats = null;
      _cachedPaceWeeks = null;
      _cachedRunTypes = null;
      _cachedRecords = null;
    }
  }

  List<PersonalRecord> recordsFor(List<WorkoutSession> sessions, List<RunSession> runs) {
    _sync(sessions, runs);
    return _cachedRecords ??= computePersonalRecords(sessions, runs);
  }

  List<WeekRunStats> weeklyRunStatsFor(
    List<WorkoutSession> sessions,
    List<RunSession> runs, {
    required DateTime now,
  }) {
    _sync(sessions, runs);
    final weekStart = weekStartOf(now);
    if (_cachedWeeklyRunStats == null || _cachedRunWeekStart != weekStart) {
      _cachedWeeklyRunStats = weeklyRunStats(runs, now: now);
      _cachedRunWeekStart = weekStart;
    }
    return _cachedWeeklyRunStats!;
  }

  /// The pace trend's own weekly series, filtered by [type] — kept
  /// separate from [weeklyRunStatsFor]'s all-types series (used by the
  /// distance chart and "this week" strip, which aren't split by type)
  /// since blending an easy run's pace with a tempo run's describes
  /// neither. When unfiltered ("All"), this is the exact same scan
  /// [weeklyRunStatsFor] already did, so it's reused directly instead of
  /// running `weeklyRunStats` over `runs` a second time.
  List<WeekRunStats> paceWeeksFor(
    List<WorkoutSession> sessions,
    List<RunSession> runs, {
    required RunType? type,
    required DateTime now,
  }) {
    if (type == null) return weeklyRunStatsFor(sessions, runs, now: now);

    _sync(sessions, runs);
    final weekStart = weekStartOf(now);
    if (_cachedPaceWeeks == null ||
        _cachedPaceWeeksType != type ||
        _cachedPaceWeeksWeekStart != weekStart) {
      _cachedPaceWeeks = weeklyRunStats(runs, type: type, now: now);
      _cachedPaceWeeksType = type;
      _cachedPaceWeeksWeekStart = weekStart;
    }
    return _cachedPaceWeeks!;
  }

  /// The distinct [RunType]s logged anywhere in [runs] — memoized like
  /// every other derived value here, since it's recomputed on every build
  /// otherwise (a mode/window toggle that leaves `runs` untouched shouldn't
  /// re-scan it just to rebuild the same type list).
  List<RunType> runTypesFor(List<WorkoutSession> sessions, List<RunSession> runs) {
    _sync(sessions, runs);
    return _cachedRunTypes ??= runTypesPresent(runs);
  }

  /// Every lift's full logged history, one pass — the window selector then
  /// slices these already-computed points rather than re-scanning sessions
  /// per window change.
  Map<String, LiftSeries> allLiftSeriesFor(List<WorkoutSession> sessions, List<RunSession> runs) {
    _sync(sessions, runs);
    return _cachedAllLiftSeries ??= allLiftSeries(sessions);
  }

  /// Keyed on the calendar day (not just sessions/window/mesocycle) so a
  /// kept-alive screen re-resolves an `all`-window's day count once the
  /// real date rolls over, mirroring [weekLoadsFor]'s week-rollover key.
  List<LiftProgress> rankedLiftsFor(
    List<WorkoutSession> sessions,
    List<RunSession> runs,
    Mesocycle? mesocycle, {
    required InsightsWindow window,
    required DateTime now,
  }) {
    _sync(sessions, runs);
    final dayKey = DateTime(now.year, now.month, now.day);
    if (_cachedRanked == null ||
        _cachedRankedWindow != window ||
        _cachedRankedDay != dayKey ||
        _cachedRankedMeso != mesocycle) {
      _cachedRanked = rankedLiftsForWindow(
        allLiftSeriesFor(sessions, runs),
        window: window,
        sessionDates: [for (final s in sessions) s.startedAt],
        mesocycle: mesocycle,
        now: now,
      );
      _cachedRankedWindow = window;
      _cachedRankedDay = dayKey;
      _cachedRankedMeso = mesocycle;
    }
    return _cachedRanked!;
  }

  List<WeekLoad> weekLoadsFor(
    List<WorkoutSession> sessions,
    List<RunSession> runs, {
    required DateTime now,
  }) {
    _sync(sessions, runs);
    final weekStart = weekStartOf(now);
    if (_cachedWeekLoads == null || _cachedWeekLoadsWeekStart != weekStart) {
      _cachedWeekLoads = weeklyTrainingLoad(sessions, weeks: _kWeeklyLoadWeeks, now: now);
      _cachedWeekLoadsWeekStart = weekStart;
    }
    return _cachedWeekLoads!;
  }
}
