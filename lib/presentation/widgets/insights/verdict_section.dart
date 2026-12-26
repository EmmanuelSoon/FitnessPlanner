import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/insights/insights_window.dart';
import 'package:fitness_planner/domain/insights/strength_progress.dart';
import 'package:fitness_planner/domain/insights/verdict.dart';
import 'package:fitness_planner/presentation/widgets/insights_charts.dart';
import 'package:fitness_planner/theme/app_theme.dart';

String _windowCaption(InsightsWindow window) {
  switch (window) {
    case InsightsWindow.eightWeeks:
      return 'last 8 weeks';
    case InsightsWindow.sixMonths:
      return 'last 6 months';
    case InsightsWindow.oneYear:
      return 'last year';
    case InsightsWindow.all:
      return 'your full history';
  }
}

class VerdictSection extends StatelessWidget {
  final Verdict verdict;
  final InsightsWindow window;

  /// The metrics of the lifts behind [verdict]. Empty = no lifts yet.
  final Set<LiftMetric> metrics;

  const VerdictSection({
    super.key,
    required this.verdict,
    required this.window,
    required this.metrics,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    final metric = switch (metrics.length) {
      0 => LiftMetric.weighted,
      1 => metrics.single,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${verdict.headline}\n${verdict.detail}',
          style: displayStyle(
            fontSize: 21,
            fontWeight: FontWeight.w500,
            color: c.ink,
            letterSpacing: -0.4,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${liftValueCaption(metric)}, ${_windowCaption(window)}.',
          style: bodyStyle(fontSize: 12, color: c.inkDim, height: 1.4),
        ),
      ],
    );
  }
}
