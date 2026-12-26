import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/insights/training_load.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Weekly sets by muscle group ─────────────────────────────────────────
//
// Replaces raw tonnage/reps: a working set counts the same whether it's 20
// heavy squats or 20 bicep curls, which is the actual complaint plan 022
// fixes ("100 bicep curls... is not more difficult... than 20 bicep curls
// and 20 heavy squats"). The tick mark is the trailing 4-week average, so
// "light or heavy this week" is answerable without doing the arithmetic.

String _bandLabel(LoadBand band) {
  switch (band) {
    case LoadBand.light:
      return 'light';
    case LoadBand.typical:
      return 'typical';
    case LoadBand.heavy:
      return 'heavy';
    case LoadBand.unknown:
      return '';
  }
}

class WeeklySetsCard extends StatelessWidget {
  final List<CategoryLoadComparison> comparisons;

  const WeeklySetsCard({super.key, required this.comparisons});

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    if (comparisons.isEmpty) {
      return Text('No sets logged this week.', style: bodyStyle(fontSize: 13, color: c.inkMute));
    }

    final axisMax = comparisons.fold<double>(
      1,
      (m, x) => math.max(m, math.max(x.workingSets.toDouble(), x.trailingMean ?? 0.0) * 1.15),
    );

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
          for (final comp in comparisons)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 60,
                    child: Text(
                      comp.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: bodyStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.ink),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final barWidth = (comp.workingSets / axisMax * w).clamp(0.0, w);
                        final tickX = comp.trailingMean == null
                            ? null
                            : (comp.trailingMean! / axisMax * w).clamp(0.0, w);
                        return SizedBox(
                          height: 14,
                          child: Stack(
                            children: [
                              Positioned(
                                left: 0,
                                right: 0,
                                top: 3,
                                bottom: 3,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: c.surfaceAlt,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                top: 3,
                                bottom: 3,
                                width: barWidth,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: c.accent,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                              if (tickX != null)
                                Positioned(
                                  left: (tickX - 0.5).clamp(0.0, math.max(0.0, w - 1)),
                                  top: 0,
                                  bottom: 0,
                                  child: Container(width: 1, color: c.ink),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 22,
                    child: Text(
                      '${comp.workingSets}',
                      textAlign: TextAlign.end,
                      style: bodyStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.ink),
                    ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      _bandLabel(comp.band),
                      textAlign: TextAlign.end,
                      style: bodyStyle(fontSize: 11, color: c.inkMute),
                    ),
                  ),
                ],
              ),
            ),
          Text(
            "One working set is one set you performed. Warm-ups and timed holds aren't counted.",
            style: bodyStyle(fontSize: 11, color: c.inkDim, height: 1.5),
          ),
        ],
      ),
    );
  }
}
