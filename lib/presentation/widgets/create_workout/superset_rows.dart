import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/format.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/presentation/widgets/picker_field.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Superset fields row ───────────────────────────────────────────────────
//
// SETS and REST belong to the group (Superset), not to any one exercise, so
// they're rendered once here, above the group's exercise card(s) — including
// groups of one, which still need both fields visible.
class SupersetFieldsRow extends StatefulWidget {
  final Superset superset;

  const SupersetFieldsRow({super.key, required this.superset});

  @override
  State<SupersetFieldsRow> createState() => _SupersetFieldsRowState();
}

class _SupersetFieldsRowState extends State<SupersetFieldsRow> {
  late int _setsValue;
  late Duration _restDuration;

  @override
  void initState() {
    super.initState();
    _setsValue = widget.superset.sets;
    _restDuration = widget.superset.restAfterSet;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.superset;
    return Row(
      children: [
        PickerField(
          label: 'SETS',
          value: '$_setsValue',
          onTap: () => openSetsPicker(context, _setsValue, (v) {
            setState(() {
              _setsValue = v;
              s.sets = v;
            });
          }),
        ),
        const SizedBox(width: 6),
        PickerField(
          label: 'REST',
          value: formatClock(_restDuration.inSeconds),
          onTap: () => openDurationPicker(context, 'REST', _restDuration, (v) {
            setState(() {
              _restDuration = v;
              s.restAfterSet = v;
            });
          }),
        ),
      ],
    );
  }
}

// ─── Link row (between exercise cards) ───────────────────────────────────
//
// Shows a visual connector when two consecutive exercises are in the same
// superset (isLinked = true), or a subtle "group with next" action otherwise.
//
class LinkRow extends StatelessWidget {
  final bool isLinked;
  final VoidCallback? onLink;
  final VoidCallback? onUnlink;

  const LinkRow({super.key, required this.isLinked, this.onLink, this.onUnlink});

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    if (isLinked) {
      // Accent connector: visual chain between grouped cards
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 0),
        child: Row(
          children: [
            // Left accent bar
            Container(
              width: 3,
              height: 28,
              margin: const EdgeInsets.only(left: 20),
              decoration: BoxDecoration(
                color: c.accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: c.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'SUPERSET',
                style: bodyStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: c.accent,
                  letterSpacing: 1.0,
                ),
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: onUnlink,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                child: Row(
                  children: [
                    Icon(Icons.link_off_rounded, size: 13, color: c.inkMute),
                    const SizedBox(width: 4),
                    Text(
                      'Ungroup',
                      style: bodyStyle(
                        fontSize: 11,
                        color: c.inkMute,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      // Subtle "group with next" option
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            const SizedBox(width: 12),
            GestureDetector(
              onTap: onLink,
              child: Row(
                children: [
                  Icon(Icons.link_rounded, size: 13, color: c.inkMute),
                  const SizedBox(width: 5),
                  Text(
                    'Group with next',
                    style: bodyStyle(
                      fontSize: 11,
                      color: c.inkMute,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
  }
}
