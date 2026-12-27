import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fitness_planner/domain/insights/insights_cache.dart';
import 'package:fitness_planner/domain/insights/insights_window.dart';
import 'package:fitness_planner/domain/insights/personal_records.dart';
import 'package:fitness_planner/domain/insights/ranked_lifts.dart';
import 'package:fitness_planner/domain/insights/running_trends.dart';
import 'package:fitness_planner/domain/insights/strength_progress.dart';
import 'package:fitness_planner/domain/insights/training_load.dart';
import 'package:fitness_planner/domain/insights/verdict.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/presentation/all_sessions_screen.dart';
import 'package:fitness_planner/presentation/lift_detail_screen.dart';
import 'package:fitness_planner/presentation/records_screen.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/insights/insights_common.dart';
import 'package:fitness_planner/presentation/widgets/insights/lift_ledger.dart';
import 'package:fitness_planner/presentation/widgets/insights/running_cards.dart';
import 'package:fitness_planner/presentation/widgets/insights/verdict_section.dart';
import 'package:fitness_planner/presentation/widgets/insights/weekly_sets_card.dart';
import 'package:fitness_planner/presentation/widgets/insights_charts.dart';
import 'package:fitness_planner/presentation/widgets/pr_card.dart';
import 'package:fitness_planner/presentation/widgets/rebuild_on_resume.dart';
import 'package:fitness_planner/providers/clock_provider.dart';
import 'package:fitness_planner/providers/mesocycle_providers.dart';
import 'package:fitness_planner/providers/run_providers.dart';
import 'package:fitness_planner/providers/session_providers.dart';
import 'package:fitness_planner/theme/app_theme.dart';

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

const _kWindowLabels = {
  InsightsWindow.eightWeeks: '8W',
  InsightsWindow.sixMonths: '6M',
  InsightsWindow.oneYear: '1Y',
  InsightsWindow.all: 'All',
};

InsightsWindow _windowForLabel(String label) =>
    _kWindowLabels.entries.firstWhere((e) => e.value == label).key;

