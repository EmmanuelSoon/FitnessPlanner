import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health/health.dart';
import '../domain/models/run_session.dart';

final healthServiceProvider = Provider<HealthService>((ref) {
  return HealthService.instance;
});

/// Wraps the Health Connect (Android) integration via the `health` package.
///
/// Only READ permissions are requested — this app never writes health data.
/// All failures are surfaced as [HealthServiceException] so callers can show
/// appropriate messages and fall back to manual entry.
class HealthServiceException implements Exception {
  final String message;
  const HealthServiceException(this.message);
  @override
  String toString() => message;
}

class HealthService {
  HealthService._(this._health);
  static final instance = HealthService._(Health());

  @visibleForTesting
  HealthService.withHealth(this._health);

  final Health _health;

  // Data types we need for a running workout. Health Connect must have every
  // one: a single unknown type makes the plugin refuse the whole request
  // without asking. The last two are for a run's own distance and calories.
  static const _types = [
    HealthDataType.WORKOUT,
    HealthDataType.HEART_RATE,
    HealthDataType.STEPS,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.DISTANCE_DELTA,
    HealthDataType.TOTAL_CALORIES_BURNED,
  ];

  static final _permissions = [for (final _ in _types) HealthDataAccess.READ];

  bool _configured = false;

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  /// Requests READ permissions for run-related health data.
  /// Returns true if at least one permission was granted.
  Future<bool> requestAuthorization() async {
    await _ensureConfigured();
    try {
      return await _health.requestAuthorization(
        _types,
        permissions: _permissions,
      );
    } catch (e) {
      throw HealthServiceException('Could not request Health Connect permissions: $e');
    }
  }

