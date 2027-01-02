import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/format.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/exercise_library.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/workout_draft.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/exercise_name_field.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/timed_reps_chip.dart';
import 'package:fitness_planner/presentation/widgets/exercise_library_picker.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/presentation/widgets/picker_field.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Exercise slot card ───────────────────────────────────────────────────
//
// Renders one exercise within a (possibly multi-exercise) Superset. SETS and
// REST are shared per group and rendered once by SupersetFieldsRow, not here
// — every exercise row uniformly shows REPS (or DURATION) and WEIGHT.
//
class ExerciseSlotCard extends StatefulWidget {
  final Superset superset;
  final Exercise exercise;
  final ExerciseCardValues values;
  final int displayIndex; // 1-based global position for the number pill
  final VoidCallback onRemove;

  const ExerciseSlotCard({
    super.key,
    required this.superset,
    required this.exercise,
    required this.values,
    required this.displayIndex,
    required this.onRemove,
  });

  @override
  State<ExerciseSlotCard> createState() => _ExerciseSlotCardState();
}

class _ExerciseSlotCardState extends State<ExerciseSlotCard> {
  late double _weightValue;
  late bool _isTimed;

  ExerciseCardValues get _values => widget.values;

  @override
  void initState() {
    super.initState();
    final e = widget.exercise;
    _weightValue = e.weight;
    _isTimed = e.timedDuration != null;
  }

  void _applyTimedMutation(bool timed) {
    final e = widget.exercise;
    _isTimed = timed;
    if (timed) {
      e.timedDuration = _values.duration;
      e.reps = 0;
    } else {
      e.timedDuration = null;
      if (_values.reps == 0) _values.reps = 10; // It was timed when opened.
      e.reps = _values.reps;
    }
  }

  void _setTimed(bool timed) => setState(() => _applyTimedMutation(timed));

  void _toggleMode() => _setTimed(!_isTimed);

  void _rename(String name) {
    final e = widget.exercise;
    if (name == e.name) return;
    setState(() {
      e.name = name;
      if (!_values.categoryChosen) e.category = libraryCategoryOf(name);
    });
  }

  void _applyTemplate(LibraryExercise template) {
    setState(() {
      widget.exercise.name = template.name;
      if (template.isTimed != _isTimed) _applyTimedMutation(template.isTimed);
      if (!_values.categoryChosen) widget.exercise.category = template.category;
    });
  }

  void _pickCategory() {
    showCategoryPicker(
      context: context,
      current: widget.exercise.category,
      onSelected: (category) => setState(() {
        widget.exercise.category = category;
        _values.categoryChosen = category != null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final e = widget.exercise;
    final s = widget.superset;
    final isInGroup = s.exercises.length > 1;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: Border.all(color: c.hairlineSoft),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: index pill + name + (superset badge) + remove
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: isInGroup
                      ? c.accent.withValues(alpha: 0.15)
                      : c.surfaceAlt,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '${widget.displayIndex}',
                  style: monoStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isInGroup ? c.accent : c.inkDim,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ExerciseNameField(
                  name: e.name,
                  fontSize: 15,
                  onSelected: _applyTemplate,
                  onTyped: _rename,
                ),
              ),
              GestureDetector(
                onTap: _pickCategory,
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
                    e.category ?? 'Category',
                    style: bodyStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: e.category == null ? c.inkMute : c.inkDim,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              TimedRepsChip(isTimed: _isTimed, onTap: _toggleMode),
              const SizedBox(width: 4),
              SizedBox(
                width: 32,
                height: 32,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.close_rounded, size: 18, color: c.inkMute),
                  onPressed: widget.onRemove,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Field grid: REPS (or DURATION) + WEIGHT, uniformly on every row.
          Row(
            children: [
              if (_isTimed)
                PickerField(
                  label: 'DURATION',
                  value: formatClock(_values.duration.inSeconds),
                  onTap: () =>
                      openDurationPicker(context, 'DURATION', _values.duration, (v) {
                        setState(() {
                          _values.duration = v;
                          e.timedDuration = v;
                        });
                      }),
                )
              else
                PickerField(
                  label: 'REPS',
                  value: '${_values.reps}',
                  onTap: () => openRepsPicker(context, _values.reps, (v) {
                    setState(() {
                      _values.reps = v;
                      e.reps = v;
                    });
                  }),
                ),
              const SizedBox(width: 6),
              PickerField(
                label: 'WEIGHT',
                value: '${fmtWeight(_weightValue)} kg',
                onTap: () => openWeightPicker(context, _weightValue, (v) {
                  setState(() {
                    _weightValue = v;
                    e.weight = v;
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
