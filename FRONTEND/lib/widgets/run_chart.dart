import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models/sabus_scoring.dart';
import '../models/trend.dart';
import '../theme/way_theme.dart';
import 'trend_parts.dart';

/// La campana dell'astinenza, scorrevole verso le serie passate. Ferma su
/// oggi mostra la serie in corso: il tratto percorso e' pieno, il resto
/// spento, oggi e' il pallino e il picco la riga tratteggiata. Trascinando si
/// torna indietro: ogni serie chiusa e' la sua campana, interrotta dal
/// pallino rosso della ricaduta. Tocca un giorno per leggerlo.
class RunChart extends StatefulWidget {
  const RunChart({
    super.key,
    required this.days,
    required this.streak,
    required this.tau,
    required this.end,
  });

  /// Tutti i giorni con un esito ([TrendStats.abstinenceDays]).
  final List<RunDay> days;

  /// Giorni puliti della serie in corso: gli ultimi [streak] di [days].
  final int streak;
  final int tau, end;

  @override
  State<RunChart> createState() => _RunChartState();
}

/// Un giorno sull'asse: [u] = 0 e' l'inizio della serie in corso, i negativi
/// sono il passato. [n] = giorni puliti fin li' (0 = ricaduta).
typedef _Slot = ({int u, DateTime day, int n});

