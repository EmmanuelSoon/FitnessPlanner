import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/planned_run.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/session_breakdown.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// What is planned and done on one day, shown in a bottom sheet.
///
/// The sheet closes before it runs a callback, so a callback must not use the
/// sheet's own context or ref.
class DaySheet extends StatelessWidget {
  final DateTime date;
  final String? workoutId;
  final Workout? workout;
  final bool hasPlan;
  final bool hasOverride;
  final bool isFuture;
  final List<WorkoutSession> sessions;
  final PlannedRun? plannedRun;
  final bool hasRunOverride;
  final List<RunSession> runs;
  final VoidCallback onStartWorkout;
  final VoidCallback onMoveWorkout;
  final VoidCallback onClearWorkout;
  final VoidCallback onSetUpPlan;
  final VoidCallback onAddWorkout;
  final VoidCallback onResetWorkout;
  final VoidCallback onLogPlannedRun;
  final VoidCallback onMoveRun;
  final VoidCallback onClearRun;
  final VoidCallback onResetRun;
  final ValueChanged<RunSession> onOpenRun;
  final VoidCallback onLogRun;

  const DaySheet({
    super.key,
    required this.date,
    required this.workoutId,
    required this.workout,
    required this.hasPlan,
    required this.hasOverride,
    required this.isFuture,
    required this.sessions,
    required this.plannedRun,
    required this.hasRunOverride,
    required this.runs,
    required this.onStartWorkout,
    required this.onMoveWorkout,
    required this.onClearWorkout,
    required this.onSetUpPlan,
    required this.onAddWorkout,
    required this.onResetWorkout,
    required this.onLogPlannedRun,
    required this.onMoveRun,
    required this.onClearRun,
    required this.onResetRun,
    required this.onOpenRun,
    required this.onLogRun,
  });

