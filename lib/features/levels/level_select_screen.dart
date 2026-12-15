import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/ads/banner_slot.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../game/domain/domain.dart';
import 'progress_cubit.dart';
import 'progress_repository.dart';

/// 03 - Select Level: difficulty tabs and a 3-column grid of 12 levels.
/// Completed = green with stars, current = orange "PLAY", locked = grey.
class LevelSelectScreen extends StatefulWidget {
  const LevelSelectScreen({super.key, this.initial});
  final Difficulty? initial;

  @override
  State<LevelSelectScreen> createState() => _LevelSelectScreenState();
}

class _LevelSelectScreenState extends State<LevelSelectScreen> {
  late Difficulty _d =
      widget.initial ?? context.read<ProgressCubit>().state.lastDifficulty;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Scaffold(
      body: GameBackground(
        child: SafeArea(
          child: BlocBuilder<ProgressCubit, PlayerProgress>(
            builder: (context, p) {
              final current = p.currentLevel(_d);
              return Column(
                children: [
                  ScreenHeader(
                    title: 'Select Level',
                    trailing: Text(
                      '★${p.totalStars}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: t.warning,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: PillTabs<Difficulty>(
                      values: Difficulty.values,
                      selected: _d,
                      labelOf: (d) => d.label,
                      colorOf: (d) => t.accentFor(d.index),
                      onChanged: (d) {
                        setState(() => _d = d);
                        context.read<ProgressCubit>().selectDifficulty(d);
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: t.surface.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: GridView.count(
                        crossAxisCount: 3,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        children: [
                          for (final l in LevelCatalog.levelsFor(_d))
                            _LevelCell(
                              level: l,
                              stars: p.starsFor(l),
                              unlocked: p.isUnlocked(l),
                              isCurrent: l == current && !p.isCompleted(l),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const BannerSlot(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LevelCell extends StatelessWidget {
  const _LevelCell({
    required this.level,
    required this.stars,
    required this.unlocked,
    required this.isCurrent,
  });

  final LevelConfig level;
  final int stars;
  final bool unlocked;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final color = !unlocked
        ? t.slotColor
        : (isCurrent ? t.warning : (stars > 0 ? t.success : t.info));
    final fg = unlocked ? Colors.white : t.textSecondary;
    return Semantics(
      button: unlocked,
      label: 'Level ${level.number}${unlocked ? '' : ', locked'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: unlocked
            ? () => Navigator.pushNamed(context, Routes.game, arguments: level)
            : null,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(14),
            boxShadow: unlocked
                ? [
                    BoxShadow(
                      color: Color.lerp(color, Colors.black, 0.25)!,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${level.number}',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: fg,
                ),
              ),
              const SizedBox(height: 2),
              if (!unlocked)
                Icon(Icons.lock_rounded, size: 16, color: fg)
              else if (isCurrent)
                Text(
                  'PLAY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: fg,
                  ),
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: i < stars
                            ? const Color(0xFFFFE066)
                            : Colors.white38,
                      ),
                  ],
                ),
              Text(
                'Goal ${level.goal}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: fg.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
