import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Workout icon swatch ──────────────────────────────────────────────
class IconSwatch extends StatelessWidget {
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const IconSwatch({
    super.key,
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
