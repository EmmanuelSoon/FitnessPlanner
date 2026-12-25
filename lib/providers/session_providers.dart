import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fitness_planner/data/session_repository.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';
import 'package:fitness_planner/providers/mesocycle_providers.dart';

final sessionsProvider =
    AsyncNotifierProvider<SessionsNotifier, List<WorkoutSession>>(SessionsNotifier.new);

class SessionsNotifier extends AsyncNotifier<List<WorkoutSession>> {
  @override
  Future<List<WorkoutSession>> build() async =>
      ref.read(sessionRepositoryProvider).getAll();

  /// Completes once the session is stored. Reloading the list and rescheduling
  /// reminders continue afterwards, so they can't hold up the caller.
  Future<void> saveSession(WorkoutSession session) async {
    await ref.read(sessionRepositoryProvider).save(session);
    ref.invalidateSelf();
    unawaited(_logReload());
    unawaited(_reschedule());
  }

  // Reloads now rather than on the next read, which would still get the old
  // list.
  Future<void> _logReload() async {
    try {
      await future;
    } catch (e) {
      debugPrint('Reloading the sessions failed: $e');
    }
  }

  Future<void> deleteSession(String id) async {
    await ref.read(sessionRepositoryProvider).delete(id);
    ref.invalidateSelf();
    await future;
    await _reschedule();
  }

  // Logged sessions decide whether today's reminder is still needed. They're
  // already stored or deleted by now, so a reminder error is only logged.
  Future<void> _reschedule() async {
    try {
      await rescheduleNotifications(ref);
    } catch (e) {
      debugPrint('Rescheduling reminders failed: $e');
    }
  }
}
