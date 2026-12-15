import 'dart:async';
import 'dart:math' as math;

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
///
/// Sound effects go through one small [AudioPool] per effect. The old
/// `FlameAudio.play` created a brand-new native player for every sound and
/// never disposed it, so long Medium/Hard levels (300-400 moves) ran the
/// device out of media players and crashed the app.
class FlameAudioService implements AudioService {
  FlameAudioService({this.sfxEnabled = true, this._musicEnabled = true});

  static const _music = 'music_loop.wav';
  static String _file(Sfx s) => 'sfx_${s.name}.wav';

  /// At most this many copies of one effect play at the same time.
  static const _maxVoices = 3;

  @override
  bool sfxEnabled;
  bool _musicEnabled;
  bool _available = true;
  bool _bgmInitialised = false;
  final Map<Sfx, AudioPool> _pools = {};
  final Map<Sfx, int> _voices = {};
  Future<void>? _preloading;

  @override
  bool get musicEnabled => _musicEnabled;

  @override
  Future<void> preload() => _preloading ??= _preload();

  Future<void> _preload() async {
    try {
      await FlameAudio.audioCache.loadAll([
        for (final s in Sfx.values) _file(s),
        _music,
      ]);
      for (final s in Sfx.values) {
        _pools[s] = await FlameAudio.createPool(
          _file(s),
          maxPlayers: _maxVoices,
        );
      }
    } on Object catch (e) {
      _available = false;
      debugPrint('Audio disabled, assets not found: $e');
    }
  }

  @override
  void play(Sfx sfx) {
    if (!sfxEnabled || !_available) return;
    final pool = _pools[sfx];
    if (pool == null) return;
    final voices = _voices[sfx] ?? 0;
    if (voices >= _maxVoices) return; // already loud enough
    _voices[sfx] = voices + 1;
    unawaited(
      pool
          .start(volume: 0.7)
          .then<void>(
            (_) {},
            onError: (Object e) => debugPrint('sfx ${sfx.name} failed: $e'),
          )
          // Free the voice slot after a short effect length.
          .whenComplete(
            () => Future<void>.delayed(
              const Duration(milliseconds: 250),
              () => _voices[sfx] = math.max(0, (_voices[sfx] ?? 1) - 1),
            ),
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
    for (final p in _pools.values) {
      await p.dispose();
    }
    _pools.clear();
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
