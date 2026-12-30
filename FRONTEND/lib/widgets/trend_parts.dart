import 'package:flutter/material.dart';

import '../fx/haptics.dart';
import '../l10n/strings.dart';
import '../models/day_rating.dart';
import '../models/trend.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import 'day_chart.dart';
import 'rust_bonus_card.dart';

/// Pezzi condivisi fra Andamento e il dettaglio di un'abitudine.

/// Numero senza decimali inutili.
String trendNum(double v) {
  // + 0.0: un negativo minuscolo si arrotonda a -0.0 e si leggerebbe "-0".
  final r = double.parse(v.toStringAsFixed(1)) + 0.0;
  return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(1);
}

/// "9 dic"
String trendDay(S s, DateTime d) =>
    '${d.day} ${s.months[d.month - 1].substring(0, 3).toLowerCase()}';

/// Giorni con dato per punto: il minimo che tiene [n] giorni in
/// [kTrendMaxPoints] punti.
int trendLevel(int n) => kAggLevels.firstWhere(
    (l) => (n / l).ceil() <= kTrendMaxPoints,
    orElse: () => kAggLevels.last);

/// Punti mostrati quando il periodo scelto ne ha meno di due.
const int _kFallbackPoints = 7;

/// Grafico che mostra un periodo alla volta e scorre verso il passato. I
/// giorni per punto li decide il periodo: niente slider.
class PeriodChart extends StatelessWidget {
  const PeriodChart({
    super.key,
    required this.points,
    required this.from,
    required this.format,
    this.color,
    this.guide,
    this.guideLabel,
    this.onWindowChanged,
  });

  /// Tutto lo storico, non solo il periodo.
  final List<DayPoint> points;

  /// Primo giorno del periodo: da qui a oggi e' cio' che si vede senza
  /// scorrere, e quindi quanto sta a schermo.
  final DateTime from;

  /// Vedi [ScrollDayChart.onWindowChanged].
  final void Function(int start, int end)? onWindowChanged;
  final String Function(double) format;
  final Color? color;
  final double? guide;
  final String? guideLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final inPeriod = points.where((p) => !p.day.isBefore(from)).length;
    final days = inPeriod < 2 ? _kFallbackPoints : inPeriod;
    final level = trendLevel(days);
    final shown = (days / level).ceil();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ScrollDayChart(
        points: points,
        level: level,
        window: shown,
        color: color,
        guide: guide,
        guideLabel: guideLabel,
        format: format,
        onWindowChanged: onWindowChanged,
      ),
      if (level > 1)
        Text(context.s.perPoint(level),
            textAlign: TextAlign.right,
            style: WayFonts.mono(size: 11, color: c.inkFaint)),
    ]);
  }
}

/// Quanto vale un punto nel grafico di Andamento.
enum TrendGrain {
  day(1),
  threeDays(3),
  week(7);

  const TrendGrain(this.days);

  /// Giorni con dato per punto.
  final int days;
}

/// Giorno / 3 giorni / Settimana: quanto vale un punto del grafico.
class GrainPicker extends StatelessWidget {
  const GrainPicker(
      {super.key, required this.value, required this.onChanged, this.tapGroup});

  final TrendGrain value;
  final ValueChanged<TrendGrain> onChanged;

  /// Vedi [ScrollDayChart.tapGroup].
  final Object? tapGroup;

  static String label(S s, TrendGrain g) => switch (g) {
        TrendGrain.day => s.grainDay,
        TrendGrain.threeDays => s.grainThreeDays,
        TrendGrain.week => s.grainWeek,
      };

  @override
  Widget build(BuildContext context) => TapRegion(
        groupId: tapGroup,
        child: _PillBar(
          values: TrendGrain.values,
          value: value,
          label: (g) => label(context.s, g),
          onChanged: onChanged,
        ),
      );
}

/// Selettore del periodo, a pillola piena.
class PeriodPicker extends StatelessWidget {
  const PeriodPicker({super.key, required this.value, required this.onChanged});

  final TrendPeriod value;
  final ValueChanged<TrendPeriod> onChanged;

  static String label(S s, TrendPeriod p) => switch (p) {
        TrendPeriod.twoWeeks => s.periodTwoWeeks,
        TrendPeriod.threeMonths => s.periodThreeMonths,
        TrendPeriod.all => s.periodAll,
      };

  /// "sulle 2 settimane prima": con cosa si confronta il periodo.
  static String versus(S s, TrendPeriod p) => switch (p) {
        TrendPeriod.twoWeeks => s.vsTwoWeeks,
        TrendPeriod.threeMonths => s.vsThreeMonths,
        TrendPeriod.all => s.vsFirstMonth,
      };

