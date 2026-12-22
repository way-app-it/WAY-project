import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import 'rust_bonus_card.dart' show InfoButton;
import 'rust_distribution_card.dart';

/// Colori delle fette del bonus, dalla task che porta di piu'. Il lilla
/// (bonus) apre la scala; il grigio e' riservato alla fetta "Altre".
List<Color> bonusDistPalette(WayColors c) => [
      c.media,
      c.accent,
      c.advice,
      const Color(0xFFF2C46B),
      c.easy,
    ];

/// Card "Distribuzione bonus" (in Andamento), gemella di
/// [RustDistributionCard]: ciambella con la quota di bonus di oggi portata da
/// ogni task (serie + eccedenza delle number) e legenda ordinata dalla task
/// che porta di piu' a quella che porta di meno. Tocco su una riga = dettagli.
class BonusDistributionCard extends ConsumerWidget {
  const BonusDistributionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    final data = ref.watch(appProvider);
    final today = Dates.today();
    final dist = data
        .bonusDistribution(today)
        .where((e) => rustDistWeighs(e.share))
        .toList();
    final slices = distSlices(bonusDistPalette(c), c.inkFaint,
        [for (final e in dist) (task: e.task, share: e.share)]);
    final activePct = (data.dayBonusEffective(today) * 100).round();
    // Bonus maturato ma tutto fermo per la ruggine: il centro lo dice.
    final allPaused =
        activePct == 0 && (data.dayBonusPaused(today) * 100).round() > 0;
    final colorOf = {
      for (final sl in slices)
        if (sl.task != null) sl.task!.id: sl.color,
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4, right: 4),
              child: Center(
                child: Semantics(
                  label: s.bonusDistChartLabel(activePct, dist.length),
                  excludeSemantics: true,
                  child: SizedBox(
                    width: 150,
                    height: 150,
                    child: CustomPaint(
                      painter:
                          DistDonutPainter(slices: slices, track: c.surface3),
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text('+$activePct%',
                              style: WayFonts.display(
                                  size: 24,
                                  color:
                                      activePct > 0 ? c.media : c.inkFaint)),
                          const SizedBox(height: 2),
                          Text(allPaused ? s.rustDistCenter : s.bonusDistCenter,
                              style:
                                  WayFonts.label(color: c.inkFaint, size: 9)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          InfoButton(title: s.bonusDistTitle, body: s.bonusDistInfo),
        ]),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Divider(height: 1, color: c.line),
        ),
        const SizedBox(height: 6),
        if (dist.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Icon(Icons.local_fire_department_outlined,
                  size: 15, color: c.inkFaint),
              const SizedBox(width: 8),
              Expanded(
                child: Text(s.noActiveStreak,
                    style: WayFonts.mono(
                        size: 10.5,
                        weight: FontWeight.w600,
                        color: c.inkFaint)),
              ),
            ]),
          )
        else
          for (final e in dist)
            _BonusRow(
              task: e.task,
              streak: e.streak,
              over: e.surplus > 0,
              share: e.share,
              color: colorOf[e.task.id] ?? c.inkFaint,
            ),
      ]),
    );
  }
}

/// Riga della legenda: colore della fetta, nome, serie, eccedenza, quota.
class _BonusRow extends ConsumerWidget {
  const _BonusRow({
    required this.task,
    required this.streak,
    required this.over,
    required this.share,
    required this.color,
  });

  final Task task;
  final int streak;
  final bool over;
  final double share;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final pct = (share * 100).round();
    return Semantics(
      button: true,
      label: context.s.bonusDistRowLabel(task.name, pct, streak, over),
      excludeSemantics: true,
      onTap: () => showTaskDetailSheet(context, ref, task),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showTaskDetailSheet(context, ref, task),
        child: SizedBox(
          height: 40,
          child: Row(children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(task.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WayFonts.ui(
                      size: 13, weight: FontWeight.w600, color: c.ink)),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 14,
              child: over
                  ? Icon(Icons.bolt, size: 13, color: c.media)
                  : const SizedBox.shrink(),
            ),
            const SizedBox(width: 4),
            Icon(Icons.local_fire_department_rounded,
                size: 12, color: streak >= 3 ? c.accent : c.inkFaint),
            const SizedBox(width: 2),
            SizedBox(
              width: 28,
              child: Text('$streak',
                  style: WayFonts.mono(
                      size: 10.5, weight: FontWeight.w700, color: c.inkSoft)),
            ),
            SizedBox(
              width: 40,
              child: Text('$pct%',
                  textAlign: TextAlign.right,
                  style: WayFonts.mono(
                      size: 12, weight: FontWeight.w700, color: c.ink)),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.inkFaint),
            const SizedBox(width: 4),
          ]),
        ),
      ),
    );
  }
}
