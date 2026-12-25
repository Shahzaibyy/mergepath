import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/audio_service.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/services/voice_service.dart';
import '../../../core/theme/game_theme_config.dart';
import '../../../core/theme/theme_registry.dart';
import '../data/settings_repository.dart';

/// Owns user settings and pushes toggles into the audio and haptic services,
/// so the rest of the app never needs to check them.
class SettingsCubit extends Cubit<AppSettings> {
  SettingsCubit({
    required this.repository,
    required this.audio,
    required this.haptics,
    VoiceService? voice,
  }) : voice = voice ?? NoopVoiceService(),
       super(repository.load()) {
    _apply(state);
  }

  final SettingsRepository repository;
  final AudioService audio;
  final HapticsService haptics;
  final VoiceService voice;

  GameThemeConfig get theme => ThemeRegistry.byId(state.themeId);

  void _apply(AppSettings s) {
    audio.sfxEnabled = s.soundEffects;
    haptics.enabled = s.haptics;
    voice.enabled = s.voice;
  }

  Future<void> _update(AppSettings next) async {
    _apply(next);
    if (next.music != state.music) await audio.setMusicEnabled(next.music);
    emit(next);
    await repository.save(next);
  }

  Future<void> setSoundEffects(bool v) =>
      _update(state.copyWith(soundEffects: v));
  Future<void> setVoice(bool v) => _update(state.copyWith(voice: v));
  Future<void> setMusic(bool v) => _update(state.copyWith(music: v));
  Future<void> setHaptics(bool v) => _update(state.copyWith(haptics: v));
  Future<void> selectTheme(String id) => _update(state.copyWith(themeId: id));
  Future<void> markTutorialSeen() =>
      _update(state.copyWith(seenTutorial: true));
  Future<void> markQuickMergeTipSeen() =>
      _update(state.copyWith(seenQuickMergeTip: true));

  Future<void> markTipSeen(String tip) =>
      _update(state.copyWith(seenTips: {...state.seenTips, tip}));
}