  VoidCallback _closeThen(BuildContext context, VoidCallback action) => () {
    Navigator.pop(context);
    action();
  };

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    final dateLabel = _formatDate(date);
    // A session of another workout doesn't complete the scheduled one.
    final scheduledSession = sessions
        .where((s) => s.workoutId == workoutId)
        .firstOrNull;
    final scheduledDone = scheduledSession != null;
    final title = workoutId != null
        ? (scheduledSession?.workoutName ?? workout?.name ?? 'Workout')
        : (sessions.firstOrNull?.workoutName ?? 'Rest day');

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius + 8)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                22,
                16,
                22,
                28 + MediaQuery.of(context).padding.bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dateLabel,
                    style: bodyStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.inkMute,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    style: displayStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (sessions.isNotEmpty) ...[
                    Text(
                      'COMPLETED',
                      style: bodyStyle(
                        fontSize: kTextLabel,
                        fontWeight: FontWeight.w600,
                        color: c.inkMute,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final session in sessions) ...[
                      if (sessions.length > 1 ||
                          session.workoutName != title) ...[
                        Text(
                          session.workoutName,
                          style: bodyStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      SessionBreakdown(sets: session.sets),
                      const SizedBox(height: 10),
                    ],
                  ],
                  _WorkoutActions(
                    hasPlan: hasPlan,
                    hasWorkout: workout != null,
                    isDone: scheduledDone,
                    hasOverride: hasOverride,
                    onStart: _closeThen(context, onStartWorkout),
                    onMove: _closeThen(context, onMoveWorkout),
                    onClear: _closeThen(context, onClearWorkout),
                    onSetUpPlan: _closeThen(context, onSetUpPlan),
                    onAdd: _closeThen(context, onAddWorkout),
                    onReset: _closeThen(context, onResetWorkout),
                  ),
                  _PlannedRunSection(
                    run: plannedRun,
                    isFuture: isFuture,
                    hasOverride: hasRunOverride,
                    onLog: _closeThen(context, onLogPlannedRun),
                    onMove: _closeThen(context, onMoveRun),
                    onClear: _closeThen(context, onClearRun),
                    onReset: _closeThen(context, onResetRun),
                  ),
                  if (runs.isNotEmpty)
                    _LoggedRuns(
                      runs: runs,
                      onOpen: (run) {
                        Navigator.pop(context);
                        onOpenRun(run);
                      },
                    ),
                  if (!scheduledDone && !isFuture) ...[
                    const SizedBox(height: 10),
                    AppButton(
                      label: 'Log a run',
                      icon: Icons.directions_run_rounded,
                      kind: ButtonKind.outline,
                      full: true,
                      onPressed: _closeThen(context, onLogRun),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkoutActions extends StatelessWidget {
  final bool hasPlan;
  final bool hasWorkout;
  final bool isDone;
  final bool hasOverride;
  final VoidCallback onStart;
  final VoidCallback onMove;
  final VoidCallback onClear;
  final VoidCallback onSetUpPlan;
  final VoidCallback onAdd;
  final VoidCallback onReset;

  const _WorkoutActions({
    required this.hasPlan,
    required this.hasWorkout,
    required this.isDone,
    required this.hasOverride,
    required this.onStart,
    required this.onMove,
    required this.onClear,
    required this.onSetUpPlan,
    required this.onAdd,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasWorkout && !isDone) ...[
          AppButton(
            label: 'Start workout',
            icon: Icons.play_arrow_rounded,
            full: true,
            onPressed: onStart,
          ),
          const SizedBox(height: 10),
        ],
        if (hasWorkout) ...[
          if (!isDone) ...[
            AppButton(
              label: 'Move to another date',
              kind: ButtonKind.outline,
              icon: Icons.swap_horiz_rounded,
              full: true,
              onPressed: onMove,
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Clear — make it a rest day',
              kind: ButtonKind.ghost,
              full: true,
              onPressed: onClear,
            ),
          ],
        ] else if (!hasPlan) ...[
          // A workout can only be put on a day of a plan.
          AppButton(
            label: 'Set up mesocycle',
            icon: Icons.add_rounded,
            full: true,
            onPressed: onSetUpPlan,
          ),
        ] else ...[
          AppButton(
            label: 'Add a workout',
            icon: Icons.add_rounded,
            full: true,
            onPressed: onAdd,
          ),
        ],
        if (hasOverride) ...[
          const SizedBox(height: 10),
          AppButton(
            label: 'Reset to scheduled',
            kind: ButtonKind.ghost,
            full: true,
            onPressed: onReset,
          ),
        ],
      ],
    );
  }
}

/// The planned run with its actions, or only a way to restore a cleared one.
class _PlannedRunSection extends StatelessWidget {
  final PlannedRun? run;
  final bool isFuture;
  final bool hasOverride;
  final VoidCallback onLog;
  final VoidCallback onMove;
  final VoidCallback onClear;
  final VoidCallback onReset;

  const _PlannedRunSection({
    required this.run,
    required this.isFuture,
    required this.hasOverride,
    required this.onLog,
    required this.onMove,
    required this.onClear,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    final run = this.run;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (run != null) ...[
          const SizedBox(height: 20),
          Text(
            'PLANNED RUN',
            style: bodyStyle(
              fontSize: kTextLabel,
              fontWeight: FontWeight.w600,
              color: c.inkMute,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: c.surfaceAlt,
              borderRadius: BorderRadius.circular(kRadius - 4),
            ),
            child: Row(
              children: [
                Icon(Icons.directions_run_rounded, size: 16, color: c.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    run.summaryLabel,
                    style: bodyStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!isFuture) ...[
            const SizedBox(height: 10),
            AppButton(
              label: 'Log this run',
              icon: Icons.directions_run_rounded,
              full: true,
              onPressed: onLog,
            ),
          ],
          const SizedBox(height: 10),
          AppButton(
            label: 'Move run to another date',
            kind: ButtonKind.outline,
            icon: Icons.swap_horiz_rounded,
            full: true,
            onPressed: onMove,
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Clear run',
            kind: ButtonKind.ghost,
            full: true,
            onPressed: onClear,
          ),
          if (hasOverride) ...[
            const SizedBox(height: 10),
            AppButton(
              label: 'Reset run to scheduled',
              kind: ButtonKind.ghost,
              full: true,
              onPressed: onReset,
            ),
          ],
        ] else if (hasOverride) ...[
          // Run was cleared on this date; allow restoring the template run.
          const SizedBox(height: 10),
          AppButton(
            label: 'Restore scheduled run',
            kind: ButtonKind.ghost,
            full: true,
            onPressed: onReset,
          ),
        ],
      ],
    );
  }
}

class _LoggedRuns extends StatelessWidget {
  final List<RunSession> runs;
  final ValueChanged<RunSession> onOpen;

  const _LoggedRuns({required this.runs, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          'RUNS',
          style: bodyStyle(
            fontSize: kTextLabel,
            fontWeight: FontWeight.w600,
            color: c.inkMute,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        ...runs.map((run) {
          final distStr = '${run.distanceKm.toStringAsFixed(2)} km';
          final durStr = '${run.duration.inMinutes}min';
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GestureDetector(
              onTap: () => onOpen(run),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: c.surfaceAlt,
                  borderRadius: BorderRadius.circular(kRadius - 4),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.directions_run_rounded,
                      size: 16,
                      color: c.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '$distStr · $durStr · ${run.formattedPace}/km',
                        style: bodyStyle(fontSize: 13, color: c.inkDim),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: c.inkMute,
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

String _formatDate(DateTime d) {
  final months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return '${days[d.weekday - 1].toUpperCase()}, ${months[d.month - 1]} ${d.day}'
      .toUpperCase();
}
