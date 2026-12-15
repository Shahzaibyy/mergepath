# Merge Path

A **100% offline** drag-to-merge puzzle game built with Flutter and Flame.
There is no Firebase, no analytics, no ad SDK and no HTTP client. The release
Android manifest has no `INTERNET` permission.

Built and checked with Flutter 3.50.3 (Dart 3.14) and Flame 1.38. `flutter analyze` is clean and
`flutter test` passes (38 tests).

---

## 1. Game rules (assumptions read from the mockups)

| Topic | Decision |
|---|---|
| Mechanic | **Drag to merge.** Drag a tile onto an orthogonally adjacent tile with the same value and they merge into one tile with double the value, in the target cell. Dragging onto an adjacent **empty** cell slides the tile there. While you drag, the target cell is outlined green (merge), blue (slide) or red (blocked). |
| Spawning | After each **slide**, a 2 spawns in a random empty cell (sometimes a 4). Merges don't spawn tiles, so good merging clears space. Spawning after every move made 3x3 levels almost unwinnable (see `tool/simulate.dart`). |
| Board size | Easy is 3x3, Medium is 4x4 and Hard is 5x5. These match the mockups: *Level 1 • Goal 16*, *Level 4 • Goal 64* and *Level 12 • Goal 256*. |
| Levels | 12 levels per difficulty, in a 3x4 grid. Each one is unlocked by finishing the one before. Every level starts from the same board because it uses a fixed seed. |
| Win | A tile reaches the goal: **Level Complete**, with 1 to 3 stars. |
| Lose | The board is full and no neighbouring tiles match: **No Moves Left**. |
| Stars | 3 stars with no Undo or Hint used, 2 stars with up to two, otherwise 1. |
| `(AD)` buttons | These are replaced with offline mechanics. Each level gives **3 free Undos and 3 free Hints**. After that, you spend **tokens**, which you earn from newly won stars. **Pro** makes Undo and Hint unlimited. |
| Remove Ads | The game has no ads, so this becomes **Go Pro**: unlimited Undo and Hint plus every theme. It goes through a `StoreService` interface. The default `LocalStubStoreService` approves purchases locally. |
| No Internet screen | Dropped, because nothing in the game ever needs the network. |

## 2. Repository structure

```
lib/
  main.dart                      # bootstraps AppServices, runs MergePathApp
  app/
    app.dart                     # MaterialApp, cubit providers, live theme switching
    app_services.dart            # composition root (production + test wiring)
    routes.dart                  # named routes
  core/
    persistence/key_value_store.dart   # KeyValueStore + shared_preferences + in-memory
    services/audio_service.dart        # AudioService -> flame_audio, silent fallback
    services/haptics_service.dart      # HapticsService -> HapticFeedback
    theme/game_theme_config.dart       # GameThemeConfig (colours, tile style, sound pack...)
    theme/theme_registry.dart          # the 5 skins + unlock rules
    theme/app_theme.dart               # Material theme + GameThemeScope from the skin
    widgets/widgets.dart               # ChunkyButton, PillTabs, ModalCard, MiniTile, ...
  features/
    game/
      domain/      # PURE DART: board, tile, moves, engine, undo stack, hint solver,
                   # levels, seeded RNG, assist policy (no Flutter/Flame imports)
      data/        # GameSessionRepository (board snapshot per difficulty)
      application/ # GameCubit: rules <-> Flame commands, audio, haptics, scoring
      presentation/
        flame/     # MergePathGame (FlameGame + World + Camera), BoardComponent,
                   # TileComponent (drag input, effects), TilePainter (5 styles)
        overlays/  # Pause, Level Complete, No Moves Left
        game_screen.dart          # Flutter HUD around GameWidget
    home/          # Splash, Home
    levels/        # Level Select, ProgressRepository / ProgressCubit
    leaderboard/   # Local ScoreRepository + Leaderboard screen (podium + rows)
    settings/      # Settings screen/cubit/repo, How to Play, Rate Us
    store/         # StoreService, EntitlementRepository/Cubit, Go Pro modal
    themes/        # Theme picker
    legal/         # Privacy Policy (bundled, readable offline)
assets/audio/      # generated placeholder SFX + music loop (replace freely)
test/
  domain/          # engine, undo, hint solver, RNG, levels, assist policy
  application/     # GameCubit with in-memory storage
  engine/          # Flame components via flame_test
  widgets/         # screens and modals
tool/
  generate_audio.py  # regenerates assets/audio (stdlib Python)
  simulate.dart      # balance check: solver plays every level
```

