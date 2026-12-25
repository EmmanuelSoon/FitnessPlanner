import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_planner/services/notification_service.dart';

void main() {
  group('scheduleModeFor', () {
    test('uses an exact alarm when allowed', () {
      expect(scheduleModeFor(true), AndroidScheduleMode.exactAllowWhileIdle);
    });

    test('falls back to inexact when exact alarms are refused', () {
      expect(scheduleModeFor(false), AndroidScheduleMode.inexactAllowWhileIdle);
    });

    test('falls back to inexact when the platform cannot say', () {
      expect(scheduleModeFor(null), AndroidScheduleMode.inexactAllowWhileIdle);
    });
  });
}
