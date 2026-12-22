import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import 'rust_bonus_card.dart' show InfoButton;
import 'rust_dot.dart';

/// Task con una fetta e un colore propri nella ciambella: le altre che pesano
/// finiscono insieme nella fetta "Altre".
const int kRustDistSlices = 5;

/// Quota sotto cui una task non ha fetta ne' colore: in legenda farebbe 0%
/// (arrotondato), quindi sta con quelle a ruggine leggera.
const double kRustDistMinShare = 0.005;

/// La task pesa abbastanza da avere una fetta (quota arrotondata >= 1%).
bool rustDistWeighs(double share) => share >= kRustDistMinShare;

/// Colori categorici delle fette, dalla task che pesa di piu'. Il corallo
/// (ruggine) apre la scala; il grigio e' riservato alla fetta "Altre".
List<Color> rustDistPalette(WayColors c) => [
      c.hard,
      const Color(0xFFF2C46B),
      c.media,
      c.advice,
      c.easy,
    ];

/// Una fetta della ciambella: una task (o "Altre" se [task] e' null).
class RustSlice {
  const RustSlice(this.task, this.share, this.color);
  final Task? task;
  final double share;
  final Color color;
}

/// Fette di una distribuzione generica: le prime [kRustDistSlices] task con
/// quota che conta ([rustDistWeighs]), colori da [palette], poi il resto
/// raggruppato in una fetta [restColor]. Le task senza quota non hanno fetta.
List<RustSlice> distSlices(List<Color> palette, Color restColor,
    Iterable<({Task task, double share})> dist) {
  final weighing = dist.where((e) => rustDistWeighs(e.share)).toList();
  final out = <RustSlice>[];
  var rest = 0.0;
  for (var i = 0; i < weighing.length; i++) {
    if (i < kRustDistSlices) {
      out.add(RustSlice(
          weighing[i].task, weighing[i].share, palette[i % palette.length]));
    } else {
      rest += weighing[i].share;
    }
  }
  if (rest > 0) out.add(RustSlice(null, rest, restColor));
  return out;
}

/// Fette della distribuzione della ruggine.
List<RustSlice> rustSlices(
        WayColors c,
        List<({Task task, double rust, double impact, double share})> dist) =>
    distSlices(rustDistPalette(c), c.inkFaint,
        [for (final e in dist) (task: e.task, share: e.share)]);

/// Card "Distribuzione ruggine" (in Andamento): ciambella con il peso di ogni
/// task arrugginita sulla ruggine dell'ambiente e legenda ordinata dalla task
/// che pesa di piu' a quella che pesa di meno. Tocco su una riga = dettagli.
class RustDistributionCard extends ConsumerWidget {
  const RustDistributionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    final data = ref.watch(appProvider);
    final dist = data.rustDistribution();
    final slices = rustSlices(c, dist);
    final pausedPct = (data.environmentRust() * 100).round();
    final colorOf = {
      for (final sl in slices)
        if (sl.task != null) sl.task!.id: sl.color,
    };
    final weighing = dist.where((e) => rustDistWeighs(e.share)).toList();
    final light = dist.where((e) => !rustDistWeighs(e.share)).toList();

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
                  label: s.rustDistChartLabel(pausedPct, dist.length),
                  excludeSemantics: true,
                  child: SizedBox(
                    width: 150,
                    height: 150,
                    child: CustomPaint(
                      painter: DistDonutPainter(
                        slices: slices,
                        track: c.surface3,
                      ),
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(
                            dist.isEmpty ? '0%' : '$pausedPct%',
                            style: WayFonts.display(
                                size: 24,
                                color: pausedPct > 0 ? c.hard : c.inkFaint),
                          ),
                          const SizedBox(height: 2),
                          Text(s.rustDistCenter,
                              style: WayFonts.label(color: c.inkFaint, size: 9)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          InfoButton(
              title: s.rustDistTitle,
              body: '${s.bonusRustInfo}\n\n${s.rustDistInfo}'),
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
              Icon(Icons.eco_outlined, size: 15, color: c.easy),
              const SizedBox(width: 8),
              Text(s.envHealthy,
                  style: WayFonts.mono(
                      size: 10.5, weight: FontWeight.w600, color: c.inkFaint)),
            ]),
          )
        else ...[
          for (final e in weighing)
            _DistRow(
              task: e.task,
              rust: e.rust,
              share: e.share,
              color: colorOf[e.task.id] ?? c.inkFaint,
            ),
          if (light.isNotEmpty) ...[
            Padding(
              padding: EdgeInsets.only(top: weighing.isEmpty ? 2 : 8, bottom: 2),
              child: Text(s.rustDistLight,
                  style: WayFonts.mono(size: 9.5, color: c.inkFaint)),
            ),
            for (final e in light)
              _DistRow(task: e.task, rust: e.rust, share: 0, color: c.surface3),
          ],
        ],
      ]),
    );
  }
}

