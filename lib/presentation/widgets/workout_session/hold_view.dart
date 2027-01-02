import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/presentation/widgets/timer_ring.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// The timer of a timed exercise.
class HoldView extends StatelessWidget {
  final WorkoutSlot exercise;
  final int secondsRemaining;
  final int totalSeconds;
  final String elapsed;
  final bool isPaused;
  final VoidCallback onClose;
  final VoidCallback onTogglePause;
  final VoidCallback onSkip;

  const HoldView({
    super.key,
    required this.exercise,
    required this.secondsRemaining,
    required this.totalSeconds,
    required this.elapsed,
    required this.isPaused,
    required this.onClose,
    required this.onTogglePause,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final e = exercise;
    final progress = totalSeconds > 0
        ? (1.0 - secondsRemaining / totalSeconds).clamp(0.0, 1.0)
        : 1.0;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              child: Row(
                children: [
                  AppIconButton(
                    icon: Icons.close_rounded,
                    onPressed: onClose,
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: onTogglePause,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        isPaused ? 'RESUME' : 'HOLDING',
                        style: bodyStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.inkDim,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              elapsed,
              style: monoStyle(fontSize: 28, color: c.inkDim),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    height: 260,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(260, 260),
                          painter: TimerRingPainter(
                            progress: progress,
                            trackColor: c.hairline,
                            progressColor: c.accent,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$secondsRemaining',
                              style: displayStyle(
                                fontSize: 72,
                                fontWeight: FontWeight.w400,
                                color: c.ink,
                                letterSpacing: -3,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'of ${totalSeconds}s',
                              style: bodyStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: c.inkMute,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      e.name,
                      style: displayStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        letterSpacing: -0.5,
                        height: 1.1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (e.weight > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${fmtWeight(e.weight)}kg',
                      style: bodyStyle(
                        fontSize: 15,
                        color: c.inkDim,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  18, 0, 18, 16 + MediaQuery.of(context).padding.bottom),
              child: AppButton(
                label: 'Skip',
                kind: ButtonKind.ghost,
                icon: Icons.skip_next_rounded,
                full: true,
                small: true,
                onPressed: onSkip,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
