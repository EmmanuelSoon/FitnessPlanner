import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Picker field ─────────────────────────────────────────────────────────
//
// A box with a label and a value that opens a picker on tap. It returns an
// Expanded, so it must be a direct child of a Row or Column.
class PickerField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const PickerField({
    super.key,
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
