import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/workout_draft.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/warmup_exercise_card.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Warm-up header ───────────────────────────────────────────────────────
//
// Shows how many warm-up exercises there are; tapping it opens or closes the
// list.
class WarmupHeader extends StatelessWidget {
  final int count;
  final bool isExpanded;
  final VoidCallback onTap;

  const WarmupHeader({
    super.key,
    required this.count,
    required this.isExpanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kSpaceMd, 4, kSpaceMd, 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'WARM-UP',
              style: bodyStyle(
                fontSize: kTextLabel,
                fontWeight: FontWeight.w500,
                color: c.inkMute,
                letterSpacing: 0.8,
              ),
            ),
            Row(
              children: [
                Text(
                  '$count',
                  style: bodyStyle(
                    fontSize: kTextLabel,
                    fontWeight: FontWeight.w500,
                    color: c.inkMute,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  isExpanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 20,
                  color: c.inkMute,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Warm-up list ─────────────────────────────────────────────────────────
class WarmupList extends StatelessWidget {
  final List<Exercise> exercises;
  final ExerciseCardValues Function(Exercise) valuesOf;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  const WarmupList({
    super.key,
    required this.exercises,
    required this.valuesOf,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kSpaceMd),
      child: Column(
        children: [
          ...exercises.asMap().entries.map((entry) {
            final i = entry.key;
            final ex = entry.value;
            return Padding(
              key: ObjectKey(ex),
              padding: const EdgeInsets.only(bottom: 10),
              child: WarmupExerciseCard(
                exercise: ex,
                values: valuesOf(ex),
                index: i + 1,
                onRemove: () => onRemove(i),
              ),
            );
          }),
          GestureDetector(
            onTap: onAdd,
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(
                  kRadius,
                ),
                border: Border.all(
                  color: c.hairline,
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_rounded,
                    size: 16,
                    color: c.inkDim,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Add warm-up exercise',
                    style: bodyStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.inkDim,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
