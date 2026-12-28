import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../data/day_cache.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../theme/way_theme.dart';
import 'day_chart.dart';
import 'rust_bonus_card.dart';
import 'trend_parts.dart';

/// Giorni chiusi nella linea di Oggi: due settimane in poco spazio danno una
/// curva con piu' profondita' di una sola.
const int kGlanceDays = 14;

/// Punti degli ultimi [kGlanceDays] giorni chiusi piu' oggi, dal vivo: la linea finisce
/// sullo stesso punto del grafico di Andamento e si muove a ogni task.
/// Come negli altri grafici, i giorni senza dato non ci sono.
List<DayPoint> glancePoints(AppData data) {
  final today = Dates.today();
  final from = Dates.addDays(today, -kGlanceDays);
  final first = Dates.dayOf(data.firstLoggedDay);
  return buildDayPoints(
    first: first.isAfter(from) ? first : from,
    last: today,
    value: (d) => DayStatCache.of(data, d)?.points,
    tone: (d) => DayStatCache.of(data, d)?.bonus ?? 0,
  );
}

/// Media dei giorni chiusi. Oggi e' ancora in corso e la abbasserebbe: resta
/// fuori se non e' l'unico, come in Andamento.
double weekAverage(List<DayPoint> points) {
  final today = Dates.today();
  final closed = [
    for (final p in points)
      if (!Dates.sameDay(p.day, today)) p.value,
  ];
  final v = closed.isEmpty ? [for (final p in points) p.value] : closed;
  return v.fold(0.0, (a, b) => a + b) / v.length;
}

/// Riga con la media e la linea degli ultimi [kGlanceDays] giorni e di oggi, senza comandi: al
/// tocco apre Andamento. Servono almeno due punti per fare una linea.
class WeekGlance extends StatelessWidget {
  const WeekGlance({super.key, required this.points, required this.onTap})
      : assert(points.length > 1);

  final List<DayPoint> points;
  final VoidCallback onTap;

  static const double _minLine = 72;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final avg = trendNum(weekAverage(points));
    return Semantics(
      container: true,
      button: true,
      label: '${s.lastDays(kGlanceDays)}: $avg ${s.pointsPerDay}. ${s.navTrend}',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: LayoutBuilder(
            builder: (context, box) => Row(children: [
              // Il testo tiene la sua larghezza; col testo ingrandito va a
              // capo invece di mangiarsi la linea.
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: math.max(0, box.maxWidth - 44 - _minLine)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(s.lastDays(kGlanceDays),
                        style: WayFonts.ui(size: 12, color: c.inkFaint)),
                    const SizedBox(height: 2),
                    Text.rich(TextSpan(children: [
                      TextSpan(
                          text: avg,
                          style: WayFonts.display(size: 16, color: c.ink)),
                      TextSpan(
                          text: ' ${s.pointsPerDay}',
                          style: WayFonts.ui(size: 12, color: c.inkSoft)),
                    ])),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: SizedBox(
                  height: 60,
                  child: CustomPaint(
                    painter: _WeekLinePainter(
                      values: [for (final p in points) p.value],
                      colors: [for (final p in points) chartColor(c, p.tone)],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, size: 20, color: c.inkFaint),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Linea a 2 px con area sfumata, come nel grafico di Andamento.
class _WeekLinePainter extends CustomPainter {
  const _WeekLinePainter({required this.values, required this.colors});

  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final hi = values.reduce(math.max), lo = values.reduce(math.min);
    // La scala segue i dati, cosi' le oscillazioni si vedono; il minimo (15%
    // del giorno piu' alto) evita di gonfiare differenze da niente.
    final range = math.max(hi - lo, math.max(hi * 0.15, 1.0));
    final mid = (hi + lo) / 2;
    final pts = [
      for (var i = 0; i < values.length; i++)
        Offset(4 + (size.width - 8) * i / (values.length - 1),
            size.height / 2 - (values[i] - mid) / range * (size.height - 10)),
    ];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[math.max(0, i - 1)], p1 = pts[i], p2 = pts[i + 1];
      final p3 = pts[math.min(pts.length - 1, i + 2)];
      final a = p1 + (p2 - p0) / 6, b = p2 - (p3 - p1) / 6;
      path.cubicTo(a.dx, a.dy, b.dx, b.dy, p2.dx, p2.dy);
    }

    final rect = Offset.zero & size;
    Shader along(double alpha) => LinearGradient(
          colors: [for (final c in colors) c.withValues(alpha: alpha)],
        ).createShader(rect);
    final area = Path.from(path)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();
    canvas.saveLayer(rect, Paint());
    canvas.drawPath(area, Paint()..shader = along(0.16));
    canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF)],
          ).createShader(rect));
    canvas.restore();

    canvas.drawPath(
        path,
        Paint()
          ..shader = along(1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    canvas.drawCircle(pts.last, 3.2, Paint()..color = colors.last);
  }

  @override
  bool shouldRepaint(_WeekLinePainter old) =>
      !listEquals(old.values, values) || !listEquals(old.colors, colors);
}
