import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/models/workout_icons.dart';
import 'package:fitness_planner/domain/models/default_warmup.dart';
import 'package:fitness_planner/domain/models/exercise_library.dart';
import 'package:fitness_planner/providers/workout_providers.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/exercise_library_picker.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/theme/app_theme.dart';

class CreateWorkoutScreen extends StatefulWidget {
  final Workout? existingWorkout;
  const CreateWorkoutScreen({super.key, this.existingWorkout});

  @override
  State<CreateWorkoutScreen> createState() => _CreateWorkoutScreenState();
}

class _CreateWorkoutScreenState extends State<CreateWorkoutScreen> {
  final _nameCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<Superset> _exercises = [];
  final List<Exercise> _warmup = [];
  bool _warmupExpanded = false;
  String? _selectedIcon;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingWorkout;
    if (existing != null) {
      _nameCtrl.text = existing.name;
      _selectedIcon = existing.icon;
      // Deep-copy each superset so edits don't mutate the cached Workout.
      _exercises.addAll(
        existing.exercises.map(
          (s) => Superset(
            id: s.id,
            exercises: s.exercises
                .map(
                  (e) => Exercise(
                    name: e.name,
                    reps: e.reps,
                    sets: e.sets,
                    restTime: e.restTime,
                    weight: e.weight,
                    timedDuration: e.timedDuration,
                    category: e.category,
                  ),
                )
                .toList(),
            sets: s.sets,
            restAfterSet: s.restAfterSet,
          ),
        ),
      );
      _warmup.addAll(
        existing.warmup.map(
          (e) => Exercise(
            name: e.name,
            reps: e.reps,
            sets: e.sets,
            restTime: e.restTime,
            weight: e.weight,
            timedDuration: e.timedDuration,
            category: e.category,
          ),
        ),
      );
    } else {
      _warmup.addAll(createDefaultWarmup());
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ─── Exercise list mutations ─────────────────────────────────────────

  void _addExercise({String name = '', bool isTimed = false, String? category}) {
    setState(() {
      _exercises.add(
        Superset(
          exercises: [
            Exercise(
              name: name,
              reps: isTimed ? 0 : 10,
              sets: 1,
              restTime: Duration.zero,
              weight: 0,
              timedDuration: isTimed ? const Duration(seconds: 30) : null,
              category: category,
            ),
          ],
          sets: 3,
          restAfterSet: const Duration(seconds: 60),
        ),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  void _openExercisePicker() {
    showExerciseLibraryPicker(
      context: context,
      onSelected: (template) => _addExercise(
        name: template.name,
        isTimed: template.isTimed,
        category: template.category,
      ),
      onBlank: (typedName) => _addExercise(name: typedName),
    );
  }

  void _removeExerciseFromSuperset(int supersetIdx, int exIdx) {
    setState(() {
      final s = _exercises[supersetIdx];
      if (s.exercises.length == 1) {
        _exercises.removeAt(supersetIdx);
      } else {
        s.exercises.removeAt(exIdx);
      }
    });
  }

  /// Merges superset[supersetIdx] and superset[supersetIdx+1] into one group.
  void _groupWithNext(int supersetIdx) {
    setState(() {
      final current = _exercises[supersetIdx];
      final next = _exercises[supersetIdx + 1];
      current.exercises.addAll(next.exercises);
      _exercises.removeAt(supersetIdx + 1);
    });
  }

  /// Splits superset[supersetIdx] at [afterExIdx]:
  /// exercises[0..afterExIdx] stay; exercises[afterExIdx+1..] become a new superset.
  void _ungroupAt(int supersetIdx, int afterExIdx) {
    setState(() {
      final s = _exercises[supersetIdx];
      final after = s.exercises.sublist(afterExIdx + 1);
      s.exercises.removeRange(afterExIdx + 1, s.exercises.length);
      _exercises.insert(
        supersetIdx + 1,
        Superset(exercises: after, sets: s.sets, restAfterSet: s.restAfterSet),
      );
    });
  }

  /// Moves the whole superset group at [oldIndex] to [newIndex] (groups
  /// reorder as a unit; exercises inside a group stay together).
  void _reorderSupersets(int oldIndex, int newIndex) {
    setState(() {
      final item = _exercises.removeAt(oldIndex);
      _exercises.insert(newIndex, item);
    });
  }

  void _addWarmupExercise() {
    setState(() {
      _warmup.add(
        Exercise(
          name: '',
          reps: 0,
          sets: 1,
          restTime: Duration.zero,
          timedDuration: const Duration(seconds: 30),
        ),
      );
    });
  }

  void _removeWarmupExercise(int index) {
    setState(() => _warmup.removeAt(index));
  }

  // ─── Navigation ──────────────────────────────────────────────────────

  void _goToPreview() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a workout name')),
      );
      return;
    }
    if (_exercises.any((s) => s.exercises.any((e) => e.name.trim().isEmpty))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All exercises must have a name')),
      );
      return;
    }
    if (_warmup.any((e) => e.name.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All warm-up exercises must have a name')),
      );
      return;
    }

    final workout = Workout(
      id:
          widget.existingWorkout?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      exercises: List.of(_exercises),
      warmup: List.of(_warmup),
      icon: _selectedIcon,
    );
    Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => WorkoutPreviewScreen(workout: workout)),
    ).then((saved) {
      if (!mounted) return;
      if (saved == true) {
        if (widget.existingWorkout != null) {
          Navigator.pop(context);
        } else {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      }
    });
  }

