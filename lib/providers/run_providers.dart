import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fitness_planner/data/run_repository.dart';
import 'package:fitness_planner/domain/models/run_session.dart';
import 'package:fitness_planner/providers/mesocycle_providers.dart';
import 'package:fitness_planner/services/health_service.dart';

final runsProvider =
    AsyncNotifierProvider<RunsNotifier, List<RunSession>>(RunsNotifier.new);

class RunsNotifier extends AsyncNotifier<List<RunSession>> {
  @override
  Future<List<RunSession>> build() async =>
      ref.read(runRepositoryProvider).getAll();

  Future<void> saveRun(RunSession run) async {
    await ref.read(runRepositoryProvider).save(run);
    ref.invalidateSelf();
    await future;
    await _reschedule();
  }

  Future<void> deleteRun(String id) async {
    await ref.read(runRepositoryProvider).delete(id);
    ref.invalidateSelf();
    await future;
    await _reschedule();
  }

  Future<int>? _import;

  /// Saves any Health Connect runs not stored yet and returns how many were
  /// added. A call made while an import is running shares its result.
  Future<int> importFromHealthConnect({bool requestPermission = true}) =>
      _import ??= _importRuns(requestPermission).whenComplete(() {
        _import = null;
      });

  /// Picks up runs recorded elsewhere (e.g. on a watch) while the app was in
  /// the background, then refreshes reminders.
  Future<void> syncOnResume() async {
    try {
      await importFromHealthConnect(requestPermission: false);
    } catch (_) {
      // Reminders must still be refreshed if Health Connect is unavailable.
    }
    await _reschedule();
  }

  Future<int> _importRuns(bool requestPermission) async {
    final imported = await ref.read(healthServiceProvider).fetchRuns(
          // The last 90 days.
          since: DateTime.now().subtract(const Duration(days: 90)),
          requestPermission: requestPermission,
        );

    final repo = ref.read(runRepositoryProvider);
    var added = 0;
    for (final run in imported) {
      if (repo.exists(run.id)) continue; // dedup by id
      await repo.save(run);
      added++;
    }
    if (added > 0) {
      ref.invalidateSelf();
      await future;
      await _reschedule();
    }
    return added;
  }

  // Logged runs decide whether today's reminder is still needed.
  Future<void> _reschedule() => rescheduleNotifications(ref);
}
