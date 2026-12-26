import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/share_moment.dart';

/// Panorama stilizzato: notte nera, sole fluo, un paesaggio per risultato.
/// Colline per giornata e settimana, una strada per le serie, una montagna
/// per il level up, una cima con la bandiera per gli obiettivi.
/// Le misure sono pensate per un riquadro 360x640.
class SharePanorama extends CustomPainter {
  const SharePanorama(
      {required this.kind, required this.neon, required this.night});
  final ShareKind kind;
  final Color neon, night;

  Color _mix(double a) => Color.lerp(night, neon, a)!;

  @override
  void paint(Canvas canvas, Size z) {
    final w = z.width, h = z.height;
    final (sun, r) = switch (kind) {
      ShareKind.day => (Offset(w * .68, 196), 46.0),
      ShareKind.streak || ShareKind.clean => (Offset(w * .60, 226), 40.0),
      ShareKind.level => (Offset(w * .36, 168), 34.0),
      _ => (Offset(w * .30, 150), 28.0),
    };
    final all = Offset.zero & z;
    canvas.drawRect(
        all,
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [night, _mix(.05), _mix(.20), _mix(.05)],
              stops: const [0, .16, .44, .7]).createShader(all));
    // Stelle: posizioni fisse, cosi' l'immagine non cambia mai da sola.
    final rnd = math.Random(7);
    for (var i = 0; i < 46; i++) {
      final o = Offset(rnd.nextDouble() * w, rnd.nextDouble() * 190);
      if ((o - sun).distance < r * 2) continue;
      canvas.drawCircle(
          o,
          .5 + rnd.nextDouble() * .7,
          Paint()
            ..color = Colors.white
                .withValues(alpha: (.55 * (1 - o.dy / 210)).clamp(0, 1)));
    }
    final halo = Rect.fromCircle(center: sun, radius: r * 4.6);
    canvas.drawRect(
        halo,
        Paint()
          ..shader = RadialGradient(colors: [
            neon.withValues(alpha: .42),
            neon.withValues(alpha: .13),
            neon.withValues(alpha: 0)
          ], stops: const [
            .18,
            .5,
            1
          ]).createShader(halo));
    canvas.drawCircle(sun, r, Paint()..color = neon);

