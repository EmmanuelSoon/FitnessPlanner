import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/format.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/exercise_library.dart';
import 'package:fitness_planner/domain/models/superset.dart';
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
  final int displayIndex; // 1-based global position for the number pill
  final VoidCallback onRemove;

  const ExerciseSlotCard({
    super.key,
    required this.superset,
    required this.exercise,
    required this.displayIndex,
    required this.onRemove,
  });

  @override
  State<ExerciseSlotCard> createState() => _ExerciseSlotCardState();
}

class _ExerciseSlotCardState extends State<ExerciseSlotCard> {
  late int _repsValue;
  late double _weightValue;
  late bool _isTimed;
  late Duration _timedValue;
  // Whether the category was ever explicitly set by the user (via the
  // picker) rather than only auto-filled from a template — protects a
  // deliberate tag from being silently replaced by a later template pick.
  // For a saved exercise that isn't stored, so a category other than the
  // library's counts as set by the user.
  late bool _categoryOverridden;

  @override
  void initState() {
    super.initState();
    final e = widget.exercise;
    _repsValue = e.reps;
    _weightValue = e.weight;
    _isTimed = e.timedDuration != null;
    _timedValue = e.timedDuration ?? const Duration(seconds: 30);
    _categoryOverridden =
        e.category != null && e.category != libraryCategoryOf(e.name);
  }

  void _applyTimedMutation(bool timed) {
    final e = widget.exercise;
    _isTimed = timed;
    if (timed) {
      e.timedDuration = _timedValue;
      e.reps = 0;
    } else {
      e.timedDuration = null;
      if (_repsValue == 0) _repsValue = 10; // It was timed when opened.
      e.reps = _repsValue;
    }
  }

  void _setTimed(bool timed) => setState(() => _applyTimedMutation(timed));

  void _toggleMode() => _setTimed(!_isTimed);

  void _rename(String name) {
    setState(() => widget.exercise.name = name);
  }

  void _applyTemplate(LibraryExercise template) {
    setState(() {
      widget.exercise.name = template.name;
      if (template.isTimed != _isTimed) _applyTimedMutation(template.isTimed);
      if (!_categoryOverridden) widget.exercise.category = template.category;
    });
  }

  void _pickCategory() {
    showCategoryPicker(
      context: context,
      current: widget.exercise.category,
      onSelected: (category) => setState(() {
        widget.exercise.category = category;
        _categoryOverridden = category != null;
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
                  value: formatClock(_timedValue.inSeconds),
                  onTap: () =>
                      openDurationPicker(context, 'DURATION', _timedValue, (v) {
                        setState(() {
                          _timedValue = v;
                          e.timedDuration = v;
                        });
                      }),
                )
              else
                PickerField(
                  label: 'REPS',
                  value: '$_repsValue',
                  onTap: () => openRepsPicker(context, _repsValue, (v) {
                    setState(() {
                      _repsValue = v;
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
