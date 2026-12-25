import 'dart:async';
import 'dart:math' as math;

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Spoken callouts. A cue is a file prefix: `vo_smart` plays a random take
/// of `assets/voice/vo_smart_NN.ogg`. Lines and their moments are listed
/// in docs/voice/voice_lines.csv (tool/voice/make_voices.py renders them).
abstract interface class VoiceService {
  Future<void> init();

  /// Plays a random take of [cue]. A newer line cuts off an older one, so
  /// what is heard always matches what just happened.
  void say(String cue);
  bool has(String cue);
  set enabled(bool value);
  void stop();
}

class NoopVoiceService implements VoiceService {
  NoopVoiceService();

  /// Cues asked for, newest last (tests read this).
  final List<String> said = [];

  @override
  Future<void> init() async {}
  @override
  void say(String cue) => said.add(cue);
  @override
  bool has(String cue) => true;
  @override
  set enabled(bool value) {}
  @override
  void stop() {}
}

class AssetVoiceService implements VoiceService {
  AssetVoiceService({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final Map<String, List<String>> _takes = {};
  final Map<String, String> _lastTake = {};
  final math.Random _rng = math.Random();
  AudioPlayer? _player;
  bool _enabled = true;

  static final _take = RegExp(r'^assets/voice/(vo_[a-z0-9_]+)_(\d\d)\.ogg$');

  @override
  Future<void> init() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(_bundle);
      for (final path in manifest.listAssets()) {
        final m = _take.firstMatch(path);
        if (m == null) continue;
        _takes.putIfAbsent(m.group(1)!, () => []).add(path);
      }
      final p = AudioPlayer(playerId: 'voice');
      // Mix with the music and effects instead of taking audio focus.
      await p.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
            .build(),
      );
      await p.setReleaseMode(ReleaseMode.stop);
      await p.setVolume(1);
      _player = p;
    } on Object catch (e) {
      debugPrint('Voice disabled: $e');
    }
  }

  @override
  bool has(String cue) => _takes.containsKey(cue);

  @override
  set enabled(bool value) {
    _enabled = value;
    if (!value) stop();
  }

  @override
  void stop() => _player?.stop().catchError((Object _) {});

  @override
  void say(String cue) {
    final p = _player;
    if (!_enabled || p == null) return;
    final takes = _takes[cue];
    if (takes == null || takes.isEmpty) return;
    var pick = takes[_rng.nextInt(takes.length)];
    if (takes.length > 1 && pick == _lastTake[cue]) {
      pick = takes[(takes.indexOf(pick) + 1) % takes.length];
    }
    _lastTake[cue] = pick;
    if (kDebugMode) debugPrint('voice: $pick');
    unawaited(
      p
          .stop()
          .then((_) => p.play(AssetSource(pick.substring('assets/'.length))))
          .catchError((Object e) => debugPrint('voice failed: $e')),
    );
  }
}
