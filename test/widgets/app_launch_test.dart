import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness_planner/main.dart';

import '../support/app_fakes.dart';
import '../support/fixtures.dart';

void main() {
  late AppFakes fakes;

  setUp(() {
    SharedPreferences.setMockInitialValues({'active_mesocycle_id': 'm1'});
    fakes = AppFakes()..mesocycles.store['m1'] = buildMesocycle(id: 'm1');
  });

  testWidgets('a launch without new runs extends the reminders', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: fakes.container(),
        child: const FitnessPlannerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(fakes.notifications.reschedules.map((r) => r.mesoId), ['m1']);
  });
}
