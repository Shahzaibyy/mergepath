import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

enum Sfx { tap, move, merge, spawn, invalid, win, lose, hint, undo }

/// Sound effects and music behind an interface that respects Settings.
abstract interface class AudioService {
  bool get sfxEnabled;
  set sfxEnabled(bool value);
  bool get musicEnabled;
  Future<void> setMusicEnabled(bool value);
  Future<void> preload();
  void play(Sfx sfx);
  Future<void> pauseMusic();
  Future<void> resumeMusic();
  Future<void> dispose();
}

/// Plays bundled files from `assets/audio/` with flame_audio. Every call is
/// guarded: if a file is missing or the platform has no audio, the game
/// keeps running silently.
class FlameAudioService implements AudioService {
  FlameAudioService({this.sfxEnabled = true, this._musicEnabled = true});

  static const _music = 'music_loop.wav';
  static String _file(Sfx s) => 'sfx_${s.name}.wav';

  @override
  bool sfxEnabled;
  bool _musicEnabled;
  bool _available = true;
  bool _bgmInitialised = false;

  @override
  bool get musicEnabled => _musicEnabled;

  @override
  Future<void> preload() async {
    try {
      await FlameAudio.audioCache.loadAll([
        for (final s in Sfx.values) _file(s),
        _music,
      ]);
    } on Object catch (e) {
      _available = false;
      debugPrint('Audio disabled, assets not found: $e');
    }
  }

  @override
  void play(Sfx sfx) {
    if (!sfxEnabled || !_available) return;
    unawaited(
      FlameAudio.play(_file(sfx), volume: 0.7).then<void>(
        (_) {},
        onError: (Object e) => debugPrint('sfx ${sfx.name} failed: $e'),
      ),
    );
  }

  @override
  Future<void> setMusicEnabled(bool value) async {
    _musicEnabled = value;
    if (value) {
      await resumeMusic();
    } else {
      await pauseMusic();
    }
  }

  @override
  Future<void> resumeMusic() async {
    if (!_musicEnabled || !_available) return;
    try {
      if (!_bgmInitialised) {
        await FlameAudio.bgm.initialize();
        _bgmInitialised = true;
      }
      if (FlameAudio.bgm.isPlaying) return;
      await FlameAudio.bgm.play(_music, volume: 0.35);
    } on Object catch (e) {
      debugPrint('music failed: $e');
    }
  }

  @override
  Future<void> pauseMusic() async {
    try {
      if (_bgmInitialised) await FlameAudio.bgm.stop();
    } on Object catch (_) {}
  }

  @override
  Future<void> dispose() async {
    await pauseMusic();
    if (_bgmInitialised) await FlameAudio.bgm.dispose();
  }
}

/// Silent implementation for tests.
class SilentAudioService implements AudioService {
  @override
  bool sfxEnabled = false;
  @override
  bool musicEnabled = false;
  final List<Sfx> played = [];

  @override
  Future<void> preload() async {}
  @override
  void play(Sfx sfx) => played.add(sfx);
  @override
  Future<void> setMusicEnabled(bool value) async => musicEnabled = value;
  @override
  Future<void> pauseMusic() async {}
  @override
  Future<void> resumeMusic() async {}
  @override
  Future<void> dispose() async {}
}