    void land(Path top, Color a, Color b, double y0, {double rim = 0}) {
      final p = Path.from(top)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
          p,
          Paint()
            ..shader = LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [a, b])
                .createShader(Rect.fromLTRB(0, y0, w, y0 + 170)));
      if (rim > 0) {
        // Bordo in luce dalla parte del sole.
        canvas.drawPath(
            top,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6
              ..shader = RadialGradient(colors: [
                neon.withValues(alpha: rim),
                neon.withValues(alpha: 0)
              ]).createShader(Rect.fromCircle(
                  center: Offset(sun.dx, y0 + 10), radius: 190)));
      }
    }

    Path hills(double y, double amp, double len, double ph) {
      final p = Path()
        ..moveTo(0, y + amp * math.sin(ph) + amp * .4 * math.sin(ph * 2.3));
      for (var x = 0.0; x <= w; x += 3) {
        p.lineTo(
            x,
            y +
                amp * math.sin(x / len + ph) +
                amp * .4 * math.sin(x / len * 2.1 + ph * 2.3));
      }
      return p
        ..lineTo(
            w,
            y +
                amp * math.sin(w / len + ph) +
                amp * .4 * math.sin(w / len * 2.1 + ph * 2.3));
    }

    Path poly(List<(double, double)> pts) {
      final p = Path()..moveTo(pts.first.$1 * w, pts.first.$2);
      for (final q in pts.skip(1)) {
        p.lineTo(q.$1 * w, q.$2);
      }
      return p;
    }

    void face(List<(double, double)> pts, double a) => canvas.drawPath(
        poly(pts)..close(),
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_mix(a), _mix(.03)])
              .createShader(
                  Rect.fromLTRB(0, pts.first.$2, w, pts.first.$2 + 190)));

    switch (kind) {
      case ShareKind.level:
        land(
            poly([
              (0, 262),
              (.12, 226),
              (.24, 254),
              (.40, 196),
              (.55, 246),
              (.8, 220),
              (1, 250)
            ]),
            _mix(.30),
            _mix(.1),
            196);
        land(
            poly([
              (0, 310),
              (.18, 276),
              (.36, 306),
              (.70, 128),
              (.86, 206),
              (.92, 194),
              (1, 226)
            ]),
            _mix(.10),
            _mix(.02),
            128);
        face([
          (.70, 128),
          (.36, 306),
          (.30, 420),
          (.62, 420),
          (.66, 300),
          (.61, 236),
          (.68, 196)
        ], .52);
        land(hills(352, 12, 88, 1.0), _mix(.07), night, 340);
      case ShareKind.goal:
        land(poly([(0, 236), (.2, 206), (.36, 244), (.6, 214), (1, 262)]),
            _mix(.26), _mix(.08), 206);
        land(poly([(0, 330), (.30, 290), (.66, 150), (.74, 172), (1, 282)]),
            _mix(.10), _mix(.02), 150);
        face([
          (.66, 150),
          (.30, 290),
          (.10, 420),
          (.60, 420),
          (.58, 310),
          (.64, 236),
          (.61, 200)
        ], .42);
        // Il sentiero e la bandiera in cima.
        final path = Path()
          ..moveTo(w * .93, 372)
          ..cubicTo(w * .70, 350, w * .98, 312, w * .84, 288)
          ..cubicTo(w * .66, 262, w * .86, 236, w * .72, 208)
          ..cubicTo(w * .66, 190, w * .70, 172, w * .66, 152);
        for (final m in path.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 11) {
            canvas.drawPath(
                m.extractPath(d, math.min(d + 5.5, m.length)),
                Paint()
                  ..color = neon
                  ..style = PaintingStyle.stroke
                  ..strokeCap = StrokeCap.round
                  ..strokeWidth = 2.6);
          }
        }
        final top = Offset(w * .66, 150);
        canvas.drawLine(
            top,
            top.translate(0, -34),
            Paint()
              ..color = Colors.white
              ..strokeWidth = 2.2
              ..strokeCap = StrokeCap.round);
        canvas.drawPath(
            Path()
              ..moveTo(top.dx + 1, top.dy - 34)
              ..lineTo(top.dx + 25, top.dy - 26)
              ..lineTo(top.dx + 1, top.dy - 17)
              ..close(),
            Paint()..color = neon);
        land(hills(376, 10, 80, 2.2), _mix(.07), night, 366);
      case ShareKind.streak || ShareKind.clean:
        land(hills(236, 12, 60, .4), _mix(.34), _mix(.14), 226);
        land(hills(262, 9, 74, 2.1), _mix(.17), _mix(.02), 254, rim: .7);
        // La strada del logo: dal primo piano all'orizzonte.
        final road = Path()
          ..moveTo(w * .605, 262)
          ..cubicTo(w * .50, 280, w * .86, 290, w * .80, 320)
          ..cubicTo(w * .74, 352, w * .50, 372, w * .66, 440)
          ..cubicTo(w * .74, 480, w * .86, 520, w * .84, 640)
          ..lineTo(w * 1.5, 640)
          ..cubicTo(w * 1.2, 500, w * .92, 450, w * .90, 420)
          ..cubicTo(w * .86, 372, w * 1.02, 352, w * .95, 316)
          ..cubicTo(w * .88, 284, w * .58, 280, w * .615, 262)
          ..close();
        canvas.drawPath(
            road,
            Paint()
              ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    neon,
                    neon.withValues(alpha: .8),
                    neon.withValues(alpha: .16),
                    neon.withValues(alpha: 0)
                  ],
                  stops: const [
                    0,
                    .18,
                    .42,
                    .62
                  ]).createShader(Rect.fromLTRB(0, 262, w, 640)));
      default:
        land(hills(222, 20, 52, 2.6), _mix(.40), _mix(.16), 206);
        land(hills(258, 22, 66, .6), _mix(.24), _mix(.08), 236, rim: .9);
        land(hills(300, 20, 58, 3.4), _mix(.12), _mix(.03), 280, rim: .5);
        land(hills(352, 14, 74, 1.2), _mix(.06), night, 338);
    }
  }

  @override
  bool shouldRepaint(SharePanorama old) =>
      old.kind != kind || old.neon != neon || old.night != night;
}
