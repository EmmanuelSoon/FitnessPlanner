import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// The set to do now: a reps exercise, with the reps and weight to log.
class ExerciseView extends StatelessWidget {
  final WorkoutSlot exercise;
  final WorkoutSlot? next;
  final int exerciseNumber;
  final int exerciseCount;
  final int setNumber;
  final int setCount;
  final String elapsed;
  final int reps;
  final double weight;
  final VoidCallback onClose;
  final VoidCallback onPickReps;
  final VoidCallback onPickWeight;
  final VoidCallback onFinishSet;
  final VoidCallback onSkipSet;

  const ExerciseView({
    super.key,
    required this.exercise,
    required this.next,
    required this.exerciseNumber,
    required this.exerciseCount,
    required this.setNumber,
    required this.setCount,
    required this.elapsed,
    required this.reps,
    required this.weight,
    required this.onClose,
    required this.onPickReps,
    required this.onPickWeight,
    required this.onFinishSet,
    required this.onSkipSet,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final e = exercise;
    final nextEx = next;
    final currentSetIndex = setNumber - 1;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header: close button only (timer moved below progress bar)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              child: Row(
                children: [
                  AppIconButton(
                    icon: Icons.close_rounded,
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            // Progress info
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'EXERCISE $exerciseNumber / $exerciseCount',
                        style: bodyStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.inkDim,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        'Set $setNumber / $setCount',
                        style: bodyStyle(fontSize: 12, color: c.inkDim),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: List.generate(setCount, (i) {
                      final done = i < currentSetIndex;
                      final active = i == currentSetIndex;
                      return Expanded(
                        child: Container(
                          margin: EdgeInsets.only(
                              right: i < setCount - 1 ? 3 : 0),
                          height: 3,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            color: done
                                ? c.accent
                                : active
                                    ? c.ink
                                    : c.hairline,
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Item 1.3 — centred elapsed timer below progress bar
            Text(
              elapsed,
              style: monoStyle(fontSize: 28, color: c.inkDim),
            ),
            const SizedBox(height: 2),
            // Hero content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 22, vertical: 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Superset badge
                    if (e.isInSuperset)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: c.accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'SUPERSET',
                            style: bodyStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: c.accent,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ),
                    // Exercise name
                    Text(
                      e.name,
                      style: displayStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        letterSpacing: -0.6,
                        height: 1.05,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    // Hero numbers — Item 1.2: hide weight when 0
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _BigNumber(
                          value: '$reps',
                          label: 'reps',
                          onTap: onPickReps,
                        ),
                        if (e.weight > 0) ...[
                          Container(
                            width: 1,
                            height: 64,
                            color: c.hairline,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 28),
                          ),
                          _BigNumber(
                            value: fmtWeight(weight),
                            label: 'weight',
                            unit: 'kg',
                            onTap: onPickWeight,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 28),
                    if (nextEx != null)
                      e.continuesRound
                          // Intra-superset: instant transition to next exercise
                          ? Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.center,
                              children: [
                                Icon(Icons.link_rounded,
                                    size: 12, color: c.accent),
                                const SizedBox(width: 6),
                                Text(
                                  'SUPERSET',
                                  style: bodyStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: c.accent,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(Icons.arrow_forward_rounded,
                                    size: 12, color: c.inkMute),
                                const SizedBox(width: 4),
                                Text(
                                  nextEx.name,
                                  style: bodyStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: c.inkMute,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            )
                          // Normal next-exercise hint
                          : Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.center,
                              children: [
                                Icon(Icons.chevron_right_rounded,
                                    size: 12, color: c.inkMute),
                                const SizedBox(width: 4),
                                Text(
                                  'Next: ${nextEx.name}',
                                  style: bodyStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: c.inkMute,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                  ],
                ),
              ),
            ),
            // CTA + skip
            Padding(
              padding: EdgeInsets.fromLTRB(
                  18, 0, 18, 16 + MediaQuery.of(context).padding.bottom),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: onFinishSet,
                    child: Container(
                      width: double.infinity,
                      height: 64,
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius:
                            BorderRadius.circular(kRadius + 6),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_rounded,
                              size: 22, color: c.accentInk),
                          const SizedBox(width: 10),
                          Text(
                            'Set complete',
                            style: bodyStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: c.accentInk,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: 'Skip set',
                    kind: ButtonKind.ghost,
                    onPressed: onSkipSet,
                    full: true,
                    small: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Big tappable number widget ───────────────────────────────────────
// Tapping opens a scroll-wheel picker rather than the keyboard.
class _BigNumber extends StatelessWidget {
  final String value;
  final String label;
  final String? unit;
  final VoidCallback onTap;

  const _BigNumber({
    required this.value,
    required this.label,
    this.unit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 90),
                child: Text(
                  value,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  style: displayStyle(
                    fontSize: 84,
                    fontWeight: FontWeight.w400,
                    color: c.ink,
                    letterSpacing: -3,
                    height: 0.9,
                  ),
                ),
              ),
              if (unit != null)
                Text(
                  unit!,
                  style: bodyStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w400,
                    color: c.inkDim,
                    letterSpacing: 0,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label.toUpperCase(),
                style: bodyStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: c.inkMute,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(width: 3),
              Icon(Icons.unfold_more_rounded, size: 12, color: c.inkMute),
            ],
          ),
        ],
      ),
    );
  }
}
