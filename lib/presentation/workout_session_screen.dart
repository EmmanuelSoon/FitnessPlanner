import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:fitness_planner/domain/models/exercise.dart';
import 'package:fitness_planner/domain/models/workout.dart';
import 'package:fitness_planner/domain/models/workout_session.dart';
import 'package:fitness_planner/domain/models/logged_set.dart';
import 'package:fitness_planner/providers/session_providers.dart';
import 'package:fitness_planner/presentation/widgets/app_widgets.dart';
import 'package:fitness_planner/presentation/widgets/number_picker_sheet.dart';
import 'package:fitness_planner/presentation/workout_complete_screen.dart';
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
  late final List<Exercise> _sequence;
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
  AudioPlayer? _audioPlayer;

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
    _audioPlayer = AudioPlayer();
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
    _audioPlayer?.dispose();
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
  Future<void> _playBeep() async {
    try {
      await _audioPlayer?.stop();
      await _audioPlayer?.play(AssetSource('sounds/beep.wav'));
    } catch (_) {}
  }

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
    final choice = await _showExitDialog();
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

  Future<String?> _showExitDialog() async {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final isFinished = _unsavedSession != null;
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(kRadius + 8)),
        ),
        padding: EdgeInsets.fromLTRB(
            22, 20, 22, 28 + MediaQuery.of(context).padding.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: c.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Exit workout?',
                style: displayStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                    color: c.ink,
                    letterSpacing: -0.3)),
            const SizedBox(height: 10),
            Text(
                isFinished
                    ? 'Save your finished workout to history?'
                    : 'Save your partial progress to history?',
                style: bodyStyle(
                    fontSize: 14, color: c.inkDim, height: 1.5)),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                    child: AppButton(
                        label: 'Discard',
                        kind: ButtonKind.outline,
                        onPressed: () =>
                            Navigator.pop(ctx, 'discard'))),
                const SizedBox(width: 10),
                Expanded(
                    child: AppButton(
                        label: isFinished ? 'Save workout' : 'Save progress',
                        onPressed: () =>
                            Navigator.pop(ctx, 'save'))),
              ],
            ),
          ],
        ),
      ),
    );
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
    if (_isCountingDown) return _buildCountdownView();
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

  // ─── Countdown view (Item 2.3) ────────────────────────────────────────
  Widget _buildCountdownView() {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'GET READY',
                style: bodyStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.inkMute,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                '$_countdownSeconds',
                style: monoStyle(
                  fontSize: 112,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                widget.workout.name,
                style: displayStyle(
                  fontSize: 20,
                  color: c.inkDim,
                  letterSpacing: -0.3,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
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

  // ─── Active exercise view ─────────────────────────────────────────────
  Widget _buildExerciseView() {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final e = _sequence[_index];
    final nextEx =
        _index + 1 < _sequence.length ? _sequence[_index + 1] : null;

    final completedSetsSoFar = _logged
        .where((l) => l.exerciseName == e.name)
        .length;
    final totalSetsForExercise =
        _sequence.where((s) => s.name == e.name).length;
    final currentSetIndex = completedSetsSoFar;

    // Build the ordered list of unique exercise names as they first appear in
    // the sequence.  This gives the correct 1-based display number even during
    // superset interleaving (where exercises alternate before any one of them
    // finishes all its sets).
    final orderedUniqueExercises = <String>[];
    for (final slot in _sequence) {
      if (!orderedUniqueExercises.contains(slot.name)) {
        orderedUniqueExercises.add(slot.name);
      }
    }
    final currentExerciseNumber =
        orderedUniqueExercises.indexOf(e.name) + 1;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header: close button only (timer moved below progress bar)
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
            // Progress info
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'EXERCISE $currentExerciseNumber / $_totalExercises',
                        style: bodyStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.inkDim,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        'Set ${currentSetIndex + 1} / $totalSetsForExercise',
                        style: bodyStyle(fontSize: 12, color: c.inkDim),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: List.generate(totalSetsForExercise, (i) {
                      final done = i < currentSetIndex;
                      final active = i == currentSetIndex;
                      return Expanded(
                        child: Container(
                          margin: EdgeInsets.only(
                              right: i < totalSetsForExercise - 1 ? 3 : 0),
                          height: 3,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            color: done
                                ? c.accent
                                : active
                                    ? c.ink
                                    : c.hairline,
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Item 1.3 — centred elapsed timer below progress bar
            Text(
              _fmtElapsed(),
              style: monoStyle(fontSize: 28, color: c.inkDim),
            ),
            const SizedBox(height: 2),
            // Hero content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 22, vertical: 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Superset badge (shown when this exercise is part of a superset run)
                    if (_currentExerciseIsInSuperset)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: c.accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'SUPERSET',
                            style: bodyStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: c.accent,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ),
                    // Exercise name
                    Text(
                      e.name,
                      style: displayStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        letterSpacing: -0.6,
                        height: 1.05,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    // Hero numbers — Item 1.2: hide weight when 0
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _BigNumber(
                          value: '$_actualReps',
                          label: 'reps',
                          onTap: () {
                            // A touch from before the save gets past the
                            // AbsorbPointer.
                            if (_isFinishing) return;
                            openRepsPicker(
                              context,
                              _actualReps,
                              (v) => setState(() => _actualReps = v),
                            );
                          },
                        ),
                        if (e.weight > 0) ...[
                          Container(
                            width: 1,
                            height: 64,
                            color: c.hairline,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 28),
                          ),
                          _BigNumber(
                            value: fmtWeight(_actualWeight),
                            label: 'weight',
                            unit: 'kg',
                            onTap: () {
                              if (_isFinishing) return;
                              openWeightPicker(
                                context,
                                _actualWeight,
                                (v) => setState(() => _actualWeight = v),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 28),
                    if (nextEx != null)
                      _sequence[_index].restTime == Duration.zero
                          // Intra-superset: instant transition to next exercise
                          ? Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.center,
                              children: [
                                Icon(Icons.link_rounded,
                                    size: 12, color: c.accent),
                                const SizedBox(width: 6),
                                Text(
                                  'SUPERSET',
                                  style: bodyStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: c.accent,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(Icons.arrow_forward_rounded,
                                    size: 12, color: c.inkMute),
                                const SizedBox(width: 4),
                                Text(
                                  nextEx.name,
                                  style: bodyStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: c.inkMute,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            )
                          // Normal next-exercise hint
                          : Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.center,
                              children: [
                                Icon(Icons.chevron_right_rounded,
                                    size: 12, color: c.inkMute),
                                const SizedBox(width: 4),
                                Text(
                                  'Next: ${nextEx.name}',
                                  style: bodyStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: c.inkMute,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                  ],
                ),
              ),
            ),
            // CTA + skip
            Padding(
              padding: EdgeInsets.fromLTRB(
                  18, 0, 18, 16 + MediaQuery.of(context).padding.bottom),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _finishSet,
                    child: Container(
                      width: double.infinity,
                      height: 64,
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius:
                            BorderRadius.circular(kRadius + 6),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_rounded,
                              size: 22, color: c.accentInk),
                          const SizedBox(width: 10),
                          Text(
                            'Set complete',
                            style: bodyStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: c.accentInk,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: 'Skip set',
                    kind: ButtonKind.ghost,
                    onPressed: _skipSet,
                    full: true,
                    small: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  int get _totalExercises =>
      _sequence.map((e) => e.name).toSet().length;

  /// True when the current exercise is part of a superset run — either we just
  /// came from an intra-superset instant transition, or we're about to do one.
  bool get _currentExerciseIsInSuperset {
    if (_index >= _sequence.length) return false;
    final comingFromIntra =
        _index > 0 && _sequence[_index - 1].restTime == Duration.zero;
    final goingToIntra = _index < _sequence.length - 1 &&
        _sequence[_index].restTime == Duration.zero;
    return comingFromIntra || goingToIntra;
  }

  // ─── Rest timer view ──────────────────────────────────────────────────
  Widget _buildRestView() {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final nextEx =
        _index + 1 < _sequence.length ? _sequence[_index + 1] : null;
    final progress = _restTotal > 0
        ? (1.0 - _restSecondsRemaining / _restTotal).clamp(0.0, 1.0)
        : 1.0;

    String fmtSec(int s) {
      final m = s ~/ 60, r = s % 60;
      return '$m:${r.toString().padLeft(2, '0')}';
    }

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              child: Row(
                children: [
                  AppIconButton(
                    icon: Icons.close_rounded,
                    onPressed: _handleBackPressed,
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: _togglePause,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        _isPaused ? 'RESUME' : 'RESTING',
                        style: bodyStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.inkDim,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Item 1.3 — centred elapsed timer (rest view)
            Text(
              _fmtElapsed(),
              style: monoStyle(fontSize: 28, color: c.inkDim),
            ),
            const SizedBox(height: 12),
            // Item 1.5 — next set info, near the top
            if (nextEx != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  children: [
                    Text(
                      'SET ${_loggedSetsFor(nextEx.name) + 1}',
                      style: bodyStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: c.inkMute,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      nextEx.name,
                      style: displayStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        letterSpacing: -0.5,
                        height: 1.1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      nextEx.timedDuration != null
                          ? (nextEx.weight > 0
                              ? '${nextEx.timedDuration!.inSeconds}s · ${fmtWeight(nextEx.weight)}kg'
                              : '${nextEx.timedDuration!.inSeconds}s hold')
                          : (nextEx.weight > 0
                              ? '${nextEx.reps} × ${fmtWeight(nextEx.weight)}kg'
                              : '${nextEx.reps} reps'),
                      style: bodyStyle(
                        fontSize: 15,
                        color: c.inkDim,
                        letterSpacing: 0.1,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Divider(color: c.hairline, thickness: 1),
                  ],
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Circular timer — constrained to 260×260
                    SizedBox(
                      width: 260,
                      height: 260,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: const Size(260, 260),
                            painter: _RingPainter(
                              progress: progress,
                              trackColor: c.hairline,
                              progressColor: c.accent,
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                fmtSec(_restSecondsRemaining),
                                style: displayStyle(
                                  fontSize: 72,
                                  fontWeight: FontWeight.w400,
                                  color: c.ink,
                                  letterSpacing: -3,
                                  height: 1.0,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'of ${_restTotal}s rest',
                                style: bodyStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: c.inkMute,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Item 1.1 — −15s | +15s under the ring
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 120,
                          child: AppButton(
                            label: '15s',
                            kind: ButtonKind.outline,
                            icon: Icons.remove_rounded,
                            onPressed: () => _subtractRestTime(15),
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 120,
                          child: AppButton(
                            label: '15s',
                            kind: ButtonKind.outline,
                            icon: Icons.add_rounded,
                            onPressed: () => _addRestTime(15),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Skip rest — full-width at the bottom
            Padding(
              padding: EdgeInsets.fromLTRB(
                  18, 0, 18, 16 + MediaQuery.of(context).padding.bottom),
              child: AppButton(
                label: 'Skip rest',
                icon: Icons.skip_next_rounded,
                full: true,
                onPressed: _skipRest,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Hold-timer view ──────────────────────────────────────────────────
  Widget _buildHoldView() {
    final theme = AppThemeData.of(context);
    final c = theme.c;
    final e = _sequence[_index];
    final progress = _holdTotal > 0
        ? (1.0 - _holdSecondsRemaining / _holdTotal).clamp(0.0, 1.0)
        : 1.0;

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
                  const Spacer(),
                  GestureDetector(
                    onTap: _toggleHoldPause,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                        _isPaused ? 'RESUME' : 'HOLDING',
                        style: bodyStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.inkDim,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              _fmtElapsed(),
              style: monoStyle(fontSize: 28, color: c.inkDim),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    height: 260,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(260, 260),
                          painter: _RingPainter(
                            progress: progress,
                            trackColor: c.hairline,
                            progressColor: c.accent,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$_holdSecondsRemaining',
                              style: displayStyle(
                                fontSize: 72,
                                fontWeight: FontWeight.w400,
                                color: c.ink,
                                letterSpacing: -3,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'of ${_holdTotal}s',
                              style: bodyStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: c.inkMute,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      e.name,
                      style: displayStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w500,
                        color: c.ink,
                        letterSpacing: -0.5,
                        height: 1.1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (e.weight > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${fmtWeight(e.weight)}kg',
                      style: bodyStyle(
                        fontSize: 15,
                        color: c.inkDim,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  18, 0, 18, 16 + MediaQuery.of(context).padding.bottom),
              child: AppButton(
                label: 'Skip',
                kind: ButtonKind.ghost,
                icon: Icons.skip_next_rounded,
                full: true,
                small: true,
                onPressed: _skipSet,
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _loggedSetsFor(String name) =>
      _logged.where((l) => l.exerciseName == name).length;
}

// ─── Big tappable number widget ───────────────────────────────────────
// Tapping opens a scroll-wheel picker rather than the keyboard.
class _BigNumber extends StatelessWidget {
  final String value;
  final String label;
  final String? unit;
  final VoidCallback onTap;

  const _BigNumber({
    required this.value,
    required this.label,
    this.unit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = AppThemeData.of(context);
    final c = theme.c;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 90),
                child: Text(
                  value,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  style: displayStyle(
                    fontSize: 84,
                    fontWeight: FontWeight.w400,
                    color: c.ink,
                    letterSpacing: -3,
                    height: 0.9,
                  ),
                ),
              ),
              if (unit != null)
                Text(
                  unit!,
                  style: bodyStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w400,
                    color: c.inkDim,
                    letterSpacing: 0,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label.toUpperCase(),
                style: bodyStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: c.inkMute,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(width: 3),
              Icon(Icons.unfold_more_rounded, size: 12, color: c.inkMute),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Circular ring painter ─────────────────────────────────────────────
class _RingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;

  const _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    const strokeWidth = 3.0;

    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius, trackPaint);

    final progressPaint = Paint()
      ..color = progressColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.trackColor != trackColor ||
      old.progressColor != progressColor;
}
