import 'package:mocktail/mocktail.dart';

import 'package:fitness_planner/services/notification_service.dart';

/// Accepts reschedules without touching the notification plugin, for widget
/// tests whose saves and deletes refresh reminders as a side effect.
class SilentNotificationService extends Fake implements NotificationService {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}
