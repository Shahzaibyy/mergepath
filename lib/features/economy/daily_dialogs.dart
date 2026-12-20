import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';
import '../levels/progress_cubit.dart';
import '../levels/progress_repository.dart';
import 'economy.dart';

/// The 7-day login calendar, shown once a day after the reward for
/// [dayStreak] (already credited) was paid.
Future<void> showDailyReward(
  BuildContext context, {
  required int dayStreak,
  required int coins,
}) {
  final t = GameThemeScope.of(context);
  final today = (dayStreak - 1) % Economy.dailyCalendar.length;
  return showGameModal<void>(
    context,
    ModalCard(
      title: 'Daily Reward',
      color: t.warning,
      icon: Icons.card_giftcard_rounded,
      child: Builder(
        builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              dayStreak > 1
                  ? '🔥 $dayStreak days in a row!'
                  : 'Come back every day for bigger rewards!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: t.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < Economy.dailyCalendar.length; i++)
                  _DayBox(
                    day: i + 1,
                    coins: Economy.dailyCalendar[i],
                    state: i < today
                        ? _Day.claimed
                        : i == today
                        ? _Day.today
                        : _Day.later,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.4, end: 1),
              duration: const Duration(milliseconds: 600),
              curve: Curves.elasticOut,
              builder: (_, s, child) => Transform.scale(scale: s, child: child),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const GameImage('glossy_gift_box', size: 56, fallback: '🎁'),
                  const SizedBox(width: 10),
                  const CoinIcon(size: 28),
                  const SizedBox(width: 4),
                  Text(
                    '+$coins',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: t.warning,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ChunkyButton(
              label: 'Collect',
              icon: Icons.check_rounded,
              color: t.success,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}

enum _Day { claimed, today, later }

class _DayBox extends StatelessWidget {
  const _DayBox({required this.day, required this.coins, required this.state});
  final int day;
  final int coins;
  final _Day state;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final big = day == Economy.dailyCalendar.length;
    final color = switch (state) {
      _Day.claimed => t.success.withValues(alpha: 0.2),
      _Day.today => t.warning,
      _Day.later => t.slotColor,
    };
    return Container(
      width: big ? 120 : 56,
      height: 66,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
        border: state == _Day.today
            ? Border.all(color: Colors.white, width: 2)
            : null,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'DAY $day',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: state == _Day.today ? Colors.white : t.textSecondary,
            ),
          ),
          if (state == _Day.claimed)
            Icon(Icons.check_circle_rounded, color: t.success, size: 22)
          else
            CoinIcon(size: big ? 24 : 20),
          Text(
            '$coins',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: state == _Day.today ? Colors.white : t.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's three missions with progress bars and Claim buttons.
Future<void> showMissions(BuildContext context) {
  final t = GameThemeScope.of(context);
  return showGameModal<void>(
    context,
    ModalCard(
      title: 'Daily Missions',
      color: t.info,
      icon: Icons.flag_rounded,
      onClose: () => Navigator.of(context).pop(),
      child: BlocBuilder<ProgressCubit, PlayerProgress>(
        builder: (context, _) {
          final cubit = context.read<ProgressCubit>();
          final log = cubit.missionsToday;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'New missions every day. Finish them for coins!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: t.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              for (final m in Mission.values) ...[
                _MissionRow(
                  mission: m,
                  log: log,
                  onClaim: () => cubit.claimMission(m),
                ),
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class _MissionRow extends StatelessWidget {
  const _MissionRow({
    required this.mission,
    required this.log,
    required this.onClaim,
  });
  final Mission mission;
  final MissionLog log;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    final t = GameThemeScope.of(context);
    final p = log.progressOf(mission);
    final claimed = log.isClaimed(mission);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.slotColor.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mission.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: t.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: p / mission.target,
                    minHeight: 8,
                    backgroundColor: t.surface,
                    color: t.success,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$p/${mission.target}',
                  style: TextStyle(fontSize: 12, color: t.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 96,
            child: claimed
                ? Icon(Icons.check_circle_rounded, color: t.success, size: 32)
                : ChunkyButton(
                    label: '+${mission.reward}',
                    leading: const CoinIcon(size: 22),
                    color: t.warning,
                    height: 40,
                    onPressed: log.canClaim(mission) ? onClaim : null,
                  ),
          ),
        ],
      ),
    );
  }
}
