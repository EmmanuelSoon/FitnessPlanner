import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/providers/workout_providers.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Workout Preview Screen ───────────────────────────────────────────────
class WorkoutPreviewScreen extends ConsumerStatefulWidget {
  final Workout workout;

  const WorkoutPreviewScreen({super.key, required this.workout});

  @override
  ConsumerState<WorkoutPreviewScreen> createState() =>
      _WorkoutPreviewScreenState();
}

class _WorkoutPreviewScreenState extends ConsumerState<WorkoutPreviewScreen> {
  Future<void> _saveWorkout() async {
    await ref.read(workoutsProvider.notifier).saveWorkout(widget.workout);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Workout saved!')));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final w = widget.workout;
    final exercises = w.exercises; // List<Superset>

    // Stats: total individual set count
    final totalSets = exercises.fold<int>(
      0,
      (a, s) => a + s.sets * s.exercises.length,
    );
    final durMin = w.totalDuration.inMinutes;

    String fmtDur(int min) {
      if (min < 60) return '$min min';
      final h = min ~/ 60, m = min % 60;
      return m > 0 ? '${h}h ${m}m' : '${h}h';
    }

    // Build preview rows grouped by superset, exercise-by-exercise.
    // Within a superset: intra-group exercises show '→' instead of a rest time.
    final rows = <_SetRow>[];
    for (int ssi = 0; ssi < exercises.length; ssi++) {
      final ss = exercises[ssi];
      for (int ei = 0; ei < ss.exercises.length; ei++) {
        final ex = ss.exercises[ei];
        final isLastInSuperset = ei == ss.exercises.length - 1;
        final restSec = isLastInSuperset ? ss.restAfterSet.inSeconds : 0;

        for (int s = 1; s <= ss.sets; s++) {
          rows.add(
            _SetRow(
              exName: ex.name,
              setNum: s,
              totalSets: ss.sets,
              reps: ex.reps,
              weight: ex.weight,
              restSec: restSec,
              isFirstSet: s == 1,
              isSupersetTransition: !isLastInSuperset,
              supersetBadge: s == 1 && ei == 0 && ss.isSuperset
                  ? 'SUPERSET'
                  : null,
              timedDuration: ex.timedDuration,
            ),
          );
        }
      }
    }

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                AppHeaderBar(
                  title: 'Preview',
                  leading: AppIconButton(
                    icon: Icons.arrow_back_rounded,
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 110),
                    children: [
                      // Title + stats
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.name,
                              style: displayStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w500,
                                color: c.ink,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Container(
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(kRadius),
                                border: Border.all(color: c.hairlineSoft),
                              ),
                              child: IntrinsicHeight(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: StatChip(
                                        value: durMin > 0
                                            ? fmtDur(durMin)
                                            : '—',
                                        label: 'duration',
                                      ),
                                    ),
                                    Expanded(
                                      child: StatChip(
                                        value: '$totalSets',
                                        label: 'sets',
                                        leftBorder: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Set sequence
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Column(
                          children: [
                            for (int i = 0; i < rows.length; i++)
                              _SetRowTile(
                                row: rows[i],
                                prevRow: i > 0 ? rows[i - 1] : null,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // Sticky bottom buttons
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    stops: const [0.6, 1.0],
                    colors: [c.bg, c.bg.withValues(alpha: 0)],
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Row(
                  children: [
                    AppButton(
                      label: 'Edit',
                      kind: ButtonKind.outline,
                      icon: Icons.edit_outlined,
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton(
                        label: 'Save workout',
                        full: true,
                        onPressed: _saveWorkout,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetRow {
  final String exName;
  final int setNum;
  final int totalSets;
  final int reps;
  final double weight;
  final int restSec;
  final bool isFirstSet;

  /// True when this exercise transitions directly into the next (no rest).
  final bool isSupersetTransition;

  /// Non-null on the very first set of the first exercise of a multi-exercise
  /// superset — used to render the "SUPERSET" badge in the preview.
  final String? supersetBadge;
  final Duration? timedDuration;

  const _SetRow({
    required this.exName,
    required this.setNum,
    required this.totalSets,
    required this.reps,
    required this.weight,
    required this.restSec,
    required this.isFirstSet,
    this.isSupersetTransition = false,
    this.supersetBadge,
    this.timedDuration,
  });
}

class _SetRowTile extends StatelessWidget {
  final _SetRow row;
  final _SetRow? prevRow;

  const _SetRowTile({required this.row, this.prevRow});

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (row.isFirstSet) ...[
          SizedBox(height: prevRow != null ? 18 : 6),
          // Optional SUPERSET badge above the exercise header
          if (row.supersetBadge != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  row.supersetBadge!,
                  style: bodyStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: c.accent,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                row.exName,
                style: bodyStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                row.timedDuration != null
                    ? '${row.totalSets} × ${row.timedDuration!.inSeconds}s hold'
                    : '${row.totalSets} × ${row.reps} · ${fmtWeight(row.weight)}kg',
                style: bodyStyle(
                  fontSize: 11,
                  color: c.inkMute,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.hairlineSoft)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  row.setNum.toString().padLeft(2, '0'),
                  style: monoStyle(fontSize: 12, color: c.inkMute),
                ),
              ),
              Expanded(
                child: row.timedDuration != null
                    ? Row(
                        children: [
                          Text(
                            '${row.timedDuration!.inSeconds}s',
                            style: displayStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: c.ink,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            ' hold',
                            style: bodyStyle(fontSize: 14, color: c.inkMute),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Text(
                            '${row.reps}',
                            style: displayStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: c.ink,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            ' reps',
                            style: bodyStyle(fontSize: 14, color: c.inkMute),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            fmtWeight(row.weight),
                            style: displayStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: c.ink,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            ' kg',
                            style: bodyStyle(fontSize: 14, color: c.inkMute),
                          ),
                        ],
                      ),
              ),
              // Rest / superset-transition indicator
              if (row.isSupersetTransition)
                Row(
                  children: [
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 12,
                      color: c.accent,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'superset',
                      style: bodyStyle(
                        fontSize: 11,
                        color: c.accent,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Icon(Icons.timer_outlined, size: 12, color: c.inkMute),
                    const SizedBox(width: 4),
                    Text(
                      '${row.restSec}s',
                      style: bodyStyle(fontSize: 12, color: c.inkMute),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
