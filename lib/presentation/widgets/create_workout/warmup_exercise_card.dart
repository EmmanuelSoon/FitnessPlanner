import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/format.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/exercise_library.dart';
import 'package:fitness_planner/domain/workout_draft.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/exercise_name_field.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/timed_reps_chip.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/presentation/widgets/picker_field.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Warm-up exercise card ───────────────────────────────────────────────
class WarmupExerciseCard extends StatefulWidget {
  final Exercise exercise;
  final ExerciseCardValues values;
  final int index;
  final VoidCallback onRemove;

  const WarmupExerciseCard({
    super.key,
    required this.exercise,
    required this.values,
    required this.index,
    required this.onRemove,
  });

  @override
  State<WarmupExerciseCard> createState() => _WarmupExerciseCardState();
}

class _WarmupExerciseCardState extends State<WarmupExerciseCard> {
  late bool _isTimed;

  ExerciseCardValues get _values => widget.values;

  @override
  void initState() {
    super.initState();
    _isTimed = widget.exercise.timedDuration != null;
  }

  void _setTimed(bool timed) {
    final e = widget.exercise;
    setState(() {
      _isTimed = timed;
      if (timed) {
        e.timedDuration = _values.duration;
      } else {
        e.timedDuration = null;
        if (_values.reps == 0) _values.reps = 10; // It was timed when opened.
        e.reps = _values.reps;
      }
    });
  }

  void _toggleMode() => _setTimed(!_isTimed);

  void _rename(String name) {
    setState(() => widget.exercise.name = name);
  }

  void _applyTemplate(LibraryExercise template) {
    _rename(template.name);
    if (template.isTimed != _isTimed) _setTimed(template.isTimed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final e = widget.exercise;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: c.hairlineSoft),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: c.surfaceAlt,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '${widget.index}',
                  style: monoStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: c.inkDim,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ExerciseNameField(
                  name: e.name,
                  fontSize: 14,
                  onSelected: _applyTemplate,
                  onTyped: _rename,
                ),
              ),
              TimedRepsChip(isTimed: _isTimed, onTap: _toggleMode),
              const SizedBox(width: 4),
              SizedBox(
                width: 30,
                height: 30,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.close_rounded, size: 16, color: c.inkMute),
                  onPressed: widget.onRemove,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              PickerField(
                label: _isTimed ? 'DURATION' : 'REPS',
                value: _isTimed ? formatClock(_values.duration.inSeconds) : '${_values.reps}',
                onTap: () => _isTimed
                    ? openDurationPicker(context, 'DURATION', _values.duration, (v) {
                        setState(() {
                          _values.duration = v;
                          e.timedDuration = v;
                        });
                      })
                    : openRepsPicker(context, _values.reps, (v) {
                        setState(() {
                          _values.reps = v;
                          e.reps = v;
                        });
                      }),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
