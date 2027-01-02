import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/schedule/schedule_logic.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// Names the current week of the plan, with buttons to change it.
class WeekBanner extends StatelessWidget {
  final Mesocycle meso;
  final DateTime today;
  final VoidCallback onEarlyRest;
  final VoidCallback onAdjustWeek;

  const WeekBanner({
    super.key,
    required this.meso,
    required this.today,
    required this.onEarlyRest,
    required this.onAdjustWeek,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    final isDark = AppThemeData.of(context).isDark;
    final status = statusForDate(meso, today);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(kRadius),
          boxShadow: cardShadow(isDark),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status.label,
                    style: bodyStyle(
                      fontSize: kTextLabel,
                      fontWeight: FontWeight.w700,
                      color: status.isTraining ? c.accent : c.inkDim,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meso.name,
                    style: bodyStyle(fontSize: 12, color: c.inkMute),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (status.isTraining)
              AppButton(
                label: 'Rest early',
                kind: ButtonKind.outline,
                small: true,
                onPressed: onEarlyRest,
              ),
            const SizedBox(width: 8),
            AppButton(
              label: 'Adjust',
              kind: ButtonKind.ghost,
              small: true,
              onPressed: onAdjustWeek,
            ),
          ],
        ),
      ),
    );
  }
}
