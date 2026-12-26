import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/mesocycle_repository.dart';
import '../data/override_repository.dart';
import '../data/run_override_repository.dart';
import '../data/run_repository.dart';
import '../data/session_repository.dart';
import '../domain/models/mesocycle.dart';
import '../domain/models/day_override.dart';
import '../domain/models/run_override.dart';
import '../domain/models/planned_run.dart';
import '../domain/schedule/schedule_logic.dart';
import 'workout_providers.dart';
import 'reminder_provider.dart';
import '../services/notification_service.dart';

// ─── Active mesocycle ID (stored in shared_preferences) ───────────────

class ActiveMesoIdNotifier extends AsyncNotifier<String?> {
  static const _key = 'active_mesocycle_id';

  @override
  Future<String?> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  Future<void> setActive(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, id);
    }
    state = AsyncData(id);
  }
}

final activeMesoIdProvider =
    AsyncNotifierProvider<ActiveMesoIdNotifier, String?>(ActiveMesoIdNotifier.new);

// ─── Derived: active Mesocycle object ─────────────────────────────────

final activeMesocycleProvider = Provider<Mesocycle?>((ref) {
  final mesoList = ref.watch(mesocyclesProvider).asData?.value ?? [];
  final activeId = ref.watch(activeMesoIdProvider).asData?.value;
  if (activeId == null) return null;
  try {
    return mesoList.firstWhere((m) => m.id == activeId);
  } catch (_) {
    return null;
  }
});

// ─── All mesocycles ───────────────────────────────────────────────────

class MesocyclesNotifier extends AsyncNotifier<List<Mesocycle>> {
  @override
  Future<List<Mesocycle>> build() async =>
      ref.read(mesocycleRepositoryProvider).getAll();

  /// With [activate], also makes it the active mesocycle. It is stored first,
  /// so a failed save leaves the active one as it was, and it is activated
  /// before reminders are rescheduled, so they are for this mesocycle.
  Future<void> save(Mesocycle meso, {bool activate = false}) async {
    await ref.read(mesocycleRepositoryProvider).save(meso);
    ref.invalidateSelf();
    await future;
    if (activate) {
      await ref.read(activeMesoIdProvider.notifier).setActive(meso.id);
    }
    _refreshReminders();
  }

