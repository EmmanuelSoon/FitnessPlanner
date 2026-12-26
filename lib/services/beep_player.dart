import 'package:audioplayers/audioplayers.dart';

/// Plays the countdown beep. While it plays, Android lowers other apps' audio
/// (e.g. music) and then restores it. By default, the player would stop it.
class BeepPlayer {
  BeepPlayer([AudioPlayer? player]) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  static final _context = AudioContext(
    android: const AudioContextAndroid(
      audioFocus: AndroidAudioFocus.gainTransientMayDuck,
    ),
  );

  /// A beep that can't be played is ignored: it mustn't stop a workout.
  Future<void> play() async {
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/beep.wav'), ctx: _context);
    } catch (_) {}
  }

  Future<void> dispose() => _player.dispose();
}
