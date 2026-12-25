import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/exercise_library.dart';
import 'package:fitness_planner/presentation/widgets/exercise_library_picker.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Exercise name field ──────────────────────────────────────────────────
//
// Reads like a text field, but tapping it reopens the exercise library sheet
// pre-filled with the current name, so suggestions are always one tap away.
//
class ExerciseNameField extends StatelessWidget {
  final String name;
  final double fontSize;
  final void Function(LibraryExercise) onSelected;
  final void Function(String) onTyped;

  const ExerciseNameField({
    super.key,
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
