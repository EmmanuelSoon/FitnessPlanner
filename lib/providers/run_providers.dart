import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    _refreshReminders();
  }

  Future<void> deleteRun(String id) async {
    await _rememberDeleted(id);
    await ref.read(runRepositoryProvider).delete(id);
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  Future<int>? _import;
  bool _importAsksPermission = false;

  /// Saves any Health Connect runs not stored yet and returns how many were
  /// added. A call made while an import is running shares its result, unless
  /// this call needs the permission prompt and that one skipped it.
  Future<int> importFromHealthConnect({
    bool requestPermission = true,
    Duration lookback = const Duration(days: 90),
  }) {
    final running = _import;
    if (running != null) {
      if (!requestPermission || _importAsksPermission) return running;
      return running
          .then((added) => added, onError: (_) => 0)
          .then((added) async =>
              added + await importFromHealthConnect(lookback: lookback));
    }
    _importAsksPermission = requestPermission;
    return _import =
        _importRuns(requestPermission, lookback).whenComplete(() {
      _import = null;
    });
  }

  /// Picks up runs recorded elsewhere (e.g. on a watch) while the app was in
  /// the background, then refreshes reminders.
  Future<void> syncOnResume() async {
    var added = 0;
    try {
      added = await importFromHealthConnect(
        requestPermission: false,
        lookback: const Duration(days: 7),
      );
    } catch (_) {
      // Reminders must still be refreshed if Health Connect is unavailable.
    }
    // An import that added runs has already rescheduled.
    if (added == 0) _refreshReminders();
  }

  Future<int> _importRuns(bool requestPermission, Duration lookback) async {
    final repo = ref.read(runRepositoryProvider);
    final prefs = await SharedPreferences.getInstance();
    final deleted = (prefs.getStringList(_deletedKey) ?? []).toSet();
    bool skip(String id) => deleted.contains(id) || repo.exists(id);

    final imported = await ref.read(healthServiceProvider).fetchRuns(
          since: DateTime.now().subtract(lookback),
          requestPermission: requestPermission,
          skip: skip,
        );

    var added = 0;
    for (final run in imported) {
      if (skip(run.id)) continue;
      await repo.save(run);
      added++;
    }
    if (added > 0) {
      ref.invalidateSelf();
      await future;
      _refreshReminders();
    }
    return added;
  }

  // Health Connect keeps a run after it's deleted here, so remember its ID to
  // stop the next sync bringing it back.
  static const _deletedKey = 'deleted_health_connect_run_ids';

  Future<void> _rememberDeleted(String id) async {
    if (!id.startsWith('hc_')) return;
    final prefs = await SharedPreferences.getInstance();
    final ids = {...?prefs.getStringList(_deletedKey), id};
    await prefs.setStringList(_deletedKey, ids.toList());
  }

  // Logged runs decide whether today's reminder is still needed.
  void _refreshReminders() => ref.read(reminderSchedulerProvider).refresh();
}