  @override
  Widget build(BuildContext context) => _PillBar(
        values: TrendPeriod.values,
        value: value,
        label: (p) => label(context.s, p),
        onChanged: onChanged,
      );
}

/// Scelta unica fra poche voci, a pillola piena.
class _PillBar<T> extends StatelessWidget {
  const _PillBar({
    required this.values,
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final List<T> values;
  final T value;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(children: [
        for (final p in values)
          Expanded(
            child: _PillButton(
              label: label(p),
              selected: p == value,
              background: p == value ? c.accent : Colors.transparent,
              foreground: p == value ? c.accentInk : c.inkSoft,
              onTap: () => onChanged(p),
            ),
          ),
      ]),
    );
  }
}

/// Pillola a contorno (Punti / Bonus sotto il grafico).
class OutlinePill extends StatelessWidget {
  const OutlinePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return _PillButton(
      label: label,
      selected: selected,
      background: Colors.transparent,
      border: selected ? c.accent : c.surface3,
      foreground: selected ? c.accent : c.inkSoft,
      onTap: onTap,
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.selected,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.border,
  });

  final String label;
  final bool selected;
  final Color background, foreground;
  final Color? border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (selected) return;
            WayHaptics.tap();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: border == null ? 6 : 16),
            decoration: BoxDecoration(
              color: background,
              border: border == null ? null : Border.all(color: border!),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Center(
              widthFactor: 1,
              // Sugli schermi stretti rimpicciolisce invece di troncare.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    maxLines: 1,
                    style: WayFonts.ui(
                        size: 13.5,
                        weight: FontWeight.w700,
                        color: foreground)),
              ),
            ),
          ),
        ),
      );
}

/// Card di Andamento.
class TrendCard extends StatelessWidget {
  const TrendCard({super.key, required this.children, this.gap = 14});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          children[i],
        ],
      ]),
    );
  }
}

/// Titolo di una card, con un elemento opzionale a destra.
class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Text(text,
              style: WayFonts.ui(
                  size: 17, weight: FontWeight.w700, color: context.c.ink)),
        ),
        if (trailing != null) trailing!,
      ]);
}

/// Il numero grande della card, con l'unita' accanto e una riga sotto.
class BigNumber extends StatelessWidget {
  const BigNumber(
      {super.key, required this.value, required this.unit, this.below});

  final String value;
  final String unit;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(children: [
        TextSpan(
            text: value,
            style: WayFonts.display(
                size: 48, color: c.ink, height: 1, letterSpacing: -2)),
        TextSpan(
            text: '  $unit',
            style: WayFonts.ui(
                size: 15.5, weight: FontWeight.w600, color: c.inkSoft)),
      ])),
      if (below != null) ...[const SizedBox(height: 6), below!],
    ]);
  }
}

/// "6 punti in piu' sulle 2 settimane prima" ([versus] e' la seconda parte),
/// con la freccia davanti.
class DeltaLine extends StatelessWidget {
  const DeltaLine(
      {super.key,
      required this.compare,
      required this.versus,
      required this.format});

  final TrendCompare compare;
  final String versus;

  /// Valore assoluto della variazione, con l'unita'.
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final d = compare.delta;
    final style = WayFonts.ui(size: 14.5, color: c.inkSoft);
    if (d == null) return Text(s.trendNoCompare, style: style);
    final flat = d.abs() < 0.05;
    final what = flat
        ? s.trendSame
        : (d > 0 ? s.moreThan(format(d)) : s.lessThan(format(-d)));
    return Text.rich(TextSpan(style: style, children: [
      if (!flat)
        // Icona e non un carattere: Manrope non ha le frecce.
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(right: 3),
            child: Icon(
                d > 0
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded,
                size: 16,
                color: d > 0 ? c.easy : c.hard),
          ),
        ),
      TextSpan(
          text: what,
          style: TextStyle(fontWeight: FontWeight.w700, color: c.ink)),
      TextSpan(text: ' $versus'),
    ]));
  }
}

/// Il giorno contro la sua media, in percentuale.
class AverageLine extends StatelessWidget {
  const AverageLine({super.key, required this.change, this.running = false});

  /// Scarto dalla media in %. Null con poco storico.
  final double? change;

