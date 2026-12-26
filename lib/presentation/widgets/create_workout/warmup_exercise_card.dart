import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/format.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/exercise_library.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/exercise_name_field.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/timed_reps_chip.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/presentation/widgets/picker_field.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Warm-up exercise card ───────────────────────────────────────────────
class WarmupExerciseCard extends StatefulWidget {
  final Exercise exercise;
  final int index;
  final VoidCallback onRemove;

  const WarmupExerciseCard({
    super.key,
    required this.exercise,
    required this.index,
    required this.onRemove,
  });

  @override
  State<WarmupExerciseCard> createState() => _WarmupExerciseCardState();
}

class _WarmupExerciseCardState extends State<WarmupExerciseCard> {
  late bool _isTimed;
  late int _repsValue;
  late Duration _timedValue;

  @override
  void initState() {
    super.initState();
    final e = widget.exercise;
    _isTimed = e.timedDuration != null;
    _repsValue = e.reps;
    _timedValue = e.timedDuration ?? const Duration(seconds: 30);
  }

  void _setTimed(bool timed) {
    final e = widget.exercise;
    setState(() {
      _isTimed = timed;
      if (timed) {
        e.timedDuration = _timedValue;
      } else {
        e.timedDuration = null;
        if (_repsValue == 0) _repsValue = 10; // It was timed when opened.
        e.reps = _repsValue;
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
                value: _isTimed ? formatClock(_timedValue.inSeconds) : '$_repsValue',
                onTap: () => _isTimed
                    ? openDurationPicker(context, 'DURATION', _timedValue, (v) {
                        setState(() {
                          _timedValue = v;
                          e.timedDuration = v;
                        });
                      })
                    : openRepsPicker(context, _repsValue, (v) {
                        setState(() {
                          _repsValue = v;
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
