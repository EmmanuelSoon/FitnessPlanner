import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/mesocycle.dart';
import '../domain/models/day_override.dart';
import '../domain/models/run_override.dart';
import '../domain/models/planned_run.dart';
import '../domain/models/workout.dart';
import '../domain/models/run_session.dart';
import '../domain/models/workout_session.dart';
import '../domain/schedule/schedule_logic.dart';
import '../providers/clock_provider.dart';
import '../providers/mesocycle_providers.dart';
import '../providers/workout_providers.dart';
import '../providers/run_providers.dart';
import '../providers/session_providers.dart';
import 'run_detail_screen.dart';
import 'record_run_screen.dart';
import '../theme/app_theme.dart';
import 'mesocycle_setup_screen.dart';
import 'workout_start_preview_screen.dart';
import 'widgets/app_widgets.dart';
import 'widgets/calendar/day_sheet.dart';
import 'widgets/calendar/no_meso_state.dart';
import 'widgets/calendar/week_banner.dart';
import 'widgets/calendar/week_sheets.dart';
import 'widgets/month_grid.dart';
import 'widgets/rebuild_on_resume.dart';
import 'widgets/reminder_picker.dart';
import 'widgets/workout_picker.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen>
    with RebuildOnResume {
  late DateTime _visibleMonth;

  // Read each time: this screen stays open across midnight.
  DateTime get _today => ref.read(clockProvider)();

  @override
  void initState() {
    super.initState();
    final today = _today;
    _visibleMonth = DateTime(today.year, today.month);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppThemeData.of(context).c;
    final today = _today;
    final meso = ref.watch(activeMesocycleProvider);
    final overrides = ref.watch(overridesProvider).asData?.value ?? [];
    final runOverrides = ref.watch(runOverridesProvider).asData?.value ?? [];
    final workouts = ref.watch(workoutsProvider).asData?.value ?? [];
    final runs = ref.watch(runsProvider).asData?.value ?? [];
    final sessions = ref.watch(sessionsProvider).asData?.value ?? [];

    final overrideMap = <String, DayOverride>{};
    for (final o in overrides) {
      overrideMap[_dateKey(o.date)] = o;
    }
    final runOverrideMap = <String, RunOverride>{};
    for (final o in runOverrides) {
      runOverrideMap[_dateKey(o.date)] = o;
    }
    final workoutNames = <String, String>{
      for (final w in workouts) w.id: w.name,
    };
    final workoutIcons = <String, String?>{
      for (final w in workouts) w.id: w.icon,
    };
    final workoutMap = <String, Workout>{for (final w in workouts) w.id: w};

    // Resolves the planned run for a date via template + override (rest-week aware).
    PlannedRun? plannedRunFor(DateTime date) => meso == null
        ? null
        : plannedRunForDate(meso, runOverrideMap[_dateKey(date)], date);

    // Group runs by local calendar day for the calendar grid.
    final runsByDay = <String, List<RunSession>>{};
    for (final r in runs) {
      final key = _dateKey(r.startedAt);
      runsByDay.putIfAbsent(key, () => []).add(r);
    }

    // Group completed workout sessions by local calendar day.
    final workoutSessionsByDay = <String, List<WorkoutSession>>{};
    for (final s in sessions) {
      final key = _dateKey(s.startedAt);
      workoutSessionsByDay.putIfAbsent(key, () => []).add(s);
    }

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context, c, meso),
            if (meso != null)
              WeekBanner(
                meso: meso,
                today: today,
                onEarlyRest: () => _showEarlyRestSheet(meso),
                onAdjustWeek: () => _showSetWeekSheet(meso),
              ),
            Expanded(
              child: (meso == null && runs.isEmpty)
                  ? NoMesoState(onSetUp: () => _pushSetup(context, null))
                  : SingleChildScrollView(
                      child: Column(
                        children: [
                          const SizedBox(height: 8),
                          MonthGrid(
                            month: _visibleMonth,
                            today: today,
                            meso: meso,
                            overrideForDate: (date) =>
                                overrideMap[_dateKey(date)],
                            workoutNames: workoutNames,
                            workoutIcons: workoutIcons,
                            plannedRunForDate: plannedRunFor,
                            runsByDay: runsByDay,
                            workoutSessionsByDay: workoutSessionsByDay,
                            onDayTap: (date, workoutId, workoutName) =>
                                _showDaySheet(
                                  context,
                                  date: date,
                                  workoutId: workoutId,
                                  workout: workoutId != null
                                      ? workoutMap[workoutId]
                                      : null,
                                  workouts: workouts,
                                  overrideMap: overrideMap,
                                  meso: meso,
                                  runsForDate: runsByDay[_dateKey(date)] ?? [],
                                  plannedRun: plannedRunFor(date),
                                  hasRunOverride: runOverrideMap.containsKey(
                                    _dateKey(date),
                                  ),
                                  sessionsForDate:
                                      workoutSessionsByDay[_dateKey(date)] ??
                                      [],
                                ),
                          ),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Header ─────────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context, AppColors c, Mesocycle? meso) {
    final label = '${_monthName(_visibleMonth.month)} ${_visibleMonth.year}'
        .toUpperCase();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
      child: Row(
        children: [
          AppIconButton(
            icon: Icons.chevron_left_rounded,
            onPressed: () => setState(
              () => _visibleMonth = DateTime(
                _visibleMonth.year,
                _visibleMonth.month - 1,
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() {
                final today = _today;
                _visibleMonth = DateTime(today.year, today.month);
              }),
              child: Center(
                child: Text(
                  label,
                  style: bodyStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
          ),
          AppIconButton(
            icon: Icons.chevron_right_rounded,
            onPressed: () => setState(
              () => _visibleMonth = DateTime(
                _visibleMonth.year,
                _visibleMonth.month + 1,
              ),
            ),
          ),
          AppIconButton(
            icon: Icons.notifications_outlined,
            onPressed: () => showReminderPicker(context),
          ),
          AppIconButton(
            icon: Icons.edit_outlined,
            onPressed: () => _pushSetup(context, meso),
          ),
        ],
      ),
    );
  }

  // ─── Navigation ───────────────────────────────────────────────────────

  void _pushSetup(BuildContext context, Mesocycle? meso) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MesocycleSetupScreen(existingMeso: meso),
      ),
    );
  }

  // ─── Sheets ───────────────────────────────────────────────────────────
  // The actions live here and not in the sheets: they run after the sheet has
  // closed, when its own ref can no longer be used.

  void _showDaySheet(
    BuildContext context, {
    required DateTime date,
    required String? workoutId,
    required Workout? workout,
    required List<Workout> workouts,
    required Map<String, DayOverride> overrideMap,
    required Mesocycle? meso,
    required List<RunSession> runsForDate,
    required PlannedRun? plannedRun,
    required bool hasRunOverride,
    required List<WorkoutSession> sessionsForDate,
  }) {
    final isFuture = date.isAfter(_today);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DaySheet(
        date: date,
        workoutId: workoutId,
        workout: workout,
        hasPlan: meso != null,
        hasOverride: overrideMap.containsKey(_dateKey(date)),
        isFuture: isFuture,
        sessions: sessionsForDate,
        plannedRun: plannedRun,
        hasRunOverride: hasRunOverride,
        runs: runsForDate,
        onStartWorkout: () =>
            _push(WorkoutStartPreviewScreen(workout: workout!)),
        onMoveWorkout: () async {
          final picked = await _pickNewDate(date);
          if (picked == null) return;
          await ref
              .read(overridesProvider.notifier)
              .move(date, picked, workoutId!);
        },
        onClearWorkout: () =>
            ref.read(overridesProvider.notifier).setRest(date),
        onSetUpPlan: () => _pushSetup(context, null),
        onAddWorkout: () => showWorkoutPicker(
          context: context,
          workouts: workouts,
          selectedWorkoutId: null,
          onSelected: (id) async {
            if (id != null) {
              await ref.read(overridesProvider.notifier).setWorkout(date, id);
            }
          },
        ),
        onResetWorkout: () =>
            ref.read(overridesProvider.notifier).clearOverride(date),
        onLogPlannedRun: () => _push(
          RecordRunScreen(
            initialDate: date,
            initialRunType: plannedRun!.type,
            initialDistanceMeters: plannedRun.targetDistanceMeters,
            initialDuration: plannedRun.targetDuration,
          ),
        ),
        onMoveRun: () async {
          final picked = await _pickNewDate(date);
          if (picked == null) return;
          await ref
              .read(runOverridesProvider.notifier)
              .moveRun(date, picked, plannedRun!);
        },
        onClearRun: () =>
            ref.read(runOverridesProvider.notifier).clearRun(date),
        onResetRun: () =>
            ref.read(runOverridesProvider.notifier).clearOverride(date),
        onOpenRun: (run) => _push(RunDetailScreen(run: run)),
        onLogRun: () => _push(RecordRunScreen(initialDate: date)),
      ),
    );
  }

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  /// Returns null when the user cancels, or this screen is gone by then.
  Future<DateTime?> _pickNewDate(DateTime date) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date.add(const Duration(days: 1)),
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    return mounted ? picked : null;
  }

  void _showEarlyRestSheet(Mesocycle meso) => showEarlyRestSheet(
    context,
    meso: meso,
    onConfirm: () => ref
        .read(mesocyclesProvider.notifier)
        .appendAdjustment(meso.id, earlyRestAdjustment(meso, _today)),
  );

  void _showSetWeekSheet(Mesocycle meso) => showSetCurrentWeekSheet(
    context,
    meso: meso,
    today: _today,
    onSelected: (week) => ref
        .read(mesocyclesProvider.notifier)
        .appendAdjustment(meso.id, setCurrentWeekAdjustment(_today, week)),
  );

  // ─── Helpers ─────────────────────────────────────────────────────────

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _monthName(int m) => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][m - 1];
}
