import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// The seconds before the workout begins.
class CountdownView extends StatelessWidget {
  final int seconds;
  final String workoutName;

  const CountdownView({
    super.key,
    required this.seconds,
    required this.workoutName,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'GET READY',
                style: bodyStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.inkMute,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '$seconds',
                style: monoStyle(
                  fontSize: 112,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                workoutName,
                style: displayStyle(
                  fontSize: 20,
                  color: c.inkDim,
                  letterSpacing: -0.3,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
