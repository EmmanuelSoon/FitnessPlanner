import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/workout_draft.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/workout_preview_screen.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/exercise_slot_card.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/superset_rows.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/warmup_section.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/workout_details_fields.dart';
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
  late final WorkoutDraft _draft;
  bool _warmupExpanded = false;

  @override
  void initState() {
    super.initState();
    _draft = WorkoutDraft.from(widget.existingWorkout);
    _nameCtrl.text = _draft.name;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ─── Adding exercises ────────────────────────────────────────────────

  void _addExercise({String name = '', bool isTimed = false, String? category}) {
    setState(
      () => _draft.addExercise(
        name: name,
        isTimed: isTimed,
        category: category,
      ),
    );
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

  // ─── Navigation ──────────────────────────────────────────────────────

  void _goToPreview() {
    _draft.name = _nameCtrl.text;
    final error = _draft.validationError();
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    final workout = _draft.build();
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
  /// superset (one or more exercise cards linked together); dragging moves
  /// the whole group, exercises inside a group never get reordered by drag.
  Widget _buildExerciseList() {
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: (oldIndex, newIndex) =>
          setState(() => _draft.reorder(oldIndex, newIndex)),
      itemCount: _draft.exercises.length,
      itemBuilder: (context, si) {
        final superset = _draft.exercises[si];
        final startIndex = _draft.exercises
            .sublist(0, si)
            .fold<int>(0, (sum, s) => sum + s.exercises.length);
        final isLastSuperset = si == _draft.exercises.length - 1;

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
              onRemove: () => setState(() => _draft.removeExercise(si, ei)),
            ),
          );

          if (!isLastInGroup) {
            children.add(
              LinkRow(
                isLinked: true,
                onUnlink: () => setState(() => _draft.ungroupAt(si, ei)),
              ),
            );
          }
        }

        children.add(
          isLastSuperset
              ? const SizedBox(height: 12)
              : LinkRow(
                  isLinked: false,
                  onLink: () => setState(() => _draft.groupWithNext(si)),
                ),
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
    final totalExercises = _draft.exercises.fold(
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
                  // Not a ListView: the cards keep values that aren't in the
                  // draft (e.g. the duration while an exercise uses reps), and a
                  // ListView drops the cards that are off the screen.
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.only(bottom: 110),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        WorkoutDetailsFields(
                          nameController: _nameCtrl,
                          selectedIcon: _draft.icon,
                          onIconSelected: (icon) =>
                              setState(() => _draft.icon = icon),
                        ),

                        // ── Warm-up section ──────────────────────────
                        WarmupHeader(
                          count: _draft.warmup.length,
                          isExpanded: _warmupExpanded,
                          onTap: () =>
                              setState(() => _warmupExpanded = !_warmupExpanded),
                        ),
                        if (_warmupExpanded)
                          WarmupList(
                            exercises: _draft.warmup,
                            onAdd: () => setState(_draft.addWarmup),
                            onRemove: (i) =>
                                setState(() => _draft.removeWarmup(i)),
                          ),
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
