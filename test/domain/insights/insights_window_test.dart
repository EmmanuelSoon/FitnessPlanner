import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/domain/insights/insights_window.dart';

void main() {
  group('resolveWeeks', () {
    final now = DateTime(2026, 9, 13);

    test('eightWeeks always resolves to 8, regardless of data', () {
      expect(resolveWeeks(InsightsWindow.eightWeeks, [], now), 8);
    });

    test('sixMonths resolves to 26 weeks', () {
      expect(resolveWeeks(InsightsWindow.sixMonths, [], now), 26);
    });

    test('oneYear resolves to 52 weeks', () {
      expect(resolveWeeks(InsightsWindow.oneYear, [], now), 52);
    });

    test('all with no data clamps to the 8-week floor', () {
      expect(resolveWeeks(InsightsWindow.all, [], now), 8);
    });

    test('all with a short history clamps to the 8-week floor', () {
      final dates = [now.subtract(const Duration(days: 10))];

      expect(resolveWeeks(InsightsWindow.all, dates, now), 8);
    });

    test('all counts every Monday week from the earliest date to now, including both', () {
      // now is a Sunday, in the week of Mon Sep 7. The earliest date is in the
      // week of Mon Apr 20, 20 weeks before it.
      final dates = [DateTime(2026, 8, 14), DateTime(2026, 4, 26)];

      expect(resolveWeeks(InsightsWindow.all, dates, now), 21);
    });

    test('all counts the same weeks whichever day of the week the earliest date is', () {
      final weeks = {
        for (var day = 20; day <= 26; day++)
          resolveWeeks(InsightsWindow.all, [DateTime(2026, 4, day, 18)], now),
      };

      expect(weeks, {21});
    });

    test('all with a very long history clamps to the 156-week ceiling', () {
      final dates = [now.subtract(const Duration(days: 365 * 5))];

      expect(resolveWeeks(InsightsWindow.all, dates, now), 156);
    });
  });

  group('bucketingFor', () {
    test('is weekly at or below 26 weeks', () {
      expect(bucketingFor(8), Bucketing.weekly);
      expect(bucketingFor(26), Bucketing.weekly);
    });

    test('is four-weekly beyond 26 weeks', () {
      expect(bucketingFor(27), Bucketing.fourWeekly);
      expect(bucketingFor(156), Bucketing.fourWeekly);
    });
  });
}