  /// Checks whether Health Connect READ permissions are already granted
  /// without showing a permission prompt.
  Future<bool> hasPermissions() async {
    await _ensureConfigured();
    try {
      return await _health.hasPermissions(_types, permissions: _permissions) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Fetches RUNNING workouts recorded on Health Connect since [since].
  ///
  /// For each workout the method also reads heart rate, active calories, and
  /// steps within the same time window to populate the [RunSession] fields.
  ///
  /// Throws [HealthServiceException] when Health Connect is unavailable or
  /// the request fails — callers should catch and show a user-facing message.
  Future<List<RunSession>> fetchRuns({
    required DateTime since,
    bool requestPermission = true,
    bool Function(String runId)? skip,
  }) async {
    await _ensureConfigured();

    // hasPermissions() returns null (→ false) for READ-only on Android Health
    // Connect — the platform intentionally hides read-permission status for
    // privacy. Gating on it always re-triggers the consent flow. Instead, we
    // fire requestAuthorization() to surface the dialog when truly needed. It
    // also returns false when the user closes that dialog after giving access
    // earlier, so the data fetch below is the real access test.
    //
    // Pass [requestPermission] false when syncing on app resume: the consent
    // screen would itself resume the app and start another sync.
    var granted = true;
    if (requestPermission) {
      try {
        granted = await requestAuthorization();
      } catch (_) {}
    }
    const noAccess = HealthServiceException(
        'PlateUp can\'t read your runs. Allow access in Health Connect, then sync again.');

    final now = DateTime.now();

    // --- Fetch workouts ---
    List<HealthDataPoint> workoutPoints;
    try {
      workoutPoints = await _health.getHealthDataFromTypes(
        types: [HealthDataType.WORKOUT],
        startTime: since,
        endTime: now,
      );
    } catch (e) {
      if (!granted) throw noAccess;
      throw HealthServiceException('Failed to read workouts from Health Connect: $e');
    }
    if (!granted && workoutPoints.isEmpty) throw noAccess;

    // Filter to RUNNING (outdoor and treadmill) activity types only.
    final runningPoints = workoutPoints.where((p) {
      if (p.value is! WorkoutHealthValue) return false;
      final type = (p.value as WorkoutHealthValue).workoutActivityType;
      return type == HealthWorkoutActivityType.RUNNING ||
          type == HealthWorkoutActivityType.RUNNING_TREADMILL;
    }).where((p) => !(skip?.call(_runId(p)) ?? false)).toList();

    if (runningPoints.isEmpty) return [];

    // --- Map each running workout to a RunSession ---
    final sessions = <RunSession>[];

    for (final point in runningPoints) {
      final workoutValue = point.value as WorkoutHealthValue;
      final start = point.dateFrom;
      final end = point.dateTo;

      // --- Supporting metrics for this run only ---
      List<HealthDataPoint> hrPoints = [];
      List<HealthDataPoint> stepPoints = [];
      List<HealthDataPoint> caloriePoints = [];

      try {
        final results = await Future.wait([
          for (final type in const [
            HealthDataType.HEART_RATE,
            HealthDataType.STEPS,
            HealthDataType.ACTIVE_ENERGY_BURNED,
          ])
            _health.getHealthDataFromTypes(
              types: [type],
              startTime: start,
              endTime: end,
            ),
        ]);
        hrPoints = results[0];
        stepPoints = results[1];
        caloriePoints = results[2];
      } catch (_) {
        // Supporting metrics are best-effort; continue without them.
      }

      // Distance — prefer the workout-level value; fall back to zero.
      // WorkoutHealthValue.totalDistance is in metres on Android Health Connect.
      final distanceMeters =
          (workoutValue.totalDistance?.toDouble() ?? 0.0).abs();

      // Calories — prefer workout-level; fall back to summing active-energy points.
      double? cal = workoutValue.totalEnergyBurned?.toDouble();
      if (cal == null) {
        final inWindow = caloriePoints
            .where((p) => !p.dateFrom.isBefore(start) && !p.dateTo.isAfter(end));
        if (inWindow.isNotEmpty) {
          cal = inWindow.fold<double>(
            0.0,
            (sum, p) => sum + ((p.value as NumericHealthValue).numericValue.toDouble()),
          );
        }
      }

      // Avg heart rate — average of samples within the workout window.
      int? avgHr;
      final hrInWindow = hrPoints
          .where((p) => !p.dateFrom.isBefore(start) && !p.dateTo.isAfter(end))
          .toList();
      if (hrInWindow.isNotEmpty) {
        final sum = hrInWindow.fold<double>(
          0.0,
          (s, p) => s + ((p.value as NumericHealthValue).numericValue.toDouble()),
        );
        avgHr = (sum / hrInWindow.length).round();
      }

      // Cadence (steps per minute) — approximate from step count.
      int? cadence;
      final stepsInWindow = stepPoints
          .where((p) => !p.dateFrom.isBefore(start) && !p.dateTo.isAfter(end))
          .toList();
      if (stepsInWindow.isNotEmpty) {
        final totalSteps = stepsInWindow.fold<double>(
          0.0,
          (s, p) => s + ((p.value as NumericHealthValue).numericValue.toDouble()),
        );
        final durationMinutes = end.difference(start).inSeconds / 60.0;
        if (durationMinutes > 0) {
          cadence = (totalSteps / durationMinutes).round();
        }
      }

      sessions.add(RunSession(
        id: _runId(point),
        startedAt: start,
        endedAt: end,
        distanceMeters: distanceMeters,
        avgHeartRate: avgHr,
        calories: cal,
        cadenceSpm: cadence,
        runType: workoutValue.workoutActivityType ==
                HealthWorkoutActivityType.RUNNING_TREADMILL
            ? RunType.treadmill
            : RunType.other,
        source: RunSource.healthConnect,
        externalId: _externalId(point),
      ));
    }

    return sessions;
  }

  // Use the platform UUID for dedup; fall back to start+end timestamp.
  String _externalId(HealthDataPoint p) => p.uuid.isNotEmpty
      ? p.uuid
      : '${p.dateFrom.millisecondsSinceEpoch}_${p.dateTo.millisecondsSinceEpoch}';

  String _runId(HealthDataPoint p) => 'hc_${_externalId(p)}';
}