class _RunChartState extends State<RunChart>
    with SingleTickerProviderStateMixin {
  static const double _padX = 8, _height = 150;

  /// Giorni di cui si e' tornati indietro (0 = la serie in corso).
  double _scroll = 0;

  /// [_Slot.u] del giorno toccato.
  int? _sel;
  late List<_Slot> _slots = _build();

  late final AnimationController _glide = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 320))
    ..addListener(() {
      final a = _glideAnim;
      if (a != null) setState(() => _scroll = a.value.clamp(0.0, _maxScroll));
    });
  Animation<double>? _glideAnim;

  int get _span => math.max(1, widget.end);
  int get _now => widget.streak.clamp(0, _span);

  /// Fino all'inizio della prima serie.
  double get _maxScroll => _slots.isEmpty || _slots.first.u > 0
      ? 0
      : (1 - _slots.first.u).toDouble();

  List<_Slot> _build() {
    final days = widget.days;
    final past = math.max(0, days.length - widget.streak);
    final out = <_Slot>[];
    var n = 0;
    for (var i = 0; i < days.length; i++) {
      if (i == past) n = 0;
      n = days[i].clean ? n + 1 : 0;
      final u = i - past + 1;
      // Oltre la fine la campana non prosegue: resta il pallino di oggi.
      if (u >= _span && i < days.length - 1) continue;
      out.add((u: math.min(u, _span), day: days[i].day, n: n));
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    _glide; // creato subito: vedi ScrollDayChart.
  }

  @override
  void didUpdateWidget(RunChart old) {
    super.didUpdateWidget(old);
    _slots = _build();
    if (old.days.length != widget.days.length ||
        old.streak != widget.streak) {
      _sel = null;
    }
    _scroll = _scroll.clamp(0.0, _maxScroll);
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  void _scrollTo(double target) {
    final to = target.clamp(0.0, _maxScroll).toDouble();
    if (MediaQuery.of(context).disableAnimations) {
      setState(() => _scroll = to);
      return;
    }
    _glideAnim = Tween(begin: _scroll, end: to)
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(_glide);
    _glide.forward(from: 0);
  }

  void _tap(double x, double Function(num) xAt) {
    _Slot? best;
    for (final p in _slots) {
      if (best == null || (xAt(p.u) - x).abs() < (xAt(best.u) - x).abs()) {
        best = p;
      }
    }
    final hit = best == null || (xAt(best.u) - x).abs() > 28 ? null : best.u;
    setState(() => _sel = hit == _sel ? null : hit);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final seen = [
      for (final p in _slots)
        if (p.u >= _scroll * -1 - 0.5 && p.u <= _span - _scroll + 0.5) p,
    ];
    final thisYear = DateTime.now().year;
    String full(DateTime d) =>
        '${trendDay(s, d)}${seen.first.day.year == thisYear ? '' : ' ${d.year}'}';
    final range = seen.isEmpty
        ? ''
        : seen.length == 1
            ? full(seen.first.day)
            : '${full(seen.first.day)} – ${full(seen.last.day)}';
    _Slot? sel;
    for (final p in _slots) {
      if (p.u == _sel) sel = p;
    }
    return TapRegion(
      onTapOutside:
          _sel == null ? null : (_) => setState(() => _sel = null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 22,
          child: Row(children: [
            if (_maxScroll > 0)
              Icon(Icons.chevron_left_rounded,
                  size: 16,
                  color: _scroll < _maxScroll - 0.5
                      ? c.inkSoft
                      : c.inkFaint.withValues(alpha: 0.3)),
            Expanded(
              child: Text(range,
                  style: WayFonts.mono(size: 10, color: c.inkSoft)),
            ),
            if (_scroll >= 0.5)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _sel = null;
                  _scrollTo(0);
                },
                child: Row(children: [
                  Text(s.backToToday,
                      style: WayFonts.ui(
                          size: 11.5,
                          weight: FontWeight.w700,
                          color: c.accent)),
                  Icon(Icons.chevron_right_rounded,
                      size: 16, color: c.accent),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: s.bellChartLabel(widget.streak, widget.tau),
          excludeSemantics: true,
          child: SizedBox(
            height: _height,
            child: LayoutBuilder(builder: (context, box) {
              final step = (box.maxWidth - 2 * _padX) / _span;
              double xAt(num u) => _padX + (u + _scroll) * step;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                // Senza passato il gesto resta alla pagina.
                onHorizontalDragUpdate: _maxScroll == 0
                    ? null
                    : (d) => setState(() {
                          _glide.stop();
                          _sel = null;
                          _scroll = (_scroll + d.delta.dx / step)
                              .clamp(0.0, _maxScroll);
                        }),
                // Un colpo deciso prosegue per un tratto, poi si ferma su un
                // giorno intero.
                onHorizontalDragEnd: _maxScroll == 0
                    ? null
                    : (d) => _scrollTo(
                        (_scroll + (d.primaryVelocity ?? 0) * 0.15 / step)
                            .roundToDouble()),
                onTapUp: (d) => _tap(d.localPosition.dx, xAt),
                child: ClipRect(
                  child: CustomPaint(
                    size: Size(box.maxWidth, _height),
                    painter: _RunPainter(
                      slots: _slots,
                      now: _now,
                      tau: widget.tau,
                      span: _span,
                      xAt: xAt,
                      sel: sel,
                      selLabel: sel == null
                          ? ''
                          : '${trendDay(s, sel.day)} · '
                              '${sel.n == 0 ? s.dayBroken : s.cleanDays(sel.n)}',
                      todayLabel: s.bellToday(widget.streak),
                      peakLabel: s.bellPeak(widget.tau),
                      line: c.easy,
                      broken: c.hard,
                      rest: c.inkFaint.withValues(alpha: 0.5),
                      ink: c.ink,
                      faint: c.inkFaint,
                      surface: c.surface2,
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ]),
    );
  }
}

class _RunPainter extends CustomPainter {
  _RunPainter({
    required this.slots,
    required this.now,
    required this.tau,
    required this.span,
    required this.xAt,
    required this.sel,
    required this.selLabel,
    required this.todayLabel,
    required this.peakLabel,
    required this.line,
    required this.broken,
    required this.rest,
    required this.ink,
    required this.faint,
    required this.surface,
  });

  final List<_Slot> slots;

  /// Oggi, in giorni della serie in corso (al massimo [span]).
  final int now;
  final int tau, span;
  final double Function(num u) xAt;
  final _Slot? sel;
  final String selLabel, todayLabel, peakLabel;
  final Color line, broken, rest, ink, faint, surface;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 34.0, bottom = 20.0;
    final base = size.height - bottom;
    double yAt(double n) =>
        base - SabusScoring.bellShareAt(n, tau) * (base - top);

    // Campana dal giorno [a] al giorno [b] di una serie iniziata in [origin].
    Path curve(num origin, num a, num b) {
      final p = Path()..moveTo(xAt(origin + a), yAt(a.toDouble()));
      final n = math.max(8, math.min(60, ((b - a) * 4).ceil()));
      for (var i = 1; i <= n; i++) {
        final d = a + (b - a) * i / n;
        p.lineTo(xAt(origin + d), yAt(d));
      }
      return p;
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Serie passate, ognuna fino alla ricaduta.
    final past = [
      for (final p in slots)
        if (p.u <= 0) p,
    ];
    for (var i = 0; i < past.length; i++) {
      final p = past[i];
      final closes = i == past.length - 1 || past[i + 1].n <= p.n;
      if (p.n == 0 || !closes) continue;
      final path = curve(p.u - p.n, 0, p.n);
      if (i < past.length - 1) path.lineTo(xAt(p.u + 1), base);
      canvas.drawPath(path, stroke..color = line.withValues(alpha: 0.55));
    }

    // Serie in corso.
    canvas.drawPath(curve(0, 0, span), stroke..color = rest);
    if (now > 0) canvas.drawPath(curve(0, 0, now), stroke..color = line);

    final px = xAt(tau), py = yAt(tau.toDouble());
    final dash = Paint()
      ..color = faint.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (var y = py + 4; y < base; y += 7) {
      canvas.drawLine(Offset(px, y), Offset(px, y + 4), dash);
    }

    for (final p in past) {
      if (p.n > 0) continue;
      final o = Offset(xAt(p.u), base);
      canvas.drawCircle(o, 5, Paint()..color = surface);
      canvas.drawCircle(o, 3.5, Paint()..color = broken);
    }

    final dot = Offset(xAt(now), yAt(now.toDouble()));
    canvas.drawCircle(dot, 8, Paint()..color = surface);
    canvas.drawCircle(dot, 6, Paint()..color = ink);

    TextPainter text(String t, Color col) => TextPainter(
          text: TextSpan(text: t, style: WayFonts.mono(size: 11, color: col)),
          textDirection: TextDirection.ltr,
        )..layout();

    // [align]: 0 = il testo parte da x, 0.5 = centrato, 1 = finisce a x.
    // Il testo resta nel grafico finche' ci resta il suo punto.
    void label(String t, double x, double y, Color col, [double align = 0.5]) {
      if (x < 0 || x > size.width) return;
      final tp = text(t, col);
      tp.paint(
          canvas,
          Offset((x - tp.width * align).clamp(0.0, size.width - tp.width), y));
    }

    // Vicini al picco le due etichette si aprono ai lati per non coprirsi.
    // Mentre si legge un giorno lasciano il posto alla sua nuvola.
    if (sel == null) {
      if (now == tau) {
        label(todayLabel, px, 8, ink);
      } else if ((dot.dx - px).abs() < 90) {
        final before = now < tau;
        label(peakLabel, px, 8, faint, before ? 0 : 1);
        label(todayLabel, dot.dx, 8, ink, before ? 1 : 0);
      } else {
        label(peakLabel, px, 8, faint);
        label(todayLabel, dot.dx, dot.dy - 26, ink);
      }
    }

    label('0', xAt(0), base + 4, faint);
    label('$span', xAt(span), base + 4, faint);
    // Date delle ricadute, dalla piu' recente, dove c'e' posto.
    var free = xAt(0) - 12;
    for (final p in past.reversed) {
      if (p.n > 0 || p.u == 0) continue;
      final x = xAt(p.u);
      final tp = text('${p.day.day}/${p.day.month}', faint);
      if (x + tp.width / 2 > free || x < 0 || x > size.width) continue;
      final lx = math.max(0.0, x - tp.width / 2);
      if (lx + tp.width > free) continue;
      tp.paint(canvas, Offset(lx, base + 4));
      free = lx - 8;
    }

    final p = sel;
    if (p != null) {
      final x = xAt(p.u);
      final y = p.u == now && p.u > 0 ? dot.dy : yAt(p.n.toDouble());
      canvas.drawLine(
          Offset(x, 24),
          Offset(x, base),
          Paint()
            ..color = faint
            ..strokeWidth = 1);
      canvas.drawCircle(Offset(x, y), 5, Paint()..color = surface);
      canvas.drawCircle(
          Offset(x, y), 3.5, Paint()..color = p.n == 0 ? broken : line);
      final tp = text(selLabel, surface);
      final w = tp.width + 12;
      final left = (x - w / 2).clamp(0.0, math.max(0.0, size.width - w));
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(left.toDouble(), 0, w, tp.height + 8),
              const Radius.circular(6)),
          Paint()..color = ink);
      tp.paint(canvas, Offset(left + 6, 4));
    }
  }

  @override
  bool shouldRepaint(_RunPainter old) => true;
}
