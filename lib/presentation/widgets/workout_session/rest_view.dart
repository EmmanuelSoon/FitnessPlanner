import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/format.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/presentation/widgets/timer_ring.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// The timer between two sets, with the set that comes next.
class RestView extends StatelessWidget {
  final WorkoutSlot? next;
  final int nextSetNumber;
  final int secondsRemaining;
  final int totalSeconds;
  final String elapsed;
  final bool isPaused;
  final VoidCallback onClose;
  final VoidCallback onTogglePause;
  final ValueChanged<int> onAddTime;
  final ValueChanged<int> onSubtractTime;
  final VoidCallback onSkip;

  const RestView({
    super.key,
    required this.next,
    required this.nextSetNumber,
    required this.secondsRemaining,
    required this.totalSeconds,
    required this.elapsed,
    required this.isPaused,
    required this.onClose,
    required this.onTogglePause,
    required this.onAddTime,
    required this.onSubtractTime,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final nextEx = next;
    final progress = totalSeconds > 0
        ? (1.0 - secondsRemaining / totalSeconds).clamp(0.0, 1.0)
        : 1.0;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header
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
                        isPaused ? 'RESUME' : 'RESTING',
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
            // Item 1.3 — centred elapsed timer (rest view)
            Text(
              elapsed,
              style: monoStyle(fontSize: 28, color: c.inkDim),
            ),
            const SizedBox(height: 12),
            // Item 1.5 — next set info, near the top
            if (nextEx != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  children: [
                    Text(
                      'SET $nextSetNumber',
                      style: bodyStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: c.inkMute,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      nextEx.name,
                      style: displayStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        letterSpacing: -0.5,
                        height: 1.1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      nextEx.timedDuration != null
                          ? (nextEx.weight > 0
                              ? '${nextEx.timedDuration!.inSeconds}s · ${fmtWeight(nextEx.weight)}kg'
                              : '${nextEx.timedDuration!.inSeconds}s hold')
                          : (nextEx.weight > 0
                              ? '${nextEx.reps} × ${fmtWeight(nextEx.weight)}kg'
                              : '${nextEx.reps} reps'),
                      style: bodyStyle(
                        fontSize: 15,
                        color: c.inkDim,
                        letterSpacing: 0.1,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Divider(color: c.hairline, thickness: 1),
                  ],
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Circular timer — constrained to 260×260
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
                                formatClock(secondsRemaining),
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
                                'of ${totalSeconds}s rest',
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
                    // Item 1.1 — −15s | +15s under the ring
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 120,
                          child: AppButton(
                            label: '15s',
                            kind: ButtonKind.outline,
                            icon: Icons.remove_rounded,
                            onPressed: () => onSubtractTime(15),
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 120,
                          child: AppButton(
                            label: '15s',
                            kind: ButtonKind.outline,
                            icon: Icons.add_rounded,
                            onPressed: () => onAddTime(15),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Skip rest — full-width at the bottom
            Padding(
              padding: EdgeInsets.fromLTRB(
                  18, 0, 18, 16 + MediaQuery.of(context).padding.bottom),
              child: AppButton(
                label: 'Skip rest',
                icon: Icons.skip_next_rounded,
                full: true,
                onPressed: onSkip,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
