import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/share_moment.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import 'share_panorama.dart';

/// Sfondo dell'immagine: panorama disegnato, accento pieno, o una foto
/// dell'utente.
enum ShareStyle { scene, neon, photo }

class _Look {
  const _Look(this.fg, this.soft, this.strong, this.bonus, this.track);

  /// Testo, testo secondario, disegno, quota del bonus, parti spente.
  final Color fg, soft, strong, bonus, track;

  static _Look of(ShareStyle style, WayColors c) => switch (style) {
        ShareStyle.neon => _Look(
            c.accentInk,
            c.accentInk.withValues(alpha: 0.68),
            c.accentInk,
            const Color(0xFF6A3DF0),
            c.accentInk.withValues(alpha: 0.14)),
        ShareStyle.scene || ShareStyle.photo => _Look(
            Colors.white,
            Colors.white.withValues(alpha: 0.82),
            c.accent,
            c.media,
            Colors.white.withValues(alpha: 0.28)),
      };
}

/// L'immagine da condividere: 9:16, 360x640 punti (1080x1920 a 3x). I bordi
/// alto e basso restano liberi: li' le storie mettono i loro comandi.
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.moment,
    required this.style,
    this.photo,
    this.showPrivate = false,
  });

  static const size = Size(360, 640);

  final ShareMoment moment;
  final ShareStyle style;
  final ImageProvider? photo;
  final bool showPrivate;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final look = _Look.of(style, c);
    // Su panorama e foto lo sfondo resta in vista: testo in basso.
    final overlay = style != ShareStyle.neon;
    return MediaQuery.withNoTextScaling(
      child: SizedBox.fromSize(
        size: size,
        child: ColoredBox(
          color: style == ShareStyle.neon ? c.accent : c.canvas,
          child: Stack(fit: StackFit.expand, children: [
            if (style == ShareStyle.scene)
              CustomPaint(
                  painter: SharePanorama(
                      kind: moment.kind, neon: c.accent, night: c.canvas)),
            if (style == ShareStyle.photo && photo != null) ...[
              Image(image: photo!, fit: BoxFit.cover, gaplessPlayback: true),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x00000000),
                      Color(0x00000000),
                      Color(0xB3000000),
                      Color(0xD9000000),
                    ],
                    stops: [0, 0.32, 0.62, 1],
                  ),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(30, 80, 30, 84),
              child: overlay ? _overlay(look) : _poster(look),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _poster(_Look look) {
    final ring = moment.art is RingArt;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _eyebrow(look),
      const SizedBox(height: 6),
      _title(look, 31),
      const SizedBox(height: 22),
      Expanded(
        child: Center(
          child: ring
              ? AspectRatio(
                  aspectRatio: 1,
                  child: Stack(alignment: Alignment.center, children: [
                    Positioned.fill(child: _art(look)),
                    FractionallySizedBox(
                        widthFactor: 0.66,
                        child: FittedBox(
                            fit: BoxFit.scaleDown, child: _hero(look, 72))),
                  ]),
                )
              : _art(look),
        ),
      ),
      const SizedBox(height: 22),
      if (!ring) ...[
        _heroLine(look, 84),
        const SizedBox(height: 14),
      ],
      _statsRow(look),
      _footer(look),
    ]);
  }

  Widget _overlay(_Look look) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Spacer(),
        Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: moment.art is RingArt ? 78 : 150,
            height: 78,
            child: _art(look),
          ),
        ),
        const SizedBox(height: 16),
        _eyebrow(look),
        const SizedBox(height: 4),
        _title(look, 25),
        const SizedBox(height: 8),
        _heroLine(look, 66),
        const SizedBox(height: 12),
        _statsRow(look),
        _footer(look),
      ]);

  Widget _eyebrow(_Look look) => Text(moment.eyebrow,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style:
          WayFonts.ui(size: 14, weight: FontWeight.w700, color: look.soft));

  Widget _title(_Look look, double size) =>
      Text(moment.titleFor(showPrivate: showPrivate),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: WayFonts.display(
              size: size, color: look.fg, height: 1.08, letterSpacing: -1.1));

  Widget _hero(_Look look, double size) => Text(moment.hero,
      maxLines: 1,
      style: WayFonts.display(
          size: size, color: look.fg, height: 1, letterSpacing: -size * 0.05));

  Widget _heroLine(_Look look, double size) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            _hero(look, size),
            if (moment.unit.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(moment.unit,
                  style: WayFonts.ui(
                      size: 19, weight: FontWeight.w700, color: look.fg)),
            ],
          ],
        ),
      );

  Widget _statsRow(_Look look) {
    final stats = moment.statsFor(showPrivate: showPrivate);
    if (stats.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, (value, label)) in stats.indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value,
                    style: WayFonts.display(
                        size: 22, color: look.fg, letterSpacing: -0.6)),
              ),
              const SizedBox(height: 2),
              Text(label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: WayFonts.ui(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: look.soft,
                      height: 1.25)),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _footer(_Look look) => Row(children: [
        _Logo(color: look.strong, width: 40),
        const Spacer(),
        Text(ShareMoment.site,
            style: WayFonts.ui(
                size: 14, weight: FontWeight.w700, color: look.fg)),
      ]);

  Widget _art(_Look look) => switch (moment.art) {
        RingArt a => CustomPaint(painter: _RingPainter(a, look)),
        DotsArt a => CustomPaint(
            painter: _DotsPainter(a, look), size: Size.infinite),
        StairsArt a => CustomPaint(
            painter: _StairsPainter(a, look), size: Size.infinite),
        BarsArt a => CustomPaint(
            painter: _BarsPainter(a, look,
                labels: style == ShareStyle.neon),
            size: Size.infinite),
      };
}

