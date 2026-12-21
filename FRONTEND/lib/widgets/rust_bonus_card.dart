import 'dart:math' as math;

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
import 'rust_dot.dart';

/// Tasto "i" rotondo: apre un foglio con titolo e testo. Sostituisce le
/// spiegazioni fisse nelle card.
class InfoButton extends StatelessWidget {
  const InfoButton({super.key, required this.title, required this.body, this.extra});

  final String title;
  final String body;

  /// Contenuto grafico opzionale sotto il testo (es. una legenda).
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: '${context.s.info}: $title',
      excludeSemantics: true,
      onTap: () => _open(context),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Icon(Icons.info_outline_rounded, size: 18, color: c.inkFaint),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    showAppSheet<void>(context, builder: (ctx) {
      final c = ctx.c;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(title),
          const SizedBox(height: 10),
          Text(body,
              style: WayFonts.ui(size: 13.5, color: c.inkSoft, height: 1.45)),
          if (extra != null) ...[const SizedBox(height: 16), extra!],
        ],
      );
    });
  }
}

/// Bonus effettivo sotto cui il grafico resta neon puro.
const double kBonusColorStart = 0.05;

/// Bonus effettivo a cui il grafico e' tutto lilla.
const double kBonusColorFull = 0.5;

/// Tappe intermedie della scala, tra il neon ([WayColors.accent]) e il lilla
/// ([WayColors.media]): lime, acqua, azzurro cielo.
///
/// Prima la scala andava dritta dal neon al lilla in OKLab. I due colori
/// sono complementari, quindi la retta passa per il grigio: tra +5% e +25%,
/// dove cade la gran parte dei giorni reali (mediana dello storico di prova
/// ~3%, 3 giorni su 4 sotto il 13%), usciva un giallo slavato che
/// sembrava ancora neon. Ora la scala gira sulla ruota dei colori (neon ->
/// lime -> acqua -> cielo -> lilla), resta satura per tutto il tragitto e
/// ogni 5% di bonus cambia tinta in modo leggibile.
const List<Color> kBonusColorStops = [
  Color(0xFF9BF04A), // lime
  Color(0xFF5FE3C0), // acqua
  Color(0xFF7FB8FF), // cielo
];

/// Esponente della curva (<1): i primi punti di bonus spostano il colore piu'
/// degli ultimi, perche' i bonus bassi sono i piu' frequenti.
const double kBonusColorEase = 0.75;

/// Colore di un punto del grafico in base al bonus effettivo del giorno
/// (frazione): neon fino a +5%, poi graduale fino al lilla a +50% o piu',
/// passando per lime, acqua e cielo. Fra una tappa e l'altra si interpola in
/// OKLab (spazio percettivamente uniforme).
Color bonusColor(WayColors c, double bonus) {
  final x = ((bonus - kBonusColorStart) / (kBonusColorFull - kBonusColorStart))
      .clamp(0.0, 1.0);
  if (x <= 0) return c.accent;
  if (x >= 1) return c.media;
  final stops = [c.accent, ...kBonusColorStops, c.media];
  final t = math.pow(x, kBonusColorEase).toDouble() * (stops.length - 1);
  final i = math.min(t.floor(), stops.length - 2);
  return lerpOklab(stops[i], stops[i + 1], t - i);
}

/// Interpola due colori in OKLab (Bjorn Ottosson). A differenza di
/// [Color.lerp], che lavora in sRGB, i passi intermedi cambiano in modo
/// uniforme per l'occhio.
Color lerpOklab(Color a, Color b, double t) {
  if (t <= 0) return a;
  if (t >= 1) return b;
  final la = _toOklab(a), lb = _toOklab(b);
  return _fromOklab(
    la[0] + (lb[0] - la[0]) * t,
    la[1] + (lb[1] - la[1]) * t,
    la[2] + (lb[2] - la[2]) * t,
    a.a + (b.a - a.a) * t,
  );
}

double _toLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _toSrgb(double c) {
  final v = c <= 0.0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - 0.055;
  return v.clamp(0.0, 1.0).toDouble();
}

double _cbrt(double x) =>
    x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();