### Architecture in one paragraph

`GameEngine` (pure Dart) takes a `GameState` and a `Move`, then returns either `MoveAccepted(state, events)` or
`MoveRejected(reason)`. `GameCubit` saves the new state, plays sounds and haptics through the service
interfaces, and sends `BoardCommand`s (`AnimateEvents`, `SyncBoard`, `RejectMove`, `ShowHint`) to the
Flame `MergePathGame`. Flame only renders, animates and turns drags into `Move` requests, so it never
decides a rule. Flutter widgets draw the HUD, menus and overlays around the `GameWidget`.

## 3. Screens

1. Splash
2. Home
3. Select Level
4. Gameplay (3x3, 4x4 and 5x5 boards, with Undo and Hint)
5. Paused
6. Level Complete
7. No Moves Left
8. Leaderboard
9. Settings
10. How to Play
11. Go Pro (Remove Ads)

These weren't in the mockups and were added: Theme picker, Rate Us and Privacy Policy.

## 4. Themes

| Theme | Tile style | Unlock |
|---|---|---|
| Pastel Gummy (default, matches the mockups) | glossy candy | free |
| Dark Casual | flat neon glow | free |
| Frosted Crystal | translucent glass | 12 stars or Pro |
| Wooden Toy Block | bevelled wood grain | 24 stars or Pro |
| Cozy Cel-Shaded | outline + hard shadow | 36 stars or Pro |

To add a skin, add a `const GameThemeConfig` to `ThemeRegistry.all`. Tiles are drawn on the canvas, so a skin
needs no image assets. You can swap in sprites later inside `TilePainter`.

## 5. Persistence (all on device)

| Key | Contents |
|---|---|
| `settings.v1` | sound, music, haptics, theme, tutorial seen |
| `progress.v1` | stars and best score per level, tokens, last difficulty |
| `session.<difficulty>.v1` | the current board and undo history, saved **on every move and on app pause** |
| `scores.<difficulty>.v1` | the top 20 local runs (leaderboard) |
| `entitlements.v1` | the products you own (Pro) |

All of these go through `KeyValueStore`. To move to `drift` or `hive_ce`, write a new implementation
of that interface and change one line in `AppServices.production()`.

## 6. Setup and run

You need Flutter 3.47 or newer, because Material now comes from the `material_ui` package.

```bash
# 1. Get the code
unzip merge_path.zip && cd merge_path     # or clone your repo

# 2. Install dependencies
flutter pub get

# 3. (Optional) regenerate the placeholder sounds
python3 tool/generate_audio.py

# 4. Static analysis and tests
flutter analyze
flutter test

# 5. Balance check (solver plays every level)
dart run tool/simulate.dart

# 6. Run on an emulator or device
flutter devices
flutter emulators --launch <emulator_id>   # Android emulator or iOS Simulator
flutter run                                # debug
flutter run --release                      # release mode (no INTERNET permission on Android)

# 7. Build
flutter build apk --release
flutter build ios --release                # on macOS with Xcode
```

The platform folders were created with `flutter create --org com.example --platforms android,ios`.
Before you publish, change the bundle id (`com.example.merge_path`) and app icons.

## 7. Before you ship

- Replace `LocalStubStoreService` with a real adapter if you sell Pro. For example, `in_app_purchase` talks to
  the OS store, not to your own server. Leave the stub in place if the game is free or paid upfront.
- Replace the placeholder sounds in `assets/audio/` and keep the file names.
- Add your contact details to the Privacy Policy text.