/// La W ritagliata dal suo file (che ha molto margine intorno).
class _Logo extends StatelessWidget {
  const _Logo({required this.color, required this.width});
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    // Nel file da 512 la W occupa 412x208, centrata.
    final full = width * 512 / 412;
    return SizedBox(
      width: width,
      height: width * 208 / 412,
      child: OverflowBox(
        maxWidth: full,
        maxHeight: full,
        child: Image.asset('assets/icon/logo_w.png',
            width: full,
            height: full,
            color: color,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true),
      ),
    );
  }
}

abstract class _ArtPainter<A extends ShareArt> extends CustomPainter {
  const _ArtPainter(this.art, this.look);
  final A art;
  final _Look look;

  @override
  bool shouldRepaint(_ArtPainter<A> old) =>
      old.art != art || old.look.strong != look.strong;
}

class _RingPainter extends _ArtPainter<RingArt> {
  const _RingPainter(super.art, super.look);

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final w = side * 0.105;
    final rect = Rect.fromCircle(
        center: size.center(Offset.zero), radius: (side - w) / 2);
    Paint pen(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    void arc(double from, double to, Color color) {
      if (to <= from) return;
      canvas.drawArc(rect, -math.pi / 2 + from / 100 * 2 * math.pi,
          (to - from) / 100 * 2 * math.pi, false, pen(color));
    }

    canvas.drawCircle(rect.center, rect.width / 2, pen(look.track));
    // Come l'anello della Home: prima il bonus, la base gli sta sopra, e
    // oltre il 100% parte un secondo giro.
    final base = (art.percent - art.bonus).clamp(0.0, 100.0);
    arc(base, art.percent.clamp(0.0, 100.0), look.bonus);
    arc(0, base, look.strong);
    arc(0, (art.percent - 100).clamp(0.0, 100.0), look.bonus);
  }
}

class _DotsPainter extends _ArtPainter<DotsArt> {
  const _DotsPainter(super.art, super.look);

  @override
  void paint(Canvas canvas, Size size) {
    const cols = 7;
    final rows = art.total ~/ cols;
    final cell = math.min(size.width / cols, size.height / rows);
    final top = (size.height - cell * rows) / 2;
    final r = cell * 0.4;
    for (var i = 0; i < art.total; i++) {
      final o = Offset(
          cell * (i % cols) + r, top + cell * (i ~/ cols) + cell / 2);
      canvas.drawCircle(
          o, r, Paint()..color = i < art.filled ? look.strong : look.track);
    }
  }
}

class _StairsPainter extends _ArtPainter<StairsArt> {
  const _StairsPainter(super.art, super.look);

  @override
  void paint(Canvas canvas, Size size) {
    // Un gradino per livello; ai livelli alti si vedono gli ultimi otto.
    final n = art.level.clamp(2, 8);
    final gap = size.width * 0.022;
    final w = (size.width - gap * (n - 1)) / n;
    for (var i = 0; i < n; i++) {
      final h = size.height * (0.16 + 0.84 * (i + 1) / n);
      final last = i == n - 1;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(i * (w + gap), size.height - h, w, h),
            Radius.circular(math.min(12, w * 0.22))),
        Paint()..color = last ? look.strong : look.track,
      );
    }
  }
}

class _BarsPainter extends _ArtPainter<BarsArt> {
  const _BarsPainter(super.art, super.look, {required this.labels});
  final bool labels;

  @override
  void paint(Canvas canvas, Size size) {
    final foot = labels ? 26.0 : 0.0;
    final h = size.height - foot;
    final top =
        art.values.whereType<double>().fold(100.0, math.max);
    final gap = size.width * 0.035;
    final w = (size.width - gap * 6) / 7;
    for (var i = 0; i < 7; i++) {
      final v = art.values[i];
      final x = i * (w + gap);
      final bar = v == null ? w * 0.3 : math.max(w * 0.3, h * v / top);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, h - bar, w, bar),
            Radius.circular(math.min(10, w * 0.28))),
        Paint()..color = v == null ? look.track : look.strong,
      );
      if (!labels) continue;
      final tp = TextPainter(
        text: TextSpan(
            text: art.labels[i],
            style: WayFonts.ui(
                size: 13, weight: FontWeight.w700, color: look.soft)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + (w - tp.width) / 2, h + 7));
    }
  }
}
