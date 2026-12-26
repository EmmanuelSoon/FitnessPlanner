import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/domain/insights/strength_progress.dart';
import 'package:fitness_planner/domain/insights/verdict.dart';

LiftProgress _progress({
  String exerciseName = 'Bench Press',
  LiftStatus status = LiftStatus.progressing,
  double startValue = 60,
  double currentValue = 65,
  double? percentDelta = 8.3,
}) => LiftProgress(
  exerciseName: exerciseName,
  metric: LiftMetric.weighted,
  startValue: startValue,
  currentValue: currentValue,
  absoluteDelta: currentValue - startValue,
  percentDelta: percentDelta,
  percentPer30Days: percentDelta,
  sessionCount: 4,
  excludedHighRepSessions: 0,
  firstDate: DateTime(2026, 1, 1),
  lastDate: DateTime(2026, 2, 1),
  spanDays: 31,
  bestDate: DateTime(2026, 2, 1),
  weeksSinceBest: status == LiftStatus.holding ? 6 : 0,
  isExtrapolated: false,
  status: status,
);

void main() {
  group('computeVerdict', () {
    test('an empty ranked list reports insufficient data', () {
      final verdict = computeVerdict(const []);

      expect(verdict.kind, VerdictKind.insufficientData);
    });

    test('no lift progressing reports all-stalled', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Squat', status: LiftStatus.holding),
      ]);

      expect(verdict.kind, VerdictKind.allStalled);
    });

    test('every lift holding says nothing has moved', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Squat', status: LiftStatus.holding),
      ]);

      expect(
        (verdict.headline, verdict.detail),
        ('Nothing has moved in six weeks.', 'Your last few sessions repeated the same weights.'),
      );
    });

    test('no lift progressing and some regressing names the regressing lifts', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Squat', status: LiftStatus.holding),
        _progress(exerciseName: 'Deadlift', status: LiftStatus.regressing),
      ]);

      expect(verdict.detail, 'Deadlift is trending down.');
    });

    test('no lift progressing and some regressing does not claim nothing has moved', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Deadlift', status: LiftStatus.regressing),
      ]);

      expect(verdict.headline, 'Nothing is moving up.');
    });

    test('at least one progressing lift reports the progressing kind', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Bench Press', status: LiftStatus.progressing),
      ]);

      expect(verdict.kind, VerdictKind.progressing);
    });

    test('the headline counts how many lifts are moving out of the total', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Bench Press', status: LiftStatus.progressing),
        _progress(exerciseName: 'Squat', status: LiftStatus.holding),
      ]);

      expect(verdict.headline, 'One of two lifts is moving.');
    });

    test('a regressing lift is named in the detail line ahead of a holding lift', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Bench Press', status: LiftStatus.progressing),
        _progress(exerciseName: 'Squat', status: LiftStatus.holding),
        _progress(exerciseName: 'Deadlift', status: LiftStatus.regressing, percentDelta: -4.0),
      ]);

      expect(verdict.detail, 'Deadlift is trending down.');
    });

    test('a holding lift is named when nothing is regressing', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Bench Press', status: LiftStatus.progressing),
        _progress(exerciseName: 'Squat', status: LiftStatus.holding),
      ]);

      expect(verdict.detail, "Squat hasn't moved in six weeks.");
    });

    test('the headline uses plural wording for more than one moving lift', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Bench Press', status: LiftStatus.progressing),
        _progress(exerciseName: 'Squat', status: LiftStatus.progressing),
      ]);

      expect(verdict.headline, 'Two of two lifts are moving.');
    });

    test('every lift progressing names nothing as stuck', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Bench Press', status: LiftStatus.progressing),
        _progress(exerciseName: 'Squat', status: LiftStatus.progressing),
      ]);

      expect(verdict.detail, 'Keep it up.');
    });

    test('two regressing lifts are joined with "and"', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Bench Press', status: LiftStatus.progressing),
        for (final name in ['Squat', 'Deadlift'])
          _progress(exerciseName: name, status: LiftStatus.regressing),
      ]);

      expect(verdict.detail, 'Squat and Deadlift are trending down.');
    });

    test('beyond two holding lifts, the rest are counted instead of named', () {
      final verdict = computeVerdict([
        _progress(exerciseName: 'Bench Press', status: LiftStatus.progressing),
        for (final name in ['Squat', 'Deadlift', 'Row', 'Curl'])
          _progress(exerciseName: name, status: LiftStatus.holding),
      ]);

      expect(verdict.detail, "Squat, Deadlift, and 2 more haven't moved in six weeks.");
    });

    test('counts above ten are written as digits', () {
      final verdict = computeVerdict([
        for (var i = 0; i < 10; i++) _progress(status: LiftStatus.progressing),
        _progress(status: LiftStatus.holding),
      ]);

      expect(verdict.headline, 'Ten of 11 lifts are moving.');
    });
  });
}
