import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Timed / reps chip ────────────────────────────────────────────────────
// Shows how an exercise is measured; tapping it switches to the other one.
class TimedRepsChip extends StatelessWidget {
  final bool isTimed;
  final VoidCallback onTap;

  const TimedRepsChip({super.key, required this.isTimed, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 8,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: c.surfaceAlt,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          isTimed ? '⏱ Timed' : '🔢 Reps',
          style: bodyStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: c.inkDim,
          ),
        ),
      ),
    );
  }
}