class _InsightsScreenState extends ConsumerState<InsightsScreen>
    with RebuildOnResume {
  // Null until the user explicitly taps a mode: resolved to 'Running' when
  // there's nothing but run data to show (a lifter with zero runs sees
  // 'Strength' the same way), so a user with no logged workout sessions
  // doesn't land on an all-zero Strength view by default.
  String? _mode;
  InsightsWindow _window = InsightsWindow.eightWeeks;
  // Null means "All" — every logged type blended together, the unfiltered
  // behavior from before this filter existed.
  RunType? _runType;

  final _cache = InsightsCache();

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(sessionsProvider);
    final runs = ref.watch(runsProvider).asData?.value ?? const <RunSession>[];
    final meso = ref.watch(activeMesocycleProvider);
    final theme = AppThemeData.of(context);
    final c = theme.c;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            const AppHeaderBar(),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Insights',
                    style: displayStyle(
                      fontSize: kTextHeadline,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                      letterSpacing: -1.2,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: sessionsAsync.when(
                loading: () =>
                    Center(child: CircularProgressIndicator(color: c.accent)),
                error: (e, _) => Center(
                    child: Text('Error: $e',
                        style: bodyStyle(color: c.danger))),
                data: (sessions) {
                  if (sessions.isEmpty && runs.isEmpty) return const InsightsEmptyState();

                  final now = ref.read(clockProvider)();
                  final runWeeks = _cache.weeklyRunStatsFor(sessions, runs, now: now);
                  final runTypes = _cache.runTypesFor(sessions, runs);
                  // The selected type's own data can disappear (its last
                  // run edited or deleted) while still selected — without
                  // this, the selector chip vanishes (no longer "present")
                  // but the pace trend stays stuck filtered to a type with
                  // no way left to clear it.
                  if (_runType != null && !runTypes.contains(_runType)) {
                    _runType = null;
                  }
                  final paceWeeks = _cache.paceWeeksFor(sessions, runs, type: _runType, now: now);
                  final records = _cache.recordsFor(sessions, runs);
                  final mode = _mode ?? (sessions.isEmpty && runs.isNotEmpty ? 'Running' : 'Strength');

                  final ranked = _cache.rankedLiftsFor(sessions, runs, meso, window: _window, now: now);

                  final weekLoads = _cache.weekLoadsFor(sessions, runs, now: now);
                  final comparisons = compareToTrailing(weekLoads)
                    ..sort((a, b) => b.workingSets.compareTo(a.workingSets));

                  return _Body(
                    sessionCount: sessions.length,
                    records: records,
                    mode: mode,
                    onSelectMode: (mode) => setState(() => _mode = mode),
                    runWeeks: runWeeks,
                    window: _window,
                    onSelectWindow: (w) => setState(() => _window = w),
                    rankedLifts: ranked,
                    weeklyLoad: comparisons,
                    thisWeekSessionCount: weekLoads.last.sessionCount,
                    totalWorkingSets: weekLoads.last.totalWorkingSets,
                    paceWeeks: paceWeeks,
                    runTypes: runTypes,
                    selectedRunType: _runType,
                    onSelectRunType: (t) => setState(() => _runType = t),
                    onTapLift: (lift) => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LiftDetailScreen(
                          exerciseName: lift.exerciseName,
                          progress: lift,
                          series: _cache.allLiftSeriesFor(sessions, runs)[lift.exerciseName]!,
                          windowStart: windowStartFor(
                            _window,
                            [for (final s in sessions) s.startedAt],
                            now,
                          ),
                          setsBySessionId: setsForExercise(sessions, lift.exerciseName),
                          records: recordsForExercise(records, lift.exerciseName),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final int sessionCount;
  final List<PersonalRecord> records;
  final String mode;
  final ValueChanged<String> onSelectMode;
  final List<WeekRunStats> runWeeks;
  final InsightsWindow window;
  final ValueChanged<InsightsWindow> onSelectWindow;
  final List<LiftProgress> rankedLifts;
  final List<CategoryLoadComparison> weeklyLoad;
  final int thisWeekSessionCount;
  final int totalWorkingSets;
  final List<WeekRunStats> paceWeeks;
  final List<RunType> runTypes;
  final RunType? selectedRunType;
  final ValueChanged<RunType?> onSelectRunType;
  final ValueChanged<LiftProgress> onTapLift;

  const _Body({
    required this.sessionCount,
    required this.records,
    required this.mode,
    required this.onSelectMode,
    required this.runWeeks,
    required this.window,
    required this.onSelectWindow,
    required this.rankedLifts,
    required this.weeklyLoad,
    required this.thisWeekSessionCount,
    required this.totalWorkingSets,
    required this.paceWeeks,
    required this.runTypes,
    required this.selectedRunType,
    required this.onSelectRunType,
    required this.onTapLift,
  });

  @override
  Widget build(BuildContext context) {
    final running = mode == 'Running';
    // weeklyRunStats() always returns at least one bucket (default 8
    // weeks), even for empty input, so this is never empty.
    final thisRunWeek = runWeeks.last;
    final recordsForMode = records
        .where((r) => (r.type == PersonalRecordType.fastestPace) == running)
        .toList();
    // Built once and reused for both the selector's options and its
    // onChanged lookup, so mapping a tapped label back to a RunType is an
    // index lookup into the exact list that produced it — not a second,
    // independently-derived label comparison that could silently pick the
    // wrong type if two types ever produced the same label.
    final runTypeLabels = [for (final t in runTypes) runTypeLabel(t)];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        SegmentedControl(
          options: const ['Strength', 'Running'],
          value: mode,
          onChanged: onSelectMode,
        ),
        const SizedBox(height: 22),
        if (running) ...[
          const InsightsSectionLabel('This week'),
          const SizedBox(height: 10),
          RunThisWeekStrip(week: thisRunWeek),
        ] else ...[
          SegmentedControl(
            options: _kWindowLabels.values.toList(),
            value: _kWindowLabels[window]!,
            onChanged: (label) => onSelectWindow(_windowForLabel(label)),
            small: true,
          ),
          const SizedBox(height: 22),
          VerdictSection(
            verdict: computeVerdict(rankedLifts),
            window: window,
            metrics: {for (final lift in rankedLifts) lift.metric},
          ),
          const SizedBox(height: 22),
          const InsightsSectionLabel('Lift ledger'),
          const SizedBox(height: 10),
          LiftLedger(key: const ValueKey('liftLedger'), lifts: rankedLifts, onTapLift: onTapLift),
          const SizedBox(height: 22),
          InsightsSectionLabel(
            "This week's sets",
            trailingText: '$thisWeekSessionCount session${thisWeekSessionCount == 1 ? '' : 's'} · '
                '${fmtCount(totalWorkingSets)} working set${totalWorkingSets == 1 ? '' : 's'}',
          ),
          const SizedBox(height: 10),
          WeeklySetsCard(comparisons: weeklyLoad),
        ],
        const SizedBox(height: 22),
        InsightsSectionLabel(
          'Recent records',
          action: recordsForMode.isEmpty
              ? null
              : ('See all', () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const RecordsScreen()),
                  )),
        ),
        const SizedBox(height: 10),
        if (recordsForMode.isEmpty)
          Text(
            running
                ? 'No records yet — log a run to start setting personal bests.'
                : 'No records yet — log a set to start setting personal bests.',
            style: bodyStyle(fontSize: 13, color: AppThemeData.of(context).c.inkMute),
          )
        else
          Column(
            children: [
              for (final record in recordsForMode.take(2)) ...[
                PRCard(record: record),
                const SizedBox(height: 10),
              ],
            ],
          ),
        if (running) ...[
          const SizedBox(height: 22),
          const InsightsSectionLabel('Distance over time'),
          const SizedBox(height: 10),
          DistanceCard(weeks: runWeeks),
          const SizedBox(height: 22),
          const InsightsSectionLabel('Pace trend'),
          const SizedBox(height: 10),
          if (runTypes.length > 1) ...[
            SegmentedControl(
              options: ['All', ...runTypeLabels],
              value: selectedRunType == null ? 'All' : runTypeLabel(selectedRunType!),
              onChanged: (label) {
                final idx = runTypeLabels.indexOf(label);
                onSelectRunType(idx == -1 ? null : runTypes[idx]);
              },
              small: true,
            ),
            const SizedBox(height: 10),
          ],
          PaceTrendCard(weeks: paceWeeks, runType: selectedRunType),
        ],
        const SizedBox(height: 22),
        InsightsRowLink(
          icon: Icons.history_rounded,
          label: 'All sessions',
          sub: '$sessionCount logged session${sessionCount == 1 ? '' : 's'}',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AllSessionsScreen()),
          ),
        ),
      ],
    );
  }
}