List<double> _toOklab(Color c) {
  final r = _toLinear(c.r), g = _toLinear(c.g), b = _toLinear(c.b);
  final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

Color _fromOklab(double lL, double la, double lb, double alpha) {
  final l = math.pow(lL + 0.3963377774 * la + 0.2158037573 * lb, 3).toDouble();
  final m = math.pow(lL - 0.1055613458 * la - 0.0638541728 * lb, 3).toDouble();
  final s = math.pow(lL - 0.0894841775 * la - 1.2914855480 * lb, 3).toDouble();
  return Color.from(
    alpha: alpha,
    red: _toSrgb(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: _toSrgb(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    blue: _toSrgb(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  );
}

/// Legenda dei colori del grafico (dentro il foglio info).
class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    Widget row(double bonus, String label) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(
              width: 26,
              height: 6,
              decoration: BoxDecoration(
                color: bonusColor(c, bonus),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 10),
            Text(label, style: WayFonts.ui(size: 13, color: c.ink)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        height: 8,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          // Molte tappe: la scala gira sulla ruota dei colori e non e' una
          // retta in sRGB.
          gradient: LinearGradient(colors: [
            for (var i = 0; i <= 24; i++)
              bonusColor(
                  c,
                  kBonusColorStart +
                      (kBonusColorFull - kBonusColorStart) * i / 24),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      row(0, s.legendHabits),
      row(0.25, s.legendHalf),
      row(kBonusColorFull, s.legendBonus),
    ]);
  }
}

/// Pillola "+x%" accanto all'anello: il bonus attivo di oggi. Un pallino
/// corallo segnala che una parte e' in pausa per la ruggine.
class BonusPill extends ConsumerWidget {
  const BonusPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final today = Dates.today();
    final active = (data.dayBonusEffective(today) * 100).round();
    final paused = (data.dayBonusPaused(today) * 100).round();
    final on = active > 0;
    return Semantics(
      label: context.s.bonusState(active, paused),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
        decoration: BoxDecoration(
          color: on ? c.mediaTint : c.surface3,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.bolt, size: 14, color: on ? c.media : c.inkFaint),
          const SizedBox(width: 3),
          Text('+$active%',
              style: WayFonts.mono(
                  size: 11.5,
                  weight: FontWeight.w700,
                  color: on ? c.media : c.inkFaint)),
          if (paused >= 1) ...[
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: c.hard, shape: BoxShape.circle),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Card unica bonus + ruggine (in Andamento): quanto bonus e' attivo, quanto
/// e' in pausa (barra), e TUTTE le task arrugginite, espandibili. Le
/// spiegazioni stanno dietro il tasto info.
class RustBonusCard extends ConsumerStatefulWidget {
  const RustBonusCard({super.key});

  @override
  ConsumerState<RustBonusCard> createState() => _RustBonusCardState();
}

class _RustBonusCardState extends ConsumerState<RustBonusCard> {
  static const _collapsed = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final data = ref.watch(appProvider);
    final today = Dates.today();
    final active = data.dayBonusEffective(today);
    final paused = data.dayBonusPaused(today);
    final activePct = (active * 100).round();
    final pausedPct = (paused * 100).round();
    final rusty = data.rustyInScope();
    final shown = _expanded ? rusty : rusty.take(_collapsed).toList();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: activePct > 0 ? c.mediaTint : c.surface3,
                shape: BoxShape.circle),
            child: Icon(Icons.bolt,
                size: 19, color: activePct > 0 ? c.media : c.inkFaint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              label: s.bonusState(activePct, pausedPct),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text('+$activePct%',
                          style: WayFonts.display(
                              size: 22,
                              color: activePct > 0 ? c.media : c.inkFaint)),
                      if (pausedPct >= 1) ...[
                        const SizedBox(width: 8),
                        Text('+$pausedPct%',
                            style: WayFonts.mono(size: 12, color: c.hard)
                                .copyWith(
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: c.hard)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  _BonusBar(active: active, paused: paused),
                ],
              ),
            ),
          ),
          InfoButton(title: s.bonusRustTitle, body: s.bonusRustInfo),
        ]),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Divider(height: 1, color: c.line),
        ),
        const SizedBox(height: 6),
        if (rusty.isEmpty)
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
          for (final t in shown) _RustyRow(task: t),
          if (rusty.length > _collapsed)
            Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _expanded = !_expanded),
                child: SizedBox(
                  height: 40,
                  child: Row(children: [
                    Text(_expanded ? s.showLess : s.showAllN(rusty.length),
                        style: WayFonts.mono(
                            size: 10.5,
                            weight: FontWeight.w700,
                            color: c.inkSoft)),
                    const SizedBox(width: 4),
                    Icon(
                        _expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: c.inkSoft),
                  ]),
                ),
              ),
            ),
        ],
      ]),
    );
  }
}

/// Barra del bonus sul suo tetto (60%): lilla = attivo, corallo = in pausa.
class _BonusBar extends StatelessWidget {
  const _BonusBar({required this.active, required this.paused});
  final double active, paused;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    const cap = SabusScoring.bonusCap;
    final a = (active / cap).clamp(0.0, 1.0);
    final p = (paused / cap).clamp(0.0, 1.0 - a);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth;
          return Stack(children: [
            Positioned.fill(child: ColoredBox(color: c.surface3)),
            if (p > 0)
              Positioned(
                left: w * a,
                top: 0,
                bottom: 0,
                width: w * p,
                child: ColoredBox(color: c.hard.withValues(alpha: 0.55)),
              ),
            if (a > 0)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: w * a,
                child: ColoredBox(color: c.media),
              ),
          ]);
        }),
      ),
    );
  }
}

/// Riga di una task arrugginita: pallino, nome, barra salute, completamenti
/// di fila che mancano. Tocco = dettagli della task.
class _RustyRow extends ConsumerWidget {
  const _RustyRow({required this.task});
  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final rust = data.derivedRust(task).clamp(0.0, 1.0);
    final health = ((1 - rust) * 100).round();
    final left = data.rustRepairsLeft(task);
    final col = RustDot.colorFor(context, rust);
    return Semantics(
      button: true,
      label: context.s.rustyRowLabel(task.name, health, left),
      excludeSemantics: true,
      onTap: () => showTaskDetailSheet(context, ref, task),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showTaskDetailSheet(context, ref, task),
        child: SizedBox(
          height: 40,
          child: Row(children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: col, shape: BoxShape.circle),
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
              width: 56,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: 1 - rust,
                  minHeight: 5,
                  backgroundColor: c.surface3,
                  valueColor: AlwaysStoppedAnimation(col),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Icon(Icons.replay_rounded, size: 13, color: c.inkFaint),
            const SizedBox(width: 2),
            SizedBox(
              width: 22,
              child: Text('$left',
                  style: WayFonts.mono(
                      size: 11, weight: FontWeight.w700, color: c.inkSoft)),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.inkFaint),
            const SizedBox(width: 4),
          ]),
        ),
      ),
    );
  }
}
