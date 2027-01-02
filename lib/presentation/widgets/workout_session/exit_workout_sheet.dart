import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// Asks what to do with the progress so far. Returns 'save', 'discard', or null
/// when the sheet is dismissed.
Future<String?> showExitWorkoutSheet(
  BuildContext context, {
  required bool isFinished,
}) async {
  final theme = AppThemeData.of(context);
  final c = theme.c;
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(kRadius + 8)),
      ),
      padding: EdgeInsets.fromLTRB(
          22, 20, 22, 28 + MediaQuery.of(context).padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Exit workout?',
              style: displayStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                  color: c.ink,
                  letterSpacing: -0.3)),
          const SizedBox(height: 10),
          Text(
              isFinished
                  ? 'Save your finished workout to history?'
                  : 'Save your partial progress to history?',
              style: bodyStyle(
                  fontSize: 14, color: c.inkDim, height: 1.5)),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                  child: AppButton(
                      label: 'Discard',
                      kind: ButtonKind.outline,
                      onPressed: () =>
                          Navigator.pop(ctx, 'discard'))),
              const SizedBox(width: 10),
              Expanded(
                  child: AppButton(
                      label: isFinished ? 'Save workout' : 'Save progress',
                      onPressed: () =>
                          Navigator.pop(ctx, 'save'))),
            ],
          ),
        ],
      ),
    ),
  );
}
