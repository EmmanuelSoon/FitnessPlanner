import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/workout_icons.dart';
import 'package:fitness_planner/presentation/widgets/create_workout/icon_swatch.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Workout name and icon ────────────────────────────────────────────────
class WorkoutDetailsFields extends StatelessWidget {
  final TextEditingController nameController;
  final String? selectedIcon; // key into kWorkoutIcons
  final ValueChanged<String> onIconSelected;

  const WorkoutDetailsFields({
    super.key,
    required this.nameController,
    required this.selectedIcon,
    required this.onIconSelected,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    return Padding(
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
            controller: nameController,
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
                  selected: selectedIcon == entry.key,
                  onTap: () => onIconSelected(entry.key),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
