import 'dart:ui';

import 'game_theme_config.dart';

/// All built-in skins. Add a new skin by adding a const here; nothing else
/// needs to change.
abstract final class ThemeRegistry {
  /// Mint background, candy-coloured glossy tiles (the mockups' default).
  static const pastelGummy = GameThemeConfig(
    id: 'pastel_gummy',
    name: 'Pastel Gummy',
    tagline: 'Squishy candy jelly tiles',
    isDark: false,
    backgroundTop: Color(0xFFF1FBF6),
    backgroundBottom: Color(0xFFE3F6EE),
    surface: Color(0xFFFFFFFF),
    boardColor: Color(0xFFFFFFFF),
    slotColor: Color(0xFFDDF5E8),
    textPrimary: Color(0xFF1E2A3A),
    textSecondary: Color(0xFF7A8797),
    success: Color(0xFF3CCB6E),
    info: Color(0xFF35A8F0),
    warning: Color(0xFFFF9F2E),
    danger: Color(0xFFFF6B81),
    tilePalette: [
      Color(0xFF4FB3F6), // 2
      Color(0xFF41C7F0), // 4
      Color(0xFF4CD07D), // 8
      Color(0xFFFFC93C), // 16
      Color(0xFFFF6B81), // 32
      Color(0xFFA77BF3), // 64
      Color(0xFF2EC4B6), // 128
      Color(0xFFFF8C42), // 256
      Color(0xFFEF476F), // 512
      Color(0xFF7B61FF), // 1024
      Color(0xFF06D6A0), // 2048
    ],
    tileTextColor: Color(0xFFFFFFFF),
    tileStyle: TileStyle.gummy,
    cornerRadius: 0.22,
    soundPack: SoundPack.pop,
  );

  static const frostedCrystal = GameThemeConfig(
    id: 'frosted_crystal',
    name: 'Frosted Crystal',
    tagline: 'Icy translucent glass',
    isDark: false,
    backgroundTop: Color(0xFFDDEBFF),
    backgroundBottom: Color(0xFFF3E8FF),
    surface: Color(0xCCFFFFFF),
    boardColor: Color(0x66FFFFFF),
    slotColor: Color(0x55FFFFFF),
    textPrimary: Color(0xFF26315A),
    textSecondary: Color(0xFF6C77A3),
    success: Color(0xFF4DD4C0),
    info: Color(0xFF6C9DFF),
    warning: Color(0xFFFFB86C),
    danger: Color(0xFFFF7EB6),
    tilePalette: [
      Color(0xB37FB2FF),
      Color(0xB399CCFF),
      Color(0xB36EE7D6),
      Color(0xB3C3A6FF),
      Color(0xB3FF9EC7),
      Color(0xB3A48CFF),
      Color(0xB35FD3F3),
      Color(0xB3FFC48C),
      Color(0xB3FF8FA3),
      Color(0xB38C7BFF),
      Color(0xB34FE3B5),
    ],
    tileTextColor: Color(0xFFFFFFFF),
    tileStyle: TileStyle.glass,
    cornerRadius: 0.2,
    soundPack: SoundPack.chime,
    unlockStars: 12,
  );

  static const woodenBlock = GameThemeConfig(
    id: 'wooden_block',
    name: 'Wooden Toy Block',
    tagline: 'Warm painted toy blocks',
    isDark: false,
    backgroundTop: Color(0xFFFBF1E1),
    backgroundBottom: Color(0xFFF0DCC0),
    surface: Color(0xFFFFF8EC),
    boardColor: Color(0xFFB98552),
    slotColor: Color(0xFF9C6B3E),
    textPrimary: Color(0xFF4A2E19),
    textSecondary: Color(0xFF8B6A4E),
    success: Color(0xFF6BA547),
    info: Color(0xFF4A90C2),
    warning: Color(0xFFE0922F),
    danger: Color(0xFFD1544A),
    tilePalette: [
      Color(0xFFE9C893),
      Color(0xFFE0B276),
      Color(0xFF7FB069),
      Color(0xFFE6AA3B),
      Color(0xFFD9674E),
      Color(0xFF8E6CB8),
      Color(0xFF4F9CC4),
      Color(0xFFC0563E),
      Color(0xFF3E8E7E),
      Color(0xFF8C4F2B),
      Color(0xFFB5832A),
    ],
    tileTextColor: Color(0xFF3C2412),
    tileStyle: TileStyle.wood,
    cornerRadius: 0.1,
    soundPack: SoundPack.knock,
    unlockStars: 24,
  );

  static const darkCasual = GameThemeConfig(
    id: 'dark_casual',
    name: 'Dark Casual',
    tagline: 'Neon glow for night play',
    isDark: true,
    backgroundTop: Color(0xFF151A2D),
    backgroundBottom: Color(0xFF0C0F1C),
    surface: Color(0xFF1F2540),
    boardColor: Color(0xFF1A1F36),
    slotColor: Color(0xFF262D4D),
    textPrimary: Color(0xFFF1F3FF),
    textSecondary: Color(0xFF9AA3C7),
    success: Color(0xFF2EE59D),
    info: Color(0xFF3DB2FF),
    warning: Color(0xFFFFB13D),
    danger: Color(0xFFFF4F79),
    tilePalette: [
      Color(0xFF3DB2FF),
      Color(0xFF00D1C1),
      Color(0xFF2EE59D),
      Color(0xFFFFD23D),
      Color(0xFFFF4F79),
      Color(0xFFB36BFF),
      Color(0xFF4F7BFF),
      Color(0xFFFF8A3D),
      Color(0xFFFF3DB8),
      Color(0xFF7CFF3D),
      Color(0xFFFFFFFF),
    ],
    tileTextColor: Color(0xFF0C0F1C),
    tileStyle: TileStyle.flatGlow,
    cornerRadius: 0.18,
    soundPack: SoundPack.synth,
  );