  /// Giornata in corso: [change] conta anche quello che di solito arriva
  /// ancora.
  final bool running;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final style = WayFonts.ui(size: 14.5, color: c.inkSoft);
    final d = change?.round();
    if (d == null) return Text(s.trendNoCompare, style: style);
    final tail = running ? ', ${s.atThisPace}' : '';
    if (d == 0) return Text('${s.averageSame}$tail', style: style);
    return Text.rich(TextSpan(style: style, children: [
      TextSpan(
          text: d > 0 ? '+$d%' : '\u2212${-d}%',
          style: TextStyle(
              fontWeight: FontWeight.w700, color: d > 0 ? c.accent : c.hard)),
      TextSpan(text: ' ${s.versusAverage}$tail'),
    ]));
  }
}

/// Colori delle curve di piu' obiettivi, in ordine fisso. Scelti per restare
/// distinguibili fra loro sul nero, anche a chi confonde i colori: l'ordine
/// fa parte della scelta. Quelli delle unita' (unitColor) non bastano: due
/// obiettivi in kg avrebbero la stessa curva.
const List<Color> kSeriesColors = [
  Color(0xFF3987E5),
  Color(0xFF008300),
  Color(0xFFD55181),
  Color(0xFFC98500),
  Color(0xFF199E70),
  Color(0xFFD95926),
  Color(0xFF9085E9),
  Color(0xFFE66767),
];

/// Colore del voto della giornata, da [DayReference.score]: corallo sotto,
/// grigio nella norma, neon sopra, senza stacchi.
Color scoreColor(WayColors c, double score) => lerpOklab(
    const Color(0xFFA9A9AE),
    score < 0 ? c.hard : c.accent,
    (score.abs() / 1.75).clamp(0.0, 1.0));

/// Barra orizzontale con estremi arrotondati; [mark] e' una tacca (0..1).
class ShareBar extends StatelessWidget {
  const ShareBar(
      {super.key,
      required this.share,
      required this.color,
      this.track,
      this.mark});

  final double share;
  final Color color;
  final Color? track;
  final double? mark;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 18,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          return Stack(alignment: Alignment.centerLeft, children: [
            if (track != null)
              Container(
                  height: 8,
                  decoration: BoxDecoration(
                      color: track, borderRadius: BorderRadius.circular(4))),
            if (share > 0)
              Container(
                  width: (w * share).clamp(4.0, w),
                  height: 8,
                  decoration: BoxDecoration(
                      color: color, borderRadius: BorderRadius.circular(4))),
            if (mark != null)
              Positioned(
                left: (w * mark!).clamp(0.0, w - 2),
                top: 0,
                bottom: 0,
                child: Container(width: 2, color: context.c.ink),
              ),
          ]);
        }),
      );
}

/// Riga "nome, barra, valore".
class BarRow extends StatelessWidget {
  const BarRow({
    super.key,
    required this.label,
    required this.value,
    required this.share,
    required this.color,
    this.track,
    this.mark,
    this.labelWidth = 92,
  });

  final String label;
  final String value;
  final double share;
  final Color color;
  final Color? track;
  final double? mark;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Row(children: [
          SizedBox(
            width: labelWidth,
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WayFonts.ui(
                    size: 13.5, weight: FontWeight.w600, color: c.ink)),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: ShareBar(
                  share: share, color: color, track: track, mark: mark)),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56),
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: WayFonts.ui(
                      size: 13.5, weight: FontWeight.w700, color: c.ink)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Medie per ambiente: al massimo tre, dal piu' frequentato.
class EnvAverageBars extends StatelessWidget {
  const EnvAverageBars({
    super.key,
    required this.averages,
    required this.format,
    required this.color,
    this.target,
  });

  final List<EnvAverage> averages;
  final String Function(double) format;
  final Color color;
  final double? target;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final shown = averages.take(3).toList();
    var top = target ?? 0;
    for (final e in shown) {
      if (e.value > top) top = e.value;
    }
    if (top <= 0) top = 1;
    return Column(children: [
      for (final e in shown)
        BarRow(
          label: e.name ?? (e.id.isEmpty ? s.noPlaceShort : s.envRemoved),
          value: format(e.value),
          share: e.value / top,
          color: color,
          mark: target == null ? null : target! / top,
        ),
    ]);
  }
}

/// Elenco "etichetta, valore" con un filo sopra ogni riga.
class FactRows extends StatelessWidget {
  const FactRows(this.rows, {super.key});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(children: [
      for (final r in rows)
        MergeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            decoration:
                BoxDecoration(border: Border(top: BorderSide(color: c.line))),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(
                  child: Text(r.$1,
                      style: WayFonts.ui(size: 14.5, color: c.inkSoft))),
              const SizedBox(width: 12),
              Flexible(
                child: Text(r.$2,
                    textAlign: TextAlign.right,
                    style: WayFonts.ui(
                        size: 14.5, weight: FontWeight.w700, color: c.ink)),
              ),
            ]),
          ),
        ),
    ]);
  }
}

