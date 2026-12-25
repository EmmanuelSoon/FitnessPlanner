import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/models/workout_icons.dart';
import 'package:fitness_planner/domain/models/default_warmup.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/workout_preview_screen.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/exercise_slot_card.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/icon_swatch.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/superset_rows.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/warmup_exercise_card.dart';
import 'package:fitness_planner/presentation/widgets/exercise_library_picker.dart';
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
          SupersetFieldsRow(key: ValueKey('${superset.id}-fields'), superset: superset),
          const SizedBox(height: 8),
        ];
        for (int ei = 0; ei < superset.exercises.length; ei++) {
          final isLastInGroup = ei == superset.exercises.length - 1;

          children.add(
            ExerciseSlotCard(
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
              LinkRow(isLinked: true, onUnlink: () => _ungroupAt(si, ei)),
            );
          }
        }

        children.add(
          isLastSuperset
              ? const SizedBox(height: 12)
              : LinkRow(isLinked: false, onLink: () => _groupWithNext(si)),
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
                                  IconSwatch(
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