  // ─── Exercise list rendering ─────────────────────────────────────────

  /// Builds a reorderable list of superset groups. Each item is a whole
  /// [Superset] (one or more exercise cards linked together); dragging moves
  /// the whole group, exercises inside a group never get reordered by drag.
  Widget _buildExerciseList() {
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: _reorderSupersets,
      itemCount: _exercises.length,
      itemBuilder: (context, si) {
        final superset = _exercises[si];
        final startIndex = _exercises
            .sublist(0, si)
            .fold<int>(0, (sum, s) => sum + s.exercises.length);
        final isLastSuperset = si == _exercises.length - 1;

        final children = <Widget>[
          _SupersetFieldsRow(key: ValueKey('${superset.id}-fields'), superset: superset),
          const SizedBox(height: 8),
        ];
        for (int ei = 0; ei < superset.exercises.length; ei++) {
          final isLastInGroup = ei == superset.exercises.length - 1;

          children.add(
            _ExerciseSlotCard(
              // Keyed by exercise, not position: the card copies its values into
              // State, so a position key would show a removed exercise's values
              // on the next card.
              key: ObjectKey(superset.exercises[ei]),
              superset: superset,
              exercise: superset.exercises[ei],
              displayIndex: startIndex + ei + 1,
              onRemove: () => _removeExerciseFromSuperset(si, ei),
            ),
          );

          if (!isLastInGroup) {
            children.add(
              _LinkRow(isLinked: true, onUnlink: () => _ungroupAt(si, ei)),
            );
          }
        }

        children.add(
          isLastSuperset
              ? const SizedBox(height: 12)
              : _LinkRow(isLinked: false, onLink: () => _groupWithNext(si)),
        );

        return ReorderableDelayedDragStartListener(
          key: ValueKey(superset.id),
          index: si,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        );
      },
    );
  }

  // ─── Build ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final isEdit = widget.existingWorkout != null;
    final totalExercises = _exercises.fold(
      0,
      (sum, s) => sum + s.exercises.length,
    );

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                AppHeaderBar(
                  title: isEdit ? 'Edit workout' : 'New workout',
                  leading: AppIconButton(
                    icon: Icons.arrow_back_rounded,
                    onPressed: () => Navigator.pop(context),
                  ),
                  trailing: AppIconButton(
                    icon: Icons.check_rounded,
                    onPressed: _goToPreview,
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.only(bottom: 110),
                    children: [
                      // Workout name field
                      Padding(
                        padding: const EdgeInsets.fromLTRB(kSpaceMd, 8, kSpaceMd, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'WORKOUT NAME',
                              style: bodyStyle(
                                fontSize: kTextLabel,
                                fontWeight: FontWeight.w500,
                                color: c.inkMute,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _nameCtrl,
                              style: displayStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w500,
                                color: c.ink,
                                letterSpacing: -0.5,
                              ),
                              decoration: InputDecoration(
                                hintText: 'e.g. Chest & Triceps',
                                hintStyle: displayStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w500,
                                  color: c.inkMute,
                                  letterSpacing: -0.5,
                                ),
                                border: UnderlineInputBorder(
                                  borderSide: BorderSide(color: c.hairline),
                                ),
                                enabledBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(color: c.hairline),
                                ),
                                focusedBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: c.accent,
                                    width: 1.5,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.only(
                                  bottom: 8,
                                ),
                              ),
                              onSubmitted: (_) =>
                                  FocusScope.of(context).unfocus(),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'ICON',
                              style: bodyStyle(
                                fontSize: kTextLabel,
                                fontWeight: FontWeight.w500,
                                color: c.inkMute,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final entry in kWorkoutIcons.entries)
                                  _IconSwatch(
                                    icon: entry.value,
                                    selected: _selectedIcon == entry.key,
                                    onTap: () => setState(
                                      () => _selectedIcon = entry.key,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // ── Warm-up section ──────────────────────────
                      GestureDetector(
                        onTap: () =>
                            setState(() => _warmupExpanded = !_warmupExpanded),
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
                                    '${_warmup.length}',
                                    style: bodyStyle(
                                      fontSize: kTextLabel,
                                      fontWeight: FontWeight.w500,
                                      color: c.inkMute,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    _warmupExpanded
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
                      ),
                      if (_warmupExpanded) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: kSpaceMd),
                          child: Column(
                            children: [
                              ..._warmup.asMap().entries.map((entry) {
                                final i = entry.key;
                                final ex = entry.value;
                                return Padding(
                                  key: ObjectKey(ex),
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: WarmupExerciseCard(
                                    exercise: ex,
                                    index: i + 1,
                                    onRemove: () => _removeWarmupExercise(i),
                                  ),
                                );
                              }),
                              GestureDetector(
                                onTap: _addWarmupExercise,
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
                        ),
                      ],
                      const SizedBox(height: 18),

                      // ── Main exercises section ────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(kSpaceMd, 4, kSpaceMd, 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'EXERCISES',
                              style: bodyStyle(
                                fontSize: kTextLabel,
                                fontWeight: FontWeight.w500,
                                color: c.inkMute,
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              '$totalExercises',
                              style: bodyStyle(
                                fontSize: kTextLabel,
                                fontWeight: FontWeight.w500,
                                color: c.inkMute,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: kSpaceMd),
                        child: Column(
                          children: [
                            _buildExerciseList(),
                            GestureDetector(
                              onTap: _openExercisePicker,
                              child: Container(
                                height: 50,
                                decoration: BoxDecoration(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(kRadius),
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
                                      size: 18,
                                      color: c.ink,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Add exercise',
                                      style: bodyStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: c.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            // Sticky bottom CTA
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
                child: AppButton(
                  label: 'Preview workout →',
                  full: true,
                  onPressed: _goToPreview,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Workout icon swatch ──────────────────────────────────────────────
class _IconSwatch extends StatelessWidget {
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _IconSwatch({
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? c.accent : c.surfaceAlt,
          border: selected ? null : Border.all(color: c.hairline),
        ),
        child: Icon(icon, size: 20, color: selected ? c.accentInk : c.inkDim),
      ),
    );
  }
}

// ─── Warm-up exercise card (unchanged) ───────────────────────────────────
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
        _repsValue = 10;
        e.reps = 10;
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
                child: _ExerciseNameField(
                  name: e.name,
                  fontSize: 14,
                  onSelected: _applyTemplate,
                  onTyped: _rename,
                ),
              ),
              GestureDetector(
                onTap: _toggleMode,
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
                    _isTimed ? '⏱ Timed' : '🔢 Reps',
                    style: bodyStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: c.inkDim,
                    ),
                  ),
                ),
              ),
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
              _PickerField(
                label: _isTimed ? 'DURATION' : 'REPS',
                value: _isTimed ? _fmtDuration(_timedValue) : '$_repsValue',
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

// ─── Exercise slot card ───────────────────────────────────────────────────
//
// Renders one exercise within a (possibly multi-exercise) Superset. SETS and
// REST are shared per group and rendered once by _SupersetFieldsRow, not here
// — every exercise row uniformly shows REPS (or DURATION) and WEIGHT.
//
class _ExerciseSlotCard extends StatefulWidget {
  final Superset superset;
  final Exercise exercise;
  final int displayIndex; // 1-based global position for the number pill
  final VoidCallback onRemove;

  const _ExerciseSlotCard({
    super.key,
    required this.superset,
    required this.exercise,
    required this.displayIndex,
    required this.onRemove,
  });

  @override
  State<_ExerciseSlotCard> createState() => _ExerciseSlotCardState();
}

class _ExerciseSlotCardState extends State<_ExerciseSlotCard> {
  late int _repsValue;
  late double _weightValue;
  late bool _isTimed;
  late Duration _timedValue;
  // Whether the category was ever explicitly set by the user (via the
  // picker) rather than only auto-filled from a template — protects a
  // deliberate tag from being silently replaced by a later template pick.
  late bool _categoryOverridden;

  @override
  void initState() {
    super.initState();
    final e = widget.exercise;
    _repsValue = e.reps;
    _weightValue = e.weight;
    _isTimed = e.timedDuration != null;
    _timedValue = e.timedDuration ?? const Duration(seconds: 30);
    _categoryOverridden = e.category != null;
  }

  void _applyTimedMutation(bool timed) {
    final e = widget.exercise;
    _isTimed = timed;
    if (timed) {
      e.timedDuration = _timedValue;
      e.reps = 0;
    } else {
      e.timedDuration = null;
      _repsValue = 10;
      e.reps = 10;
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
                child: _ExerciseNameField(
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
              GestureDetector(
                onTap: _toggleMode,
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
                    _isTimed ? '⏱ Timed' : '🔢 Reps',
                    style: bodyStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: c.inkDim,
                    ),
                  ),
                ),
              ),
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
                _PickerField(
                  label: 'DURATION',
                  value: _fmtDuration(_timedValue),
                  onTap: () =>
                      openDurationPicker(context, 'DURATION', _timedValue, (v) {
                        setState(() {
                          _timedValue = v;
                          e.timedDuration = v;
                        });
                      }),
                )
              else
                _PickerField(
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
              _PickerField(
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

// ─── Superset fields row ───────────────────────────────────────────────────
//
// SETS and REST belong to the group (Superset), not to any one exercise, so
// they're rendered once here, above the group's exercise card(s) — including
// groups of one, which still need both fields visible.
class _SupersetFieldsRow extends StatefulWidget {
  final Superset superset;

  const _SupersetFieldsRow({super.key, required this.superset});

  @override
  State<_SupersetFieldsRow> createState() => _SupersetFieldsRowState();
}

class _SupersetFieldsRowState extends State<_SupersetFieldsRow> {
  late int _setsValue;
  late Duration _restDuration;

  @override
  void initState() {
    super.initState();
    _setsValue = widget.superset.sets;
    _restDuration = widget.superset.restAfterSet;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.superset;
    return Row(
      children: [
        _PickerField(
          label: 'SETS',
          value: '$_setsValue',
          onTap: () => openSetsPicker(context, _setsValue, (v) {
            setState(() {
              _setsValue = v;
              s.sets = v;
            });
          }),
        ),
        const SizedBox(width: 6),
        _PickerField(
          label: 'REST',
          value: _fmtDuration(_restDuration),
          onTap: () => openDurationPicker(context, 'REST', _restDuration, (v) {
            setState(() {
              _restDuration = v;
              s.restAfterSet = v;
            });
          }),
        ),
      ],
    );
  }
}

// ─── Link row (between exercise cards) ───────────────────────────────────
//
// Shows a visual connector when two consecutive exercises are in the same
// superset (isLinked = true), or a subtle "group with next" action otherwise.
//
class _LinkRow extends StatelessWidget {
  final bool isLinked;
  final VoidCallback? onLink;
  final VoidCallback? onUnlink;

  const _LinkRow({required this.isLinked, this.onLink, this.onUnlink});

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    if (isLinked) {
      // Accent connector: visual chain between grouped cards
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 0),
        child: Row(
          children: [
            // Left accent bar
            Container(
              width: 3,
              height: 28,
              margin: const EdgeInsets.only(left: 20),
              decoration: BoxDecoration(
                color: c.accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: c.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'SUPERSET',
                style: bodyStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: c.accent,
                  letterSpacing: 1.0,
                ),
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: onUnlink,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                child: Row(
                  children: [
                    Icon(Icons.link_off_rounded, size: 13, color: c.inkMute),
                    const SizedBox(width: 4),
                    Text(
                      'Ungroup',
                      style: bodyStyle(
                        fontSize: 11,
                        color: c.inkMute,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      // Subtle "group with next" option
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            const SizedBox(width: 12),
            GestureDetector(
              onTap: onLink,
              child: Row(
                children: [
                  Icon(Icons.link_rounded, size: 13, color: c.inkMute),
                  const SizedBox(width: 5),
                  Text(
                    'Group with next',
                    style: bodyStyle(
                      fontSize: 11,
                      color: c.inkMute,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
  }
}

// ─── Exercise name field ──────────────────────────────────────────────────
//
// Reads like a text field, but tapping it reopens the exercise library sheet
// pre-filled with the current name, so suggestions are always one tap away.
//
class _ExerciseNameField extends StatelessWidget {
  final String name;
  final double fontSize;
  final void Function(LibraryExercise) onSelected;
  final void Function(String) onTyped;

  const _ExerciseNameField({
    required this.name,
    required this.fontSize,
    required this.onSelected,
    required this.onTyped,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showExerciseLibraryPicker(
        context: context,
        initialQuery: name,
        autofocus: true,
        onSelected: onSelected,
        onBlank: onTyped,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                name.isEmpty ? 'Exercise name' : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: bodyStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                  color: name.isEmpty ? c.inkMute : c.ink,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.search_rounded, size: 15, color: c.inkMute),
          ],
        ),
      ),
    );
  }
}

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

// ─── Duration formatter ───────────────────────────────────────────────────
String _fmtDuration(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

// ─── Picker bottom sheets ─────────────────────────────────────────────────
// Sets / reps / weight / duration wheels live in widgets/number_picker_sheet.dart.

// ─── Picker field (tap-to-open, same visual style as _NumField) ───────────
class _PickerField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _PickerField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: c.bg,
            borderRadius: BorderRadius.circular(kRadius - 6),
            border: Border.all(color: c.hairlineSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: bodyStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: c.inkMute,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: displayStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