/// Legenda del grafico di Andamento: ogni segno disegnato com'e', con il suo
/// significato accanto, piu' la scala dei colori se la
/// curva li prende dal bonus ([bonusColors]).
class ChartGuide extends StatelessWidget {
  const ChartGuide(
      {super.key, required this.bonusColors, this.priority = false});

  final bool bonusColors;

  /// Grafico delle priorita': la curva e' una quota e non c'e' la media.
  final bool priority;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    Widget row(_Sign sign, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ExcludeSemantics(
              child: SizedBox(
                width: 44,
                height: 40,
                child: Stack(alignment: Alignment.center, children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _SignPainter(sign, c, bonusColors),
                    ),
                  ),
                  if (sign == _Sign.env)
                    Positioned(
                      bottom: 0,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                            color: c.surface, shape: BoxShape.circle),
                        child: Icon(Icons.home_outlined,
                            size: 15, color: c.advice),
                      ),
                    ),
                  if (sign == _Sign.cut)
                    Positioned(
                      top: 0,
                      child: Text(s.daysCut(2),
                          style: WayFonts.mono(
                              size: 11,
                              weight: FontWeight.w700,
                              height: 1,
                              color: c.inkFaint)),
                    ),
                ]),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(text,
                  style:
                      WayFonts.ui(size: 13.5, color: c.ink, height: 1.4)),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      row(_Sign.curve, priority ? s.guidePriority : s.guideLine),
      if (!priority) row(_Sign.average, s.guideAverage),
      row(_Sign.env, s.guideEnv),
      row(_Sign.cut, s.guideCut),
      row(_Sign.week, s.guideWeek),
      if (bonusColors) ...[
        const SizedBox(height: 4),
        Text(s.chartLegendTitle,
            style: WayFonts.ui(
                size: 15, weight: FontWeight.w700, color: c.ink)),
        const SizedBox(height: 4),
        Text(s.chartLegendBody,
            style: WayFonts.ui(size: 13.5, color: c.inkSoft)),
        const SizedBox(height: 12),
        const ChartLegend(),
      ],
    ]);
  }
}

enum _Sign { curve, average, env, cut, week }

class _SignPainter extends CustomPainter {
  _SignPainter(this.sign, this.c, this.bonusColors);

  final _Sign sign;
  final WayColors c;

  final bool bonusColors;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, x = w / 2;
    void dashed(Offset a, Offset b, Color color, double width) {
      final n = ((b - a).distance / 6).ceil();
      final dir = (b - a) / (b - a).distance;
      final p = Paint()
        ..color = color
        ..strokeWidth = width;
      for (var i = 0; i < n; i++) {
        canvas.drawLine(a + dir * (i * 6), a + dir * (i * 6 + 3), p);
      }
    }

    switch (sign) {
      case _Sign.curve:
        final pts = [
          Offset(3, h * .68),
          Offset(w * .36, h * .3),
          Offset(w * .66, h * .56),
          Offset(w - 3, h * .22),
        ];
        final cols = [
          for (final b in const [0.0, 0.12, 0.3, 0.5])
            bonusColors ? chartColor(c, b) : c.media,
        ];
        final path = Path()..moveTo(pts[0].dx, pts[0].dy);
        for (var i = 1; i < pts.length; i++) {
          final a = pts[i - 1], b = pts[i], m = (a.dx + b.dx) / 2;
          path.cubicTo(m, a.dy, m, b.dy, b.dx, b.dy);
        }
        canvas.drawPath(
            path,
            Paint()
              ..shader = LinearGradient(colors: cols)
                  .createShader(Offset.zero & size)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      case _Sign.average:
        dashed(Offset(0, h * .3), Offset(w, h * .3),
            c.inkFaint.withValues(alpha: 0.9), 1.2);
      case _Sign.env:
        final p = Paint()
          ..color = c.advice
          ..strokeWidth = 1.4;
        canvas.drawLine(Offset(x, 3), Offset(x, h), p);
        canvas.drawCircle(Offset(x, 3), 2.6, p);
      case _Sign.cut:
        dashed(Offset(x, 14), Offset(x, h), c.inkFaint, 1.2);
      case _Sign.week:
        canvas.drawLine(
            Offset(x, 0),
            Offset(x, h * .7),
            Paint()
              // Piu' chiaro che nel grafico: qui deve potersi vedere.
              ..color = c.inkFaint.withValues(alpha: 0.5)
              ..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(_SignPainter old) =>
      old.sign != sign || old.c != c || old.bonusColors != bonusColors;
}
