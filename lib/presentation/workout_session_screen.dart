import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:fitness_planner/domain/models/superset.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';
import 'package:fitness_planner/domain/models/logged_set.dart';
import 'package:fitness_planner/domain/session_progress.dart';
import 'package:fitness_planner/providers/session_providers.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/presentation/widgets/workout_session/countdown_view.dart';
import 'package:fitness_planner/presentation/widgets/workout_session/exercise_view.dart';
import 'package:fitness_planner/presentation/widgets/workout_session/exit_workout_sheet.dart';
import 'package:fitness_planner/presentation/widgets/workout_session/hold_view.dart';
import 'package:fitness_planner/presentation/widgets/workout_session/rest_view.dart';
import 'package:fitness_planner/presentation/workout_complete_screen.dart';
import 'package:fitness_planner/services/beep_player.dart';
import 'package:fitness_planner/theme/app_theme.dart';

class WorkoutSessionScreen extends ConsumerStatefulWidget {
  final Workout workout;
  const WorkoutSessionScreen({super.key, required this.workout});

  @override
  ConsumerState<WorkoutSessionScreen> createState() =>
      _WorkoutSessionScreenState();
}

class _WorkoutSessionScreenState
    extends ConsumerState<WorkoutSessionScreen> {
  late final List<WorkoutSlot> _sequence;
  late final DateTime _startedAt;

  int _index = 0;
  final List<LoggedSet> _logged = [];

  Timer? _restTimer;
  int _restSecondsRemaining = 0;
  int _restTotal = 0;
  bool _isResting = false;
  bool _isPaused = false;

  // Hold-timer state (timed exercises)
  Timer? _holdTimer;
  int _holdSecondsRemaining = 0;
  int _holdTotal = 0;
  bool _isHolding = false;

  // Elapsed timer
  Timer? _elapsedTimer;
  int _elapsedSeconds = 0;

  // 5-second countdown before workout begins (Item 2.3)
  Timer? _countdownTimer;
  int _countdownSeconds = 5;
  bool _isCountingDown = false;

  // Audio (Item 2.2)
  final _beep = BeepPlayer();

  // Actual reps/weight for the current set, adjusted via scroll-wheel pickers.
  int _actualReps = 0;
  double _actualWeight = 0;

  // True while the session is being saved, so it can't be saved twice.
  bool _isFinishing = false;

  // Shared by every save attempt: a retry overwrites instead of duplicating.
  String? _sessionId;

  // The finished workout when its save failed. Retries save this same session,
  // so no set is lost or logged again.
  WorkoutSession? _unsavedSession;

  @override
  void initState() {
    super.initState();
    _sequence = widget.workout.generateWorkoutSequence();
    _startedAt = DateTime.now();
    _prefillControllers();
    WakelockPlus.enable(); // Item 2.1
    if (_sequence.isNotEmpty) {
      _startCountdown(); // Item 2.3
    } else {
      _startElapsedTimer();
    }
  }

  @override
  void dispose() {
    _restTimer?.cancel();
    _holdTimer?.cancel();
    _elapsedTimer?.cancel();
    _countdownTimer?.cancel();
    _beep.dispose();
    WakelockPlus.disable(); // Item 2.1
    super.dispose();
  }

  void _prefillControllers() {
    if (_index < _sequence.length) {
      final e = _sequence[_index];
      _actualReps = e.reps;
      _actualWeight = e.weight;
    }
  }

  // ─── Countdown (Item 2.3) ─────────────────────────────────────────────
  void _startCountdown() {
    setState(() {
      _isCountingDown = true;
      _countdownSeconds = 5;
    });
    _playBeep();
    HapticFeedback.mediumImpact();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = _countdownSeconds - 1;
      if (next > 0) {
        setState(() => _countdownSeconds = next);
        _playBeep();
        HapticFeedback.mediumImpact();
      } else {
        t.cancel();
        setState(() {
          _countdownSeconds = 0;
          _isCountingDown = false;
        });
        HapticFeedback.heavyImpact();
        _startElapsedTimer();
        _maybeStartHold();
      }
    });
  }

  void _startElapsedTimer() {
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds++);
    });
  }

  void _maybeStartHold() {
    if (_index < _sequence.length) {
      final e = _sequence[_index];
      if (e.timedDuration != null) {
        setState(() {
          _holdTotal = e.timedDuration!.inSeconds;
          _holdSecondsRemaining = _holdTotal;
          _isHolding = true;
          _isPaused = false;
        });
        _startHoldTimer();
      }
    }
  }

  void _startHoldTimer() {
    _holdTimer?.cancel();
    _holdTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _holdSecondsRemaining--);
      if (_holdSecondsRemaining <= 3 && _holdSecondsRemaining > 0) {
        _playBeep();
        _vibrate(100);
      }
      if (_holdSecondsRemaining <= 0) {
        t.cancel();
        _vibrate(250);
        _finishSet();
      }
    });
  }

  void _toggleHoldPause() {
    if (_isPaused) {
      setState(() => _isPaused = false);
      _startHoldTimer();
    } else {
      _holdTimer?.cancel();
      setState(() => _isPaused = true);
    }
  }

  // ─── Sound & haptic helpers (Item 2.2) ───────────────────────────────
  void _playBeep() => _beep.play();

  void _vibrate(int ms) {
    Vibration.vibrate(duration: ms).catchError((_) {});
  }

  // ─── Set actions ──────────────────────────────────────────────────────
  void _finishSet() {
    if (_isFinishing) return;
    final e = _sequence[_index];
    if (e.timedDuration != null) {
      _holdTimer?.cancel();
      setState(() => _isHolding = false);
      _logged.add(LoggedSet(
        exerciseName: e.name,
        targetReps: 0,
        targetWeight: e.weight,
        actualReps: 0,
        actualWeight: e.weight,
        skipped: false,
        heldSeconds: _holdTotal,
        targetSeconds: _holdTotal,
        category: e.category,
      ));
    } else {
      _logged.add(LoggedSet(
        exerciseName: e.name,
        targetReps: e.reps,
        targetWeight: e.weight,
        actualReps: _actualReps,
        actualWeight: _actualWeight,
        skipped: false,
        category: e.category,
      ));
    }
    _vibrate(250); // Item 2.2 — set complete feedback
    _advance();
  }

  void _skipSet() {
    if (_isFinishing) return;
    final e = _sequence[_index];
    if (e.timedDuration != null) {
      _holdTimer?.cancel();
      setState(() => _isHolding = false);
    }
    _logged.add(LoggedSet(
      exerciseName: e.name,
      targetReps: e.reps,
      targetWeight: e.weight,
      actualReps: 0,
      actualWeight: 0,
      skipped: true,
      category: e.category,
    ));
    _advance();
  }

  void _advance() {
    if (_index >= _sequence.length - 1) {
      _finishWorkout(completed: true);
      return;
    }
    final restSeconds = _sequence[_index].restTime.inSeconds;
    if (restSeconds <= 0) {
      _endRest();
      return;
    }
    setState(() {
      _isResting = true;
      _restSecondsRemaining = restSeconds;
      _restTotal = restSeconds;
      _isPaused = false;
    });
    _startRestTimer();
  }

  void _startRestTimer() {
    _restTimer?.cancel();
    _restTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _restSecondsRemaining--);
      // Item 2.2 — countdown beeps in final 3 seconds
      if (_restSecondsRemaining <= 3 &&
          _restSecondsRemaining > 0) {
        _playBeep();
        _vibrate(100);
      }
      if (_restSecondsRemaining <= 0) {
        t.cancel();
        _vibrate(250); // Item 2.2 — rest ended
        _endRest();
      }
    });
  }

  void _togglePause() {
    if (_isPaused) {
      setState(() => _isPaused = false);
      _startRestTimer();
    } else {
      _restTimer?.cancel();
      setState(() => _isPaused = true);
    }
  }

  void _skipRest() {
    _restTimer?.cancel();
    _endRest();
  }

  void _addRestTime(int extraSeconds) {
    setState(() => _restSecondsRemaining += extraSeconds);
  }

  // Item 1.1 — subtract rest time, clamped to 0
  void _subtractRestTime(int seconds) {
    setState(() {
      _restSecondsRemaining =
          (_restSecondsRemaining - seconds).clamp(0, _restTotal + 3600);
    });
  }

  void _endRest() {
    setState(() {
      _index++;
      _isResting = false;
      _isPaused = false;
    });
    _prefillControllers();
    _maybeStartHold();
  }

  /// Returns false if the save failed and the user is still on this screen.
  Future<bool> _finishWorkout({required bool completed}) async {
    if (_isFinishing) return true;
    setState(() => _isFinishing = true);
    // Clear an earlier failure message so it can't show on the next screen.
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    _restTimer?.cancel();
    _holdTimer?.cancel();
    _elapsedTimer?.cancel();
    _countdownTimer?.cancel();
    WakelockPlus.disable();
    final session = _unsavedSession ?? WorkoutSession(
      id: _sessionId ??= DateTime.now().millisecondsSinceEpoch.toString(),
      workoutId: widget.workout.id,
      workoutName: widget.workout.name,
      startedAt: _startedAt,
      endedAt: DateTime.now(),
      completed: completed,
      sets: List.unmodifiable(_logged),
    );
    try {
      await ref.read(sessionsProvider.notifier).saveSession(session);
    } catch (e) {
      debugPrint('Saving the workout session failed: $e');
      if (!mounted) return false;
      setState(() {
        _isFinishing = false;
        if (completed) _unsavedSession = session;
      });
      if (completed) return false; // _buildUnsavedView offers the retry.
      _startElapsedTimer();
      WakelockPlus.enable();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Could not save workout. Please try again.')),
      );
      return false;
    }
    if (!mounted) return true;
    _closeRoutesAbove();
    if (completed) {
      // Item 3.2 — push workout complete screen
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => WorkoutCompleteScreen(session: session),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Progress saved.')),
      );
      Navigator.of(context).pop();
    }
    return true;
  }

  /// Closes anything open on top of this screen, so that leaving it can't act
  /// on another route and keep this screen underneath.
  void _closeRoutesAbove() {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    Navigator.of(context).popUntil((r) => r == route);
  }

  /// Restarts the rest or hold timer stopped for the exit sheet, unless the
  /// user had already paused it.
  void _resumeActiveTimer() {
    if (!mounted || _isPaused) return;
    if (_isResting) {
      _startRestTimer();
    } else if (_isHolding) {
      _startHoldTimer();
    }
  }

  Future<void> _handleBackPressed() async {
    if (_isFinishing) return;
    if (_isCountingDown) {
      _countdownTimer?.cancel();
      WakelockPlus.disable();
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (_logged.isEmpty) {
      WakelockPlus.disable();
      Navigator.of(context).pop();
      return;
    }
    // Stop the timers, or a hold that ends behind the sheet finishes the set.
    _restTimer?.cancel();
    _holdTimer?.cancel();
    final choice = await showExitWorkoutSheet(
      context,
      isFinished: _unsavedSession != null,
    );
    if (choice == 'save') {
      final saved = await _finishWorkout(completed: _unsavedSession != null);
      if (!saved) _resumeActiveTimer();
    } else if (choice == 'discard') {
      WakelockPlus.disable();
      if (!mounted) return;
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      Navigator.of(context).pop();
    } else {
      _resumeActiveTimer();
    }
  }

  String _fmtElapsed() {
    final m = _elapsedSeconds ~/ 60;
    final s = _elapsedSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackPressed();
      },
      // No input while saving: a picker opened then would be closed in place of
      // this screen once the save is done.
      child: AbsorbPointer(
        absorbing: _isFinishing,
        child: _buildCurrentView(),
      ),
    );
  }

  Widget _buildCurrentView() {
    if (_sequence.isEmpty) return _buildEmptyState();
    if (_unsavedSession != null) return _buildUnsavedView();
    if (_isCountingDown) {
      return CountdownView(
        seconds: _countdownSeconds,
        workoutName: widget.workout.name,
      );
    }
    if (_isResting) return _buildRestView();
    if (_isHolding) return _buildHoldView();
    return _buildExerciseView();
  }

  // ─── Finished, but the save failed ────────────────────────────────────
  Widget _buildUnsavedView() {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              child: Row(
                children: [
                  AppIconButton(
                    icon: Icons.close_rounded,
                    onPressed: _handleBackPressed,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        size: 56, color: c.inkMute),
                    const SizedBox(height: 18),
                    Text(
                      'Could not save workout',
                      style: displayStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w500,
                          color: c.ink),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Your workout is finished but not saved yet.',
                      style: bodyStyle(
                          fontSize: 14, color: c.inkDim, height: 1.5),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    AppButton(
                      label: _isFinishing ? 'Saving…' : 'Try again',
                      onPressed: () => _finishWorkout(completed: true),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_amber_rounded,
                    size: 56, color: c.inkMute),
                const SizedBox(height: 18),
                Text(
                  'No sets to perform',
                  style: displayStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w500,
                      color: c.ink),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  'Edit the workout to add exercises with sets > 0.',
                  style: bodyStyle(
                      fontSize: 14, color: c.inkDim, height: 1.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                AppButton(
                  label: 'Go back',
                  kind: ButtonKind.outline,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  WorkoutSlot? get _next =>
      _index + 1 < _sequence.length ? _sequence[_index + 1] : null;

  Widget _buildExerciseView() {
    final e = _sequence[_index];
    return ExerciseView(
      exercise: e,
      next: _next,
      exerciseNumber: exerciseNumberAt(_sequence, _index),
      exerciseCount: exerciseCountOf(_sequence),
      setNumber: nextSetNumber(_logged, e.name),
      setCount: setCountOf(_sequence, e.name),
      elapsed: _fmtElapsed(),
      reps: _actualReps,
      weight: _actualWeight,
      onClose: _handleBackPressed,
      onPickReps: () {
        // A touch from before the save gets past the AbsorbPointer.
        if (_isFinishing) return;
        openRepsPicker(
          context,
          _actualReps,
          (v) => setState(() => _actualReps = v),
        );
      },
      onPickWeight: () {
        if (_isFinishing) return;
        openWeightPicker(
          context,
          _actualWeight,
          (v) => setState(() => _actualWeight = v),
        );
      },
      onFinishSet: _finishSet,
      onSkipSet: _skipSet,
    );
  }

  Widget _buildRestView() {
    final next = _next;
    return RestView(
      next: next,
      nextSetNumber: next == null ? 1 : nextSetNumber(_logged, next.name),
      secondsRemaining: _restSecondsRemaining,
      totalSeconds: _restTotal,
      elapsed: _fmtElapsed(),
      isPaused: _isPaused,
      onClose: _handleBackPressed,
      onTogglePause: _togglePause,
      onAddTime: _addRestTime,
      onSubtractTime: _subtractRestTime,
      onSkip: _skipRest,
    );
  }

  Widget _buildHoldView() {
    return HoldView(
      exercise: _sequence[_index],
      secondsRemaining: _holdSecondsRemaining,
      totalSeconds: _holdTotal,
      elapsed: _fmtElapsed(),
      isPaused: _isPaused,
      onClose: _handleBackPressed,
      onTogglePause: _toggleHoldPause,
      onSkip: _skipSet,
    );
  }
}
