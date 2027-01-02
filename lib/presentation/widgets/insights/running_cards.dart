import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/format.dart';
import 'package:fitness_planner/domain/insights/running_trends.dart';
import 'package:fitness_planner/domain/insights/volume_stats.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/insights_charts.dart';
import 'package:fitness_planner/theme/app_theme.dart';

const _kShortMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String _formatShortDate(DateTime dt) => '${_kShortMonths[dt.month - 1]} ${dt.day}';

/// Clock-style pace, e.g. "4:52"; "--:--" when there's no distance behind
/// the pace to show one for (an empty week, or a zero-distance run).
String fmtPace(double? secPerKm) => secPerKm == null ? '--:--' : formatClock(secPerKm.round());

class RunThisWeekStrip extends StatelessWidget {
  final WeekRunStats week;

  const RunThisWeekStrip({super.key, required this.week});

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: theme.isDark ? Border.all(color: c.hairlineSoft) : null,
        boxShadow: cardShadow(theme.isDark),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: StatChip(
                value: week.distanceKm.toStringAsFixed(1),
                unit: 'km',
                label: 'distance',
              ),
            ),
            Expanded(
              child: StatChip(value: '${week.runCount}', label: 'runs', leftBorder: true),
            ),
            Expanded(
              child: StatChip(
                value: fmtPace(week.avgPaceSecPerKm),
                label: 'avg pace',
                leftBorder: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DistanceCard extends StatelessWidget {
  final List<WeekRunStats> weeks;

  const DistanceCard({super.key, required this.weeks});

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    final series = [for (final w in weeks) w.distanceKm];
    final change = percentChange(series.last, series.first);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: theme.isDark ? Border.all(color: c.hairlineSoft) : null,
        boxShadow: cardShadow(theme.isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                series.last.toStringAsFixed(1),
                style: displayStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(width: 3),
              Text('km', style: bodyStyle(fontSize: 14, color: c.inkDim)),
              if (change != null) ...[
                const SizedBox(width: 8),
                Icon(
                  change >= 0
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 13,
                  color: c.accent,
                ),
                Text(
                  '${change.abs().round()}%',
                  style: bodyStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.accent,
                  ),
                ),
              ],
              const Spacer(),
              Text('vs ${weeks.length - 1}w ago', style: bodyStyle(fontSize: 12, color: c.inkMute)),
            ],
          ),
          const SizedBox(height: 8),
          AreaTrendChart(
            series: series,
            pointLabels: [for (final w in weeks) _formatShortDate(w.weekStart)],
            unitLabel: 'km',
          ),
        ],
      ),
    );
  }
}

class PaceTrendCard extends StatelessWidget {
  final List<WeekRunStats> weeks;

  /// The run type that [weeks] is filtered to, or null for every type.
  final RunType? runType;

  const PaceTrendCard({super.key, required this.weeks, required this.runType});

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final type = runType;

    // Weeks with no runs carry no pace — plotting them as 0 would read as
    // an impossibly fast week on an inverted (lower-is-better) axis, so
    // they're dropped rather than zero-filled like the distance chart.
    final withPace = [for (final w in weeks) if (w.avgPaceSecPerKm != null) w];
    final hasRuns = weeks.any((w) => w.runCount > 0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: theme.isDark ? Border.all(color: c.hairlineSoft) : null,
        boxShadow: cardShadow(theme.isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Average pace',
            style: displayStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: c.ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text('Lower is faster · min/km', style: bodyStyle(fontSize: 12, color: c.inkDim)),
          const SizedBox(height: 12),
          if (withPace.isEmpty)
            Text(
              'No ${type == null ? '' : '"${runTypeLabel(type)}" '}runs '
              '${hasRuns ? 'with a distance' : 'logged'} in the last 8 weeks.',
              style: bodyStyle(fontSize: 13, color: c.inkMute),
            )
          else
            AreaTrendChart(
              series: [for (final w in withPace) w.avgPaceSecPerKm!],
              pointLabels: [for (final w in withPace) _formatShortDate(w.weekStart)],
              invert: true,
              valueFormatter: (v) => formatClock(v.round()),
              unitLabel: 'min/km',
            ),
        ],
      ),
    );
  }
}
