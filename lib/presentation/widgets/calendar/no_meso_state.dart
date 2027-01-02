import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// Shown in place of the calendar when there is no plan and no run.
class NoMesoState extends StatelessWidget {
  final VoidCallback onSetUp;

  const NoMesoState({super.key, required this.onSetUp});

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 80),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: c.hairline, width: 1.5),
            ),
            child: Icon(
              Icons.calendar_today_rounded,
              size: 28,
              color: c.inkMute,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'No mesocycle set up.',
            style: displayStyle(
              fontSize: 24,
              fontWeight: FontWeight.w500,
              color: c.ink,
              letterSpacing: -0.4,
              height: 1.1,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            'Define your training block once — the calendar fills itself in.',
            style: bodyStyle(fontSize: 14, color: c.inkDim, height: 1.5),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          AppButton(
            label: 'Set up mesocycle',
            icon: Icons.add_rounded,
            onPressed: onSetUp,
          ),
        ],
      ),
    );
  }
}