  Future<void> delete(String id) async {
    if (ref.read(activeMesoIdProvider).asData?.value == id) {
      await ref.read(activeMesoIdProvider.notifier).setActive(null);
    }
    await ref.read(mesocycleRepositoryProvider).delete(id);
    await ref.read(overrideRepositoryProvider).clearMeso(id);
    await ref.read(runOverrideRepositoryProvider).clearMeso(id);
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  // Turns every weekday with this workout into a rest day, in all mesocycles,
  // and drops the day changes that set it.
  Future<void> removeWorkout(String workoutId) async {
    final repo = ref.read(mesocycleRepositoryProvider);
    for (final meso in repo.getAll()) {
      if (!meso.weekdayWorkouts.containsValue(workoutId)) continue;
      await repo.save(meso.copyWith(weekdayWorkouts: {
        for (final MapEntry(:key, :value) in meso.weekdayWorkouts.entries)
          key: value == workoutId ? null : value,
      }));
    }
    await ref.read(overrideRepositoryProvider).clearWorkout(workoutId);
    ref.invalidateSelf();
    ref.invalidate(overridesProvider);
    await future;
    _refreshReminders();
  }

  // Appends a CycleAdjustment, deduping any existing adjustment with the
  // same effectiveDate (replacing it), then sorts chronologically.
  Future<void> appendAdjustment(String mesoId, CycleAdjustment adj) async {
    final list = ref.read(mesocycleRepositoryProvider).getAll();
    final idx = list.indexWhere((m) => m.id == mesoId);
    if (idx < 0) return;
    final meso = list[idx];
    final adjustments = List<CycleAdjustment>.from(meso.adjustments)
      ..removeWhere((a) => a.effectiveDate == adj.effectiveDate)
      ..add(adj);
    adjustments.sort((a, b) => a.effectiveDate.compareTo(b.effectiveDate));
    await ref
        .read(mesocycleRepositoryProvider)
        .save(meso.copyWith(adjustments: adjustments));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  /// Reschedules reminders and reports a failure, for the reminder settings.
  Future<void> reschedule() => ref.read(reminderSchedulerProvider).reschedule();

  void _refreshReminders() => ref.read(reminderSchedulerProvider).refresh();
}

final mesocyclesProvider =
    AsyncNotifierProvider<MesocyclesNotifier, List<Mesocycle>>(MesocyclesNotifier.new);

// ─── Per-day overrides for the active mesocycle ───────────────────────

class OverridesNotifier extends AsyncNotifier<List<DayOverride>> {
  @override
  Future<List<DayOverride>> build() async {
    final meso = ref.watch(activeMesocycleProvider);
    if (meso == null) return [];
    return ref.read(overrideRepositoryProvider).forMeso(meso.id);
  }

  String? _activeMesoId() => ref.read(activeMesocycleProvider)?.id;

  Future<void> setWorkout(DateTime date, String workoutId) async {
    final mesoId = _activeMesoId();
    if (mesoId == null) return;
    await ref.read(overrideRepositoryProvider).save(DayOverride(
      mesocycleId: mesoId,
      date: normalizeDate(date),
      kind: OverrideKind.setWorkout,
      workoutId: workoutId,
    ));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  Future<void> setRest(DateTime date) async {
    final mesoId = _activeMesoId();
    if (mesoId == null) return;
    await ref.read(overrideRepositoryProvider).save(DayOverride(
      mesocycleId: mesoId,
      date: normalizeDate(date),
      kind: OverrideKind.rest,
    ));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  Future<void> clearOverride(DateTime date) async {
    final mesoId = _activeMesoId();
    if (mesoId == null) return;
    await ref
        .read(overrideRepositoryProvider)
        .clear(mesoId, normalizeDate(date));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  // Moves [workoutId] from [from] to [to] by setting a rest override on [from]
  // and a setWorkout override on [to]. The caller passes the workoutId since
  // it already knows which workout is displayed on [from].
  Future<void> move(DateTime from, DateTime to, String workoutId) async {
    final mesoId = _activeMesoId();
    if (mesoId == null) return;
    final repo = ref.read(overrideRepositoryProvider);
    await repo.save(DayOverride(
      mesocycleId: mesoId,
      date: normalizeDate(from),
      kind: OverrideKind.rest,
    ));
    await repo.save(DayOverride(
      mesocycleId: mesoId,
      date: normalizeDate(to),
      kind: OverrideKind.setWorkout,
      workoutId: workoutId,
    ));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  void _refreshReminders() => ref.read(reminderSchedulerProvider).refresh();
}

final overridesProvider =
    AsyncNotifierProvider<OverridesNotifier, List<DayOverride>>(OverridesNotifier.new);

// ─── Per-day planned-run overrides for the active mesocycle ───────────

class RunOverridesNotifier extends AsyncNotifier<List<RunOverride>> {
  @override
  Future<List<RunOverride>> build() async {
    final meso = ref.watch(activeMesocycleProvider);
    if (meso == null) return [];
    return ref.read(runOverrideRepositoryProvider).forMeso(meso.id);
  }

  String? _activeMesoId() => ref.read(activeMesocycleProvider)?.id;

  Future<void> setRun(DateTime date, PlannedRun run) async {
    final mesoId = _activeMesoId();
    if (mesoId == null) return;
    await ref.read(runOverrideRepositoryProvider).save(RunOverride(
      mesocycleId: mesoId,
      date: normalizeDate(date),
      kind: RunOverrideKind.setRun,
      plannedRun: run,
    ));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  Future<void> clearRun(DateTime date) async {
    final mesoId = _activeMesoId();
    if (mesoId == null) return;
    await ref.read(runOverrideRepositoryProvider).save(RunOverride(
      mesocycleId: mesoId,
      date: normalizeDate(date),
      kind: RunOverrideKind.clearRun,
    ));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  Future<void> clearOverride(DateTime date) async {
    final mesoId = _activeMesoId();
    if (mesoId == null) return;
    await ref
        .read(runOverrideRepositoryProvider)
        .clear(mesoId, normalizeDate(date));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  // Moves [run] from [from] to [to] by clearing the run on [from] and setting
  // it on [to]. Mirrors OverridesNotifier.move for workouts.
  Future<void> moveRun(DateTime from, DateTime to, PlannedRun run) async {
    final mesoId = _activeMesoId();
    if (mesoId == null) return;
    final repo = ref.read(runOverrideRepositoryProvider);
    await repo.save(RunOverride(
      mesocycleId: mesoId,
      date: normalizeDate(from),
      kind: RunOverrideKind.clearRun,
    ));
    await repo.save(RunOverride(
      mesocycleId: mesoId,
      date: normalizeDate(to),
      kind: RunOverrideKind.setRun,
      plannedRun: run,
    ));
    ref.invalidateSelf();
    await future;
    _refreshReminders();
  }

  void _refreshReminders() => ref.read(reminderSchedulerProvider).refresh();
}

final runOverridesProvider =
    AsyncNotifierProvider<RunOverridesNotifier, List<RunOverride>>(RunOverridesNotifier.new);

// ─── Reminder rescheduling ────────────────────────────────────────────

final reminderSchedulerProvider =
    Provider<ReminderScheduler>(ReminderScheduler.new);

// Runs reschedules one at a time. Each one cancels every reminder and then
// adds them back, so an older call still running could otherwise restore a
// reminder that a newer call had just dropped.
class ReminderScheduler {
  ReminderScheduler(this._ref);

  final Ref _ref;
  Future<void>? _previous;

  /// Reschedules in the background, for a change that is already stored: the
  /// caller doesn't wait, and an error is only logged.
  void refresh() {
    unawaited(reschedule().catchError((Object e) {
      debugPrint('Rescheduling reminders failed: $e');
    }));
  }

  Future<void> reschedule() {
    final next = _previous?.then((_) => _reschedule()) ?? _reschedule();
    // A failure is reported to its own caller but mustn't block later calls.
    _previous = next.then((_) {}, onError: (_) {});
    return next;
  }

  // The current value if it's up to date, otherwise waits for it to load.
  FutureOr<T> _loaded<T>(AsyncValue<T> current, Future<T> Function() load) =>
      current.hasValue && !current.isLoading ? current.requireValue : load();

  Future<void> _reschedule() async {
    // Wait for each of these to load: nothing else may have asked for them
    // yet, e.g. when a run is imported right after launch.
    final reminderState = await _loaded(
        _ref.read(reminderProvider), () => _ref.read(reminderProvider.future));
    final activeId = await _loaded(_ref.read(activeMesoIdProvider),
        () => _ref.read(activeMesoIdProvider.future));
    final mesoList = await _loaded(_ref.read(mesocyclesProvider),
        () => _ref.read(mesocyclesProvider.future));
    final workouts = await _loaded(
        _ref.read(workoutsProvider), () => _ref.read(workoutsProvider.future));
  Mesocycle? meso;
    if (activeId != null) {
      try {
        meso = mesoList.firstWhere((m) => m.id == activeId);
      } catch (_) {}
    }
    final overrideRepo = _ref.read(overrideRepositoryProvider);
    final runOverrideRepo = _ref.read(runOverrideRepositoryProvider);

    // Logged training by local calendar day, so a reminder for something already
    // done today can be skipped. Read straight from the repositories (like the
    // override repos above) so the data is fresh even right after a save.
    final sessions = _ref.read(sessionRepositoryProvider).getAll();
    final runs = _ref.read(runRepositoryProvider).getAll();

    final activeMeso = meso;
    await _ref.read(notificationServiceProvider).rescheduleAll(
      meso: activeMeso,
      overrideForDate: (date) =>
          activeMeso != null ? overrideRepo.get(activeMeso.id, date) : null,
      plannedRunForDate: (date) => activeMeso != null
          ? plannedRunForDate(
              activeMeso, runOverrideRepo.get(activeMeso.id, date), date)
          : null,
      // Any saved session counts (even one ended early), but it must be the
      // scheduled workout; a different workout leaves the reminder in place.
      workoutDoneOn: (date, workoutId) => sessions.any((s) =>
          s.workoutId == workoutId &&
          normalizeDate(s.startedAt) == normalizeDate(date)),
      // Any run counts toward the planned run: imported runs don't reliably
      // carry the planned run type, so matching on type would miss real runs.
      runDoneOn: (date) =>
          runs.any((r) => normalizeDate(r.startedAt) == normalizeDate(date)),
      workouts: workouts,
      time: reminderState.time,
      enabled: reminderState.enabled,
    );
  }
}
