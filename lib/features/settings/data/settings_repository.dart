import '../../../core/persistence/key_value_store.dart';

class AppSettings {
  const AppSettings({
    this.soundEffects = true,
    this.music = true,
    this.haptics = true,
    this.themeId = 'pastel_gummy',
    this.seenTutorial = false,
  });

  final bool soundEffects;
  final bool music;
  final bool haptics;
  final String themeId;
  final bool seenTutorial;

  AppSettings copyWith({
    bool? soundEffects,
    bool? music,
    bool? haptics,
    String? themeId,
    bool? seenTutorial,
  }) => AppSettings(
    soundEffects: soundEffects ?? this.soundEffects,
    music: music ?? this.music,
    haptics: haptics ?? this.haptics,
    themeId: themeId ?? this.themeId,
    seenTutorial: seenTutorial ?? this.seenTutorial,
  );

  Map<String, dynamic> toJson() => {
    'sfx': soundEffects,
    'music': music,
    'haptics': haptics,
    'theme': themeId,
    'tutorial': seenTutorial,
  };

  static AppSettings fromJson(Map<String, dynamic>? j) => j == null
      ? const AppSettings()
      : AppSettings(
          soundEffects: j['sfx'] as bool? ?? true,
          music: j['music'] as bool? ?? true,
          haptics: j['haptics'] as bool? ?? true,
          themeId: j['theme'] as String? ?? 'pastel_gummy',
          seenTutorial: j['tutorial'] as bool? ?? false,
        );
}

class SettingsRepository {
  SettingsRepository(this._store);
  static const _key = 'settings.v1';
  final KeyValueStore _store;

  AppSettings load() => AppSettings.fromJson(_store.getJson(_key));
  Future<void> save(AppSettings s) => _store.setJson(_key, s.toJson());
}
