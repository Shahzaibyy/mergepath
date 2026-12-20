import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_services.dart';
import '../../app/routes.dart';
import '../../core/services/audio_service.dart';
import '../../core/services/haptics_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../levels/progress_cubit.dart';
import '../levels/progress_repository.dart';
import 'rescue_catalog.dart';
import 'rescue_world.dart';

/// Rescue Adventure: one page per area of the flooded kingdom. Spend coins
/// to bring each character to the shelter; the rain eases and the water
/// drops with every rescue, and a chest waits when the area is safe.
class RescueScreen extends StatefulWidget {
  const RescueScreen({super.key});

  @override
  State<RescueScreen> createState() => _RescueScreenState();
}

class _RescueScreenState extends State<RescueScreen> {
  late final PageController _pages;
  late int _page;

  @override
  void initState() {
    super.initState();
    final p = context.read<ProgressCubit>().state;
    // Open on the area the story is at.
    final next = p.nextRescue;
    final pendingChest = RescueCatalog.areas.indexWhere(
      (a) => p.areaDone(a) && !p.chestsOpened.contains(a.id),
    );
    _page = pendingChest >= 0
        ? pendingChest
        : next == null
        ? RescueCatalog.areas.lastIndexWhere(p.areaOpen).clamp(0, 99)
        : RescueCatalog.areas.indexOf(next.$1);
    _pages = PageController(initialPage: _page);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return ScaffoldMessenger(
      child: Scaffold(
        body: GameBackground(
          child: SafeArea(
            child: BlocBuilder<ProgressCubit, PlayerProgress>(
              builder: (context, p) => Column(
                children: [
                  const ScreenHeader(title: 'Rescue Adventure'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        CoinChip(
                          coins: p.coins,
                          onTap: () =>
                              Navigator.pushNamed(context, Routes.shop),
                        ),
                        const Spacer(),
                        Text(
                          '${p.rescued.length}/${RescueCatalog.taskCount} saved',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: t.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _AreaTabs(
                    progress: p,
                    selected: _page,
                    onTap: (i) => _pages.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pages,
                      onPageChanged: (i) => setState(() => _page = i),
                      children: [
                        for (final a in RescueCatalog.areas)
                          _AreaPage(area: a, progress: p),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AreaTabs extends StatelessWidget {
  const _AreaTabs({
    required this.progress,
    required this.selected,
    required this.onTap,
  });
  final PlayerProgress progress;
  final int selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (var i = 0; i < RescueCatalog.areas.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                selected: i == selected,
                onSelected: (_) => onTap(i),
                showCheckmark: false,
                selectedColor: t.info,
                backgroundColor: t.surface,
                label: Text(
                  '${progress.areaOpen(RescueCatalog.areas[i]) ? '' : '🔒 '}'
                  '${RescueCatalog.areas[i].emoji} '
                  '${RescueCatalog.areas[i].name}'
                  '${progress.areaDone(RescueCatalog.areas[i]) ? ' ✓' : ''}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: i == selected ? Colors.white : t.textPrimary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AreaPage extends StatelessWidget {
  const _AreaPage({required this.area, required this.progress});
  final RescueArea area;
  final PlayerProgress progress;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final open = progress.areaOpen(area);
    final done = progress.areaDone(area);
    final chestReady = done && !progress.chestsOpened.contains(area.id);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        AspectRatio(
          aspectRatio: 0.92,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: RescueWorld(
              area: area,
              rescued: progress.rescued,
              locked: !open,
              nextId: progress.nextRescue?.$2.id,
              coins: progress.coins,
              onCharacterTap: (task) => tapCharacter(context, area, task),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (!open)
          _LockedCard(area: area, stars: progress.totalStars)
        else ...[
          _StoryCard(text: done ? area.outro : area.intro, done: done),
          if (chestReady) ...[
            const SizedBox(height: 12),
            _ChestButton(area: area),
          ],
          const SizedBox(height: 12),
          for (final task in area.tasks)
            _TaskRow(
              area: area,
              task: task,
              saved: progress.rescued.contains(task.id),
              coins: progress.coins,
              // Characters are saved in order, one story beat at a time.
              isNext: progress.nextRescue?.$2.id == task.id,
            ),
        ],
        if (open && done && !chestReady)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Area complete! Swipe for the next chapter →',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: t.textSecondary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      ],
    );
  }
}

class _StoryCard extends StatelessWidget {
  const _StoryCard({required this.text, required this.done});
  final String text;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (done ? t.success : t.info).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(done ? '🌈' : '📜', style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: t.textPrimary,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LockedCard extends StatelessWidget {
  const _LockedCard({required this.area, required this.stars});
  final RescueArea area;
  final int stars;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(
            '${area.name} opens at ${area.starsToUnlock} ★',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: t.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (stars / area.starsToUnlock).clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: t.slotColor,
              color: t.warning,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'You have $stars ★. Earn stars by winning levels on the map.',
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textSecondary),
          ),
          const SizedBox(height: 12),
          ChunkyButton(
            label: 'Play levels',
            icon: Icons.play_arrow_rounded,
            color: t.success,
            onPressed: () => Navigator.pushNamed(context, Routes.levels),
          ),
        ],
      ),
    );
  }
}

class _ChestButton extends StatelessWidget {
  const _ChestButton({required this.area});
  final RescueArea area;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: t.warning.withValues(alpha: 0.5), blurRadius: 16),
        ],
      ),
      child: Row(
        children: [
          const GameImage('glossy_treasure_chest', size: 64, fallback: '🧰'),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Everyone is safe! Open the reward chest.',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                color: Colors.brown.shade800,
              ),
            ),
          ),
          SizedBox(
            width: 104,
            child: ChunkyButton(
              label: '+${area.chestCoins}',
              leading: const CoinIcon(size: 22),
              color: t.warning,
              height: 46,
              onPressed: () async {
                final services = context.read<AppServices>();
                final coins = await context.read<ProgressCubit>().openChest(
                  area,
                );
                if (coins > 0) {
                  services.audio.play(Sfx.win);
                  await services.haptics.play(HapticCue.win);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.area,
    required this.task,
    required this.saved,
    required this.coins,
    required this.isNext,
  });
  final RescueArea area;
  final RescueTask task;
  final bool saved;
  final int coins;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final enough = coins >= task.cost;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: saved ? t.success.withValues(alpha: 0.12) : t.surface,
        borderRadius: BorderRadius.circular(18),
        border: isNext
            ? Border.all(color: t.warning.withValues(alpha: 0.7), width: 2)
            : null,
      ),
      child: Row(
        children: [
          CharacterImage(task, size: 48),
          if (task.item != null) ...[
            const SizedBox(width: 2),
            Image.asset(
              task.item!,
              width: 24,
              height: 24,
              errorBuilder: (_, _, _) => const SizedBox(width: 24),
            ),
          ],
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: t.textPrimary,
                  ),
                ),
                Text(
                  saved ? '"${task.thanks}"' : task.need,
                  style: TextStyle(
                    color: t.textSecondary,
                    fontStyle: saved ? FontStyle.italic : FontStyle.normal,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 104,
            child: saved
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.favorite_rounded, color: t.danger),
                      const SizedBox(width: 4),
                      Text(
                        'SAFE',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: t.success,
                        ),
                      ),
                    ],
                  )
                : ChunkyButton(
                    label: formatNumber(task.cost),
                    leading: const CoinIcon(size: 22),
                    color: isNext && enough ? t.success : t.info,
                    height: 44,
                    glow: isNext && enough,
                    onPressed: isNext
                        ? () => rescueCharacter(context, area, task)
                        : null,
                  ),
          ),
        ],
      ),
    );
  }
}

/// A character in the world was tapped: rescue it if it is the next one
/// in the story, otherwise say who comes first.
Future<void> tapCharacter(
  BuildContext context,
  RescueArea area,
  RescueTask task,
) async {
  final p = context.read<ProgressCubit>().state;
  final next = p.nextRescue;
  if (!p.areaOpen(area)) {
    _say(
      context,
      '${area.name} opens at ${area.starsToUnlock} ★. Win levels to earn stars!',
    );
    return;
  }
  if (next == null || next.$2.id == task.id) {
    await rescueCharacter(context, area, task);
    return;
  }
  _say(context, 'Hold on, ${task.name}! ${next.$2.name} is first in line.');
}

void _say(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
}

/// Pays for and saves [task], then plays the celebration. When the wallet
/// is short it points the player at the next level instead.
Future<void> rescueCharacter(
  BuildContext context,
  RescueArea area,
  RescueTask task,
) async {
  final cubit = context.read<ProgressCubit>();
  final services = context.read<AppServices>();
  final messenger = ScaffoldMessenger.of(context);
  final r = await cubit.rescue(area, task);
  if (!context.mounted) return;
  switch (r) {
    case RescueOutcome.saved:
      services.audio.play(Sfx.win);
      await services.haptics.play(HapticCue.win);
      if (context.mounted) await _celebrate(context, task);
    case RescueOutcome.notEnoughCoins:
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'You need ${formatNumber(task.cost - cubit.state.coins)} more '
              'coins to rescue ${task.name}. Win a level!',
            ),
            persist: false,
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'PLAY',
              onPressed: () => Navigator.pushNamed(context, Routes.levels),
            ),
          ),
        );
    case RescueOutcome.locked || RescueOutcome.alreadySaved:
      break;
  }
}

/// The payoff moment: the character pops up big, with hearts.
Future<void> _celebrate(BuildContext context, RescueTask task) {
  final t = GameThemeScope.of(context);
  return showGameModal<void>(
    context,
    ModalCard(
      title: 'Rescued!',
      color: t.success,
      icon: Icons.favorite_rounded,
      child: Builder(
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.2, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.elasticOut,
              builder: (_, s, child) => Transform.scale(scale: s, child: child),
              child: CharacterImage(task, size: 140),
            ),
            const Text('💖 💖 💖', style: TextStyle(fontSize: 20)),
            const SizedBox(height: 8),
            Text(
              '"${task.thanks}"',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: t.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            ChunkyButton(
              label: 'Yay!',
              icon: Icons.celebration_rounded,
              color: t.success,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}
