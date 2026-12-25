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

  Future<void> saveSession(WorkoutSession session) async {
    await ref.read(sessionRepositoryProvider).save(session);
    ref.invalidateSelf();
    await future;
    // The session is stored by now, so a reminder error isn't a failed save.
    try {
      await _reschedule();
    } catch (e) {
      debugPrint('Rescheduling reminders after a save failed: $e');
    }
  }

  Future<void> deleteSession(String id) async {
    await ref.read(sessionRepositoryProvider).delete(id);
    ref.invalidateSelf();
    await future;
    await _reschedule();
  }

  // Logged sessions decide whether today's reminder is still needed.
  Future<void> _reschedule() => rescheduleNotifications(ref);
}
