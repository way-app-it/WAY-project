import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/sabus_scoring.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';

/// Tasto "i" rotondo: apre un foglio con titolo e testo. Sostituisce le
/// spiegazioni fisse nelle card.
class InfoButton extends StatelessWidget {
  const InfoButton(
      {super.key,
      required this.title,
      required this.body,
      this.extra,
      this.showTitle = false});

  final String title;
  final String body;

  /// Contenuto grafico opzionale sotto il testo (es. una legenda).
  final Widget? extra;

  /// Scrive [title] accanto all'icona, invece della sola icona.
  final bool showTitle;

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
        child: showTitle
            ? SizedBox(
                height: 44,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: c.inkSoft),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 13,
                            weight: FontWeight.w600,
                            color: c.inkSoft)),
                  ),
                ]),
              )
            : SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: Icon(Icons.info_outline_rounded,
                      size: 18, color: c.inkFaint),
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

/// Quanto resta della saturazione di [bonusColor] nei grafici.
const double kChartChroma = 0.85;

/// [bonusColor] un po' meno saturo: su una curva lunga il neon pieno
/// stanca, e gli stacchi fra una tinta e l'altra si notano di piu'.
Color chartColor(WayColors c, double bonus) {
  final col = bonusColor(c, bonus);
  final lab = _toOklab(col);
  return _fromOklab(
      lab[0], lab[1] * kChartChroma, lab[2] * kChartChroma, col.a);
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
                color: chartColor(c, bonus),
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
              chartColor(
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
