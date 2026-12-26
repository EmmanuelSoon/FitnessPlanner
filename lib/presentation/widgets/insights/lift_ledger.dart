import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:fitness_planner/domain/insights/strength_progress.dart';
import 'package:fitness_planner/presentation/widgets/insights_charts.dart';
import 'package:fitness_planner/theme/app_theme.dart';

// ─── Lift ledger ─────────────────────────────────────────────────────────
//
// A dumbbell plot: one row per ranked lift, a dot at the shared zero line
// and a dot at its percent change over the window, joined by a bar — a long
// bar reads as moving, a bare dot reads as stuck, without a legend. Per plan
// 022's design section, colour never encodes direction (a bar left of zero
// is a loss, right is a gain) and accent is reserved for the "now" endpoint
// only, so the bar and the start dot stay neutral.

const double _kLedgerNameWidth = 86;
const double _kLedgerValueWidth = 82;
const double _kLedgerPercentWidth = 52;
const double _kLedgerRowHeight = 22;

/// Pixel x of a percent value on the ledger's shared axis: inset from the
/// left edge just far enough to fit [maxLossAbs] on a single px-per-percent
/// scale shared with the gain side (sized to [scaleMax]) — "inset to leave
/// room for losses", per plan. `percent: 0` gives the shared zero line.
double _ledgerXFor(double percent, double plotWidth, double scaleMax, double maxLossAbs) =>
    fractionOfRange(percent, -maxLossAbs, scaleMax) * plotWidth;

class LiftLedger extends StatelessWidget {
  final List<LiftProgress> lifts;
  final ValueChanged<LiftProgress> onTapLift;

  const LiftLedger({super.key, required this.lifts, required this.onTapLift});

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    if (lifts.isEmpty) {
      return Text(
        "Log four sessions of a lift and it'll show up here.",
        style: bodyStyle(fontSize: 13, color: c.inkMute),
      );
    }

    final maxGain = lifts.fold<double>(0, (m, l) => math.max(m, l.percentDelta ?? 0.0));
    final maxLossAbs = lifts.fold<double>(0, (m, l) => math.max(m, -math.min(0.0, l.percentDelta ?? 0.0)));
    final scale = computeNiceScale(0, maxGain <= 0 ? 1.0 : maxGain, targetTicks: 3);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(kRadius),
        border: theme.isDark ? Border.all(color: c.hairlineSoft) : null,
        boxShadow: cardShadow(theme.isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(width: _kLedgerNameWidth + _kLedgerValueWidth),
              Expanded(
                child: SizedBox(
                  height: 14,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final plotWidth = constraints.maxWidth;
                      return Stack(
                        children: [
                          for (final tick in scale.ticks)
                            Positioned(
                              left: (_ledgerXFor(tick, plotWidth, scale.max, maxLossAbs) - 14)
                                  .clamp(0.0, math.max(0.0, plotWidth - 28)),
                              child: Text(
                                tick == 0 ? '0%' : '+${tick.round()}%',
                                style: bodyStyle(fontSize: 10, color: c.inkMute),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: _kLedgerPercentWidth),
            ],
          ),
          for (final lift in lifts)
            GestureDetector(
              onTap: () => onTapLift(lift),
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: _kLedgerNameWidth,
                      child: Text(
                        lift.exerciseName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bodyStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.ink),
                      ),
                    ),
                    SizedBox(
                      width: _kLedgerValueWidth,
                      child: Text(
                        '${fmtTrimmedNumber(lift.startValue)}→${fmtTrimmedNumber(lift.currentValue)}'
                        '${liftValueSuffix(lift.metric)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bodyStyle(fontSize: 11, color: c.inkDim),
                      ),
                    ),
                    Expanded(
                      child: SizedBox(
                        height: _kLedgerRowHeight,
                        child: CustomPaint(
                          painter: _DumbbellRowPainter(
                            percentDelta: lift.percentDelta ?? 0,
                            scaleMax: scale.max,
                            maxLossAbs: maxLossAbs,
                            barColor: c.inkDim,
                            nowColor: c.accent,
                            startColor: c.inkMute,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: _kLedgerPercentWidth,
                      child: Text(
                        liftPercentLabel(lift),
                        textAlign: TextAlign.end,
                        style: bodyStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.inkDim),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DumbbellRowPainter extends CustomPainter {
  final double percentDelta;
  final double scaleMax;
  final double maxLossAbs;
  final Color barColor;
  final Color nowColor;
  final Color startColor;

  const _DumbbellRowPainter({
    required this.percentDelta,
    required this.scaleMax,
    required this.maxLossAbs,
    required this.barColor,
    required this.nowColor,
    required this.startColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final span = scaleMax + maxLossAbs;
    final pxPerPercent = span == 0 ? 0.0 : size.width / span;
    final zeroX = maxLossAbs * pxPerPercent;
    final nowX = zeroX + percentDelta * pxPerPercent;
    final midY = size.height / 2;

    canvas.drawLine(
      Offset(zeroX, midY),
      Offset(nowX, midY),
      Paint()
        ..color = barColor
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(zeroX, midY), 3, Paint()..color = startColor);
    canvas.drawCircle(Offset(nowX, midY), 4.5, Paint()..color = nowColor);
  }

  @override
  bool shouldRepaint(covariant _DumbbellRowPainter oldDelegate) =>
      oldDelegate.percentDelta != percentDelta ||
      oldDelegate.scaleMax != scaleMax ||
      oldDelegate.maxLossAbs != maxLossAbs ||
      oldDelegate.barColor != barColor ||
      oldDelegate.nowColor != nowColor ||
      oldDelegate.startColor != startColor;
}
