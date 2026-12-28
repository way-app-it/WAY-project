import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme/way_theme.dart';

/// Anello della giornata: l'arco neon e' la base (abitudini fatte), il
/// pezzo che segue, in colore reward, e' la quota del bonus. Oltre il 100%
/// il bonus fa un secondo giro sopra il primo invece di essere tagliato.
/// L'arco e il numero si animano fino al nuovo valore.
class ProgressRing extends StatefulWidget {
  const ProgressRing(
      {super.key,
      required this.percent,
      this.size = 104,
      this.bonus = 0,
      this.ghost,
      this.mark,
      this.markColor});

  final int percent;

  /// Punti percentuali di [percent] che vengono dal bonus.
  final int bonus;
  final double size;

  /// "Potenziale": punteggio classico senza ruggine. Se > percent, l'anello
  /// continua sbiadito fin qui (quanto la ruggine ti sta trattenendo ORA).
  final int? ghost;

  /// Tacca di riferimento sull'anello, in %: in Oggi e' la media da superare.
  final int? mark;
  final Color? markColor;

  @override
  State<ProgressRing> createState() => _ProgressRingState();
}

/// Base e bonus si animano come DUE valori indipendenti, ciascuno dal punto
/// in cui si trova adesso. Prima il bonus era ricavato come quota del totale
/// animato con la proporzione NUOVA: quando cambiava il bonus la giunzione
/// base/bonus saltava al primo frame e un nuovo tap ripartiva da un valore
/// diverso da quello a schermo. Ora un cambio a meta' animazione riparte
/// esattamente da dove sei, senza scatti.
class _ProgressRingState extends State<ProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..addListener(() => setState(() {}));

  double _fromBase = 0, _fromBonus = 0;
  double _toBase = 0, _toBonus = 0;

  static (double, double) _split(ProgressRing w) {
    final bonus = w.bonus.clamp(0, w.percent < 0 ? 0 : w.percent).toDouble();
    return (w.percent - bonus, bonus);
  }

  double get _t => Curves.easeOutCubic.transform(_ctl.value);
  double get _base => _fromBase + (_toBase - _fromBase) * _t;
  double get _bonus => _fromBonus + (_toBonus - _fromBonus) * _t;

  @override
  void initState() {
    super.initState();
    final (b, x) = _split(widget);
    _toBase = b;
    _toBonus = x;
    _ctl.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations && _ctl.isAnimating) {
      _ctl.stop();
      _ctl.value = 1;
    }
  }

  @override
  void didUpdateWidget(ProgressRing old) {
    super.didUpdateWidget(old);
    final (nb, nx) = _split(widget);
    if (nb == _toBase && nx == _toBonus) return;
    _fromBase = _base;
    _fromBonus = _bonus;
    _toBase = nb;
    _toBonus = nx;
    if (MediaQuery.of(context).disableAnimations) {
      _ctl.value = 1;
    } else {
      _ctl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final base = _base, bonus = _bonus;
    final val = base + bonus;
    final size = widget.size;
    final ghost = widget.ghost;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size(size, size),
              painter: _RingPainter(
                percent: val,
                bonus: bonus,
                track: c.surface3,
                base: c.accent,
                overflow: c.media,
                ghost: (ghost != null && ghost > widget.percent)
                    ? ghost.toDouble()
                    : null,
                mark: widget.mark?.toDouble(),
                markColor: widget.markColor ?? c.inkSoft,
                halo: c.surface2,
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${val.round()}',
                style: WayFonts.display(
                  size: 27,
                  color: c.ink,
                  letterSpacing: -1.1,
                  height: 1,
                ).copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()]),
              ),
              const SizedBox(height: 3),
              Text(
                context.s.dayPctCaps,
                style: WayFonts.mono(
                    size: 9, color: c.inkFaint, letterSpacing: 1.2),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.percent,
    this.bonus = 0,
    required this.track,
    required this.base,
    required this.overflow,
    this.ghost,
    this.mark,
    this.markColor,
    required this.halo,
  });

  final double percent;

  /// Sfondo della card: contorno della tacca.
  final Color halo;
  final double bonus;
  final Color track;
  final Color base;
  final Color overflow;
  final double? ghost;
  final double? mark;
  final Color? markColor;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.085;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.width - stroke) / 2,
    );

    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(rect.center, rect.width / 2, trackPaint);

    const start = -math.pi / 2;
    final basePaint = Paint()
      ..color = base
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    final basePct = (percent - bonus).clamp(0, 100).toDouble();
    final bonusPaint = Paint()
      ..color = overflow
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    // Bonus sul primo giro (dietro la base, cosi' il cap tondo della base
    // resta sopra la giunzione).
    final firstEnd = percent.clamp(0, 100).toDouble();
    if (firstEnd > basePct) {
      canvas.drawArc(rect, start + basePct / 100 * 2 * math.pi,
          (firstEnd - basePct) / 100 * 2 * math.pi, false, bonusPaint);
    }
    final baseSweep = (basePct / 100) * 2 * math.pi;
    if (baseSweep > 0) canvas.drawArc(rect, start, baseSweep, false, basePaint);

    // Oltre il 100%: secondo giro, solo bonus.
    final extra = (percent - 100).clamp(0, 100);
    if (extra > 0) {
      canvas.drawArc(rect, start, (extra / 100) * 2 * math.pi, false, bonusPaint);
    }

    // "Potenziale": l'anello continua, sbiadito, dal punteggio reale fino al
    // classico (senza ruggine) = quanto la ruggine ti sta trattenendo ORA.
    final g = ghost;
    if (g != null && g > percent) {
      final p0 = percent.clamp(0, 100) / 100;
      final p1 = g.clamp(0, 100) / 100;
      final from = start + p0 * 2 * math.pi;
      final sweep = (p1 - p0) * 2 * math.pi;
      if (sweep > 0) {
        canvas.drawArc(
          rect,
          from,
          sweep,
          false,
          Paint()
            ..color = base.withValues(alpha: 0.26)
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.butt,
        );
      }
    }

    // Tacca di riferimento, con un bordo scuro che la stacca dall'arco.
    final m = mark;
    if (m != null) {
      final a = start + (m.clamp(0, 100) / 100) * 2 * math.pi;
      final ctr = rect.center;
      final outer = rect.width / 2 + stroke / 2 + 1.5;
      final inner = rect.width / 2 - stroke / 2 - 1.5;
      final p0 =
          Offset(ctr.dx + inner * math.cos(a), ctr.dy + inner * math.sin(a));
      final p1 =
          Offset(ctr.dx + outer * math.cos(a), ctr.dy + outer * math.sin(a));
      for (final (color, width) in [(halo, 6.5), (markColor ?? base, 2.8)]) {
        canvas.drawLine(
          p0,
          p1,
          Paint()
            ..color = color
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.percent != percent ||
      old.bonus != bonus ||
      old.base != base ||
      old.track != track ||
      old.ghost != ghost ||
      old.mark != mark;
}
