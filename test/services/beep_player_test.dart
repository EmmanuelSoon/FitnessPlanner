import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:fitness_planner/services/beep_player.dart';

class MockAudioPlayer extends Mock implements AudioPlayer {}

void main() {
  late MockAudioPlayer player;
  late BeepPlayer beep;

  setUpAll(() => registerFallbackValue(AssetSource('')));

  setUp(() {
    player = MockAudioPlayer();
    beep = BeepPlayer(player);
    when(() => player.stop()).thenAnswer((_) async {});
    when(() => player.play(any(), ctx: any(named: 'ctx'))).thenAnswer((_) async {});
  });

  test('lowers other audio for a moment instead of stopping it', () async {
    await beep.play();

    final context =
        verify(() => player.play(any(), ctx: captureAny(named: 'ctx'))).captured.single as AudioContext;
    expect(context.android.audioFocus, AndroidAudioFocus.gainTransientMayDuck);
  });

  test('a beep that cannot be played is ignored', () async {
    when(() => player.play(any(), ctx: any(named: 'ctx'))).thenThrow(Exception('no audio'));

    await expectLater(beep.play(), completes);
  });
}
