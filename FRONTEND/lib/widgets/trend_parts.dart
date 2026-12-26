import 'package:flutter/material.dart';

import '../fx/haptics.dart';
import '../l10n/strings.dart';
import '../models/trend.dart';
import '../theme/way_theme.dart';
import 'day_chart.dart';

/// Pezzi condivisi fra Andamento e il dettaglio di un'abitudine.

/// Numero senza decimali inutili.
String trendNum(double v) {
  final r = double.parse(v.toStringAsFixed(1));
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

/// Grafico di un periodo intero: niente slider ne' scorrimento, i giorni per
/// punto li decide il periodo.
class PeriodChart extends StatelessWidget {
  const PeriodChart({
    super.key,
    required this.points,
    required this.format,
    this.color,
    this.guide,
    this.guideLabel,
  });

  final List<DayPoint> points;
  final String Function(double) format;
  final Color? color;
  final double? guide;
  final String? guideLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final level = trendLevel(points.length);
    final shown = (points.length / level).ceil();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ScrollDayChart(
        points: points,
        level: level,
        window: shown < 2 ? 2 : shown,
        color: color,
        guide: guide,
        guideLabel: guideLabel,
        format: format,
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
