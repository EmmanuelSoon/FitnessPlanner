import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:mocktail/mocktail.dart';

import 'package:fitness_planner/services/health_service.dart';

class MockHealth extends Mock implements Health {}

class MockPoint extends Mock implements HealthDataPoint {}

void main() {
  late MockHealth health;
  late HealthService service;

  setUpAll(() => registerFallbackValue(DateTime(2026)));

  void answerRequest(bool granted) => when(() => health.requestAuthorization(
        any(),
        permissions: any(named: 'permissions'),
      )).thenAnswer((_) async => granted);

  // Only workouts; the supporting metrics are always empty.
  void answerRead(Future<List<HealthDataPoint>> Function() read) =>
      when(() => health.getHealthDataFromTypes(
            types: any(named: 'types'),
            startTime: any(named: 'startTime'),
            endTime: any(named: 'endTime'),
          )).thenAnswer((call) async =>
          (call.namedArguments[#types] as List).contains(HealthDataType.WORKOUT)
              ? read()
              : []);

  setUp(() {
    health = MockHealth();
    service = HealthService.withHealth(health);
    when(() => health.configure()).thenAnswer((_) async {});
    answerRead(() async => []);
    answerRequest(true);
  });

  List<HealthDataType> requestedTypes() => verify(() => health.requestAuthorization(
        captureAny(),
        permissions: any(named: 'permissions'),
      )).captured.single as List<HealthDataType>;

  test('asks only for types that Health Connect has', () async {
    await service.fetchRuns(since: DateTime(2026));

    expect(requestedTypes().where((t) => !dataTypeKeysAndroid.contains(t)), isEmpty);
  });

  test("asks for the types behind a run's distance and calories", () async {
    await service.fetchRuns(since: DateTime(2026));

    expect(requestedTypes(),
        containsAll([HealthDataType.DISTANCE_DELTA, HealthDataType.TOTAL_CALORIES_BURNED]));
  });

  group('when the request gives no access', () {
    final saysSo = throwsA(isA<HealthServiceException>()
        .having((e) => e.message, 'message', contains('Allow access in Health Connect')));

    setUp(() => answerRequest(false));

    test('says so when there is nothing to read', () async {
      await expectLater(service.fetchRuns(since: DateTime(2026)), saysSo);
    });

    test('says so when reading fails', () async {
      answerRead(() async => throw Exception('SecurityException'));

      await expectLater(service.fetchRuns(since: DateTime(2026)), saysSo);
    });

    test('still reads what earlier access allows', () async {
      final point = MockPoint();
      when(() => point.value).thenReturn(
          WorkoutHealthValue(workoutActivityType: HealthWorkoutActivityType.RUNNING));
      when(() => point.dateFrom).thenReturn(DateTime(2026, 1, 5, 7));
      when(() => point.dateTo).thenReturn(DateTime(2026, 1, 5, 8));
      when(() => point.uuid).thenReturn('u1');
      answerRead(() async => [point]);

      final runs = await service.fetchRuns(since: DateTime(2026));

      expect(runs.map((r) => r.id), ['hc_u1']);
    });
  });

  test('does not ask when told not to', () async {
    await service.fetchRuns(since: DateTime(2026), requestPermission: false);

    verifyNever(() => health.requestAuthorization(any(), permissions: any(named: 'permissions')));
  });
}