  static const cozyCelShaded = GameThemeConfig(
    id: 'cozy_cel',
    name: 'Cozy Cel-Shaded',
    tagline: 'Storybook outlines and warm light',
    isDark: false,
    backgroundTop: Color(0xFFFFF0E0),
    backgroundBottom: Color(0xFFFFE1D2),
    surface: Color(0xFFFFFAF3),
    boardColor: Color(0xFFFFE9D6),
    slotColor: Color(0xFFF6D3BC),
    textPrimary: Color(0xFF3A2A3F),
    textSecondary: Color(0xFF8C6F80),
    success: Color(0xFF7CC576),
    info: Color(0xFF6FA8DC),
    warning: Color(0xFFF4A259),
    danger: Color(0xFFE76F6F),
    tilePalette: [
      Color(0xFF8EC5E8),
      Color(0xFF9AD6C8),
      Color(0xFFA8D88A),
      Color(0xFFF6D365),
      Color(0xFFF49B8B),
      Color(0xFFC3A0E0),
      Color(0xFF7FB8B0),
      Color(0xFFF4A259),
      Color(0xFFE76F6F),
      Color(0xFF9F86C0),
      Color(0xFF5FAD8A),
    ],
    tileTextColor: Color(0xFF3A2A3F),
    tileStyle: TileStyle.celShaded,
    cornerRadius: 0.24,
    soundPack: SoundPack.soft,
    outlineColor: Color(0xFF3A2A3F),
    unlockStars: 36,
  );

  /// Premium: fire-red dragon scales with gold rims on a night sky.
  static const emberDragon = GameThemeConfig(
    id: 'ember_dragon',
    name: 'Ember Dragon',
    tagline: 'Fire scales, golden rims',
    isDark: true,
    backgroundTop: Color(0xFF2A0F17),
    backgroundBottom: Color(0xFF12070C),
    surface: Color(0xFF3A1621),
    boardColor: Color(0xFF240C13),
    slotColor: Color(0xFF3D1A24),
    textPrimary: Color(0xFFFFF1DC),
    textSecondary: Color(0xFFD7A99A),
    success: Color(0xFF39C989),
    info: Color(0xFF5AA9F0),
    warning: Color(0xFFFFA62B),
    danger: Color(0xFFFF4D5E),
    tilePalette: [
      Color(0xFF8C2F39), // 2
      Color(0xFFB23A3A),
      Color(0xFFD9502F),
      Color(0xFFE8772E),
      Color(0xFFF2A23A),
      Color(0xFFC2185B),
      Color(0xFF8E24AA),
      Color(0xFF5E35B1),
      Color(0xFF1E88E5),
      Color(0xFF00897B),
      Color(0xFFFFC400),
    ],
    tileTextColor: Color(0xFFFFFFFF),
    tileStyle: TileStyle.dragon,
    cornerRadius: 0.2,
    soundPack: SoundPack.synth,
    coinPrice: 3000,
  );

  /// Premium: jade dragon scales, cheaper first goal.
  static const jadeDragon = GameThemeConfig(
    id: 'jade_dragon',
    name: 'Jade Dragon',
    tagline: 'Emerald scales from the misty peaks',
    isDark: true,
    backgroundTop: Color(0xFF0F2A22),
    backgroundBottom: Color(0xFF07140F),
    surface: Color(0xFF173A2F),
    boardColor: Color(0xFF0C2119),
    slotColor: Color(0xFF1A3A2E),
    textPrimary: Color(0xFFEFFFF6),
    textSecondary: Color(0xFF9FCBB5),
    success: Color(0xFF3DDC97),
    info: Color(0xFF4FC3F7),
    warning: Color(0xFFFFC145),
    danger: Color(0xFFFF6B6B),
    tilePalette: [
      Color(0xFF2E7D5B),
      Color(0xFF2F9E6E),
      Color(0xFF26A69A),
      Color(0xFF00838F),
      Color(0xFF558B2F),
      Color(0xFF7CB342),
      Color(0xFFC0A030),
      Color(0xFFE09A2D),
      Color(0xFFD84315),
      Color(0xFF6A1B9A),
      Color(0xFFFFD54F),
    ],
    tileTextColor: Color(0xFFFFFFFF),
    tileStyle: TileStyle.dragon,
    cornerRadius: 0.2,
    soundPack: SoundPack.chime,
    coinPrice: 1500,
  );

  static const List<GameThemeConfig> all = [
    pastelGummy,
    frostedCrystal,
    woodenBlock,
    darkCasual,
    cozyCelShaded,
    jadeDragon,
    emberDragon,
  ];

  static List<GameThemeConfig> get premium => [
    for (final t in all)
      if (t.isPremium) t,
  ];

  static GameThemeConfig byId(String? id) =>
      all.firstWhere((t) => t.id == id, orElse: () => pastelGummy);

  static bool isUnlocked(
    GameThemeConfig theme, {
    required int totalStars,
    Set<String> adUnlocked = const {},
  }) {
    if (adUnlocked.contains(theme.id)) return true;
    if (theme.isPremium) return false;
    return totalStars >= theme.unlockStars;
  }
}
