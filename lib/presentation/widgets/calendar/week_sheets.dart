import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/models/mesocycle.dart';
import 'package:fitness_planner/domain/schedule/schedule_logic.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/theme/app_theme.dart';

/// Asks before the rest week starts early. The sheet closes before [onConfirm]
/// runs.
void showEarlyRestSheet(
  BuildContext context, {
  required Mesocycle meso,
  required VoidCallback onConfirm,
}) {
  final c = AppThemeData.of(context).c;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadius + 8)),
      ),
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 20,
        bottom: 28 + MediaQuery.of(ctx).padding.bottom,
      ),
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
          Text(
            'Start rest week early?',
            style: displayStyle(
              fontSize: 22,
              fontWeight: FontWeight.w500,
              color: c.ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'This week becomes your rest week. After ${meso.restWeeks == 1 ? "it" : "${meso.restWeeks} rest weeks"} pass${meso.restWeeks == 1 ? "es" : ""}, a fresh training block will begin automatically.',
            style: bodyStyle(fontSize: 14, color: c.inkDim, height: 1.5),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Cancel',
                  kind: ButtonKind.outline,
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: 'Start rest week',
                  onPressed: () {
                    Navigator.pop(ctx);
                    onConfirm();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Asks which week of the cycle [today] is in. The sheet closes before
/// [onSelected] gets the index of that week.
void showSetCurrentWeekSheet(
  BuildContext context, {
  required Mesocycle meso,
  required DateTime today,
  required ValueChanged<int> onSelected,
}) {
  final c = AppThemeData.of(context).c;
  final totalLen = meso.trainingWeeks + meso.restWeeks;
  final options = <String>[
    ...List.generate(meso.trainingWeeks, (i) => 'Week ${i + 1} · Training'),
    ...List.generate(
      meso.restWeeks,
      (i) => meso.restWeeks == 1 ? 'Rest week' : 'Rest week ${i + 1}',
    ),
  ];
  final currentIdx = cycleWeekIndexForDate(meso, today).clamp(0, totalLen - 1);
  int selectedIdx = currentIdx;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(kRadius + 8),
          ),
        ),
        padding: EdgeInsets.only(
          left: 22,
          right: 22,
          top: 20,
          bottom: 28 + MediaQuery.of(ctx).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            Text(
              "I'm currently on…",
              style: displayStyle(
                fontSize: 20,
                fontWeight: FontWeight.w500,
                color: c.ink,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'This only affects this week onward — past weeks are unchanged.',
              style: bodyStyle(fontSize: 13, color: c.inkDim),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 160,
              child: CupertinoPicker(
                scrollController: FixedExtentScrollController(
                  initialItem: currentIdx,
                ),
                itemExtent: 44,
                onSelectedItemChanged: (i) => selectedIdx = i,
                children: options
                    .map(
                      (o) => Center(
                        child: Text(
                          o,
                          style: bodyStyle(fontSize: 16, color: c.ink),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Set week',
              full: true,
              onPressed: () {
                Navigator.pop(ctx);
                onSelected(selectedIdx);
              },
            ),
          ],
        ),
      ),
    ),
  );
}