/// Riga della legenda: colore della fetta, nome, salute, quota della ruggine.
class _DistRow extends ConsumerWidget {
  const _DistRow({
    required this.task,
    required this.rust,
    required this.share,
    required this.color,
  });

  final Task task;
  final double rust;
  final double share;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final pct = (share * 100).round();
    final health = ((1 - rust) * 100).round();
    final healthCol = RustDot.colorFor(context, rust);
    // Completamenti di fila che mancano per ripulirla (come nella vecchia card).
    final left = ref.watch(appProvider).rustRepairsLeft(task);
    return Semantics(
      button: true,
      label: context.s.rustDistRowLabel(task.name, pct, health, left),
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
            Icon(Icons.favorite_rounded, size: 11, color: healthCol),
            const SizedBox(width: 3),
            SizedBox(
              width: 34,
              child: Text('$health%',
                  style: WayFonts.mono(size: 10.5, color: c.inkSoft)),
            ),
            Icon(Icons.replay_rounded, size: 12, color: c.inkFaint),
            const SizedBox(width: 2),
            SizedBox(
              width: 22,
              child: Text('$left',
                  style: WayFonts.mono(
                      size: 10.5, weight: FontWeight.w700, color: c.inkSoft)),
            ),
            SizedBox(
              width: 40,
              child: Text('$pct%',
                  textAlign: TextAlign.right,
                  style: WayFonts.mono(
                      size: 12,
                      weight: FontWeight.w700,
                      color: pct > 0 ? c.ink : c.inkFaint)),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.inkFaint),
            const SizedBox(width: 4),
          ]),
        ),
      ),
    );
  }
}

/// Ciambella (anche per la distribuzione del bonus): un anello pieno [track] se non ci sono fette, altrimenti le
/// fette in senso orario da ore 12, separate da un taglio sottile.
class DistDonutPainter extends CustomPainter {
  DistDonutPainter({required this.slices, required this.track});

  final List<RustSlice> slices;
  final Color track;

  static const double _stroke = 18;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width, size.height) / 2 - _stroke / 2;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: r);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke;
    canvas.drawCircle(rect.center, r, p..color = track);
    if (slices.isEmpty) return;
    // Taglio tra le fette (in radianti), nullo con una fetta sola.
    final cut = slices.length > 1 ? 0.035 : 0.0;
    var start = -math.pi / 2;
    for (final sl in slices) {
      final sweep = sl.share * 2 * math.pi;
      final draw = math.max(0.0, sweep - cut);
      if (draw > 0) {
        canvas.drawArc(rect, start + cut / 2, draw, false, p..color = sl.color);
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(DistDonutPainter old) =>
      old.track != track ||
      old.slices.length != slices.length ||
      [
        for (var i = 0; i < slices.length; i++)
          slices[i].share != old.slices[i].share ||
              slices[i].color != old.slices[i].color ||
              slices[i].task != old.slices[i].task
      ].any((x) => x);
}
