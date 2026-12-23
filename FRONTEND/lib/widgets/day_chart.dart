import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../theme/way_theme.dart';

/// Un giorno CON dato nel grafico scorrevole. I giorni senza dato non ci
/// sono proprio: [cutBefore] dice quanti ne sono stati tolti subito prima di
/// questo punto, e il grafico lo segna con un taglio verticale.
///
/// [envChange] e' il nome dell'ambiente in cui si entra con questo punto,
/// quando e' diverso da quello del punto precedente: il grafico lo segna con
/// una linea verticale, cosi' un salto nel trend ha il suo contesto.
class DayPoint {
  const DayPoint(this.day, this.value,
      {this.color, this.cutBefore = 0, this.envChange});
  final DateTime day;
  final double value;
  final Color? color;
  final int cutBefore;
  final String? envChange;
}

/// Costruisce i punti da [first] a [last]: tiene solo i giorni per cui
/// [value] da' un numero, e conta come taglio i giorni [expected] rimasti
/// senza dato (quelli non previsti, es. fuori dai giorni della task, non
/// sono un buco e non generano taglio). [last] (oggi) entra solo se ha dato.
///
/// [env] da' l'ambiente di un giorno (chiave + nome da mostrare; null se non
/// noto): quando cambia fra due punti con dato consecutivi, il secondo porta
/// [DayPoint.envChange]. Un giorno con ambiente non noto non segna nulla.
List<DayPoint> buildDayPoints({
  required DateTime first,
  required DateTime last,
  required double? Function(DateTime) value,
  bool Function(DateTime)? expected,
  Color? Function(DateTime, double)? color,
  ({String key, String label})? Function(DateTime)? env,
  int maxDays = 400,
}) {
  var d = Dates.dayOf(first);
  final end = Dates.dayOf(last);
  final floor = Dates.addDays(end, -maxDays);
  if (d.isBefore(floor)) d = floor;
  final out = <DayPoint>[];
  var cut = 0;
  String? prevEnv;
  while (!d.isAfter(end)) {
    final v = value(d);
    if (v != null) {
      final e = env?.call(d);
      final changed =
          e != null && prevEnv != null && out.isNotEmpty && e.key != prevEnv;
      out.add(DayPoint(d, v,
          color: color?.call(d, v),
          cutBefore: out.isEmpty ? 0 : cut,
          envChange: changed ? e.label : null));
      prevEnv = e?.key;
      cut = 0;
    } else if (expected == null || expected(d)) {
      cut++;
    }
    d = Dates.addDays(d, 1);
  }
  return out;
}

/// Punti a schermo nel grafico (40 giorni a un giorno per punto).
const int kChartWindow = 40;

/// Livelli di aggregazione (giorni con dato per punto) offerti dallo slider.
const List<int> kAggLevels = [1, 2, 3, 5, 7, 14, 30, 60, 90];

/// Un punto del grafico a un livello di aggregazione: media di [size] giorni
/// con dato consecutivi. Gli offset contano i giorni con dato dall'ultimo
/// (0 = il piu' recente), cosi' i giorni esclusi non occupano spazio.
class _Bucket {
  _Bucket(this.start, this.end, this.value, this.color, this.first, this.last,
      [this.envChange]);
  final int start, end; // offset inclusi (start <= end)
  final double value;
  final Color? color;
  final DateTime first, last;

  /// Ultimo ambiente in cui si entra dentro il punto (null se nessun cambio).
  final String? envChange;
  double get center => (start + end) / 2;
}

/// Grafico a linea con FINESTRA FISSA di [window] punti, scorrevole in
/// orizzontale verso il passato. Lo slider sotto il grafico aggrega: ogni
/// punto diventa la media di 1, 2, 3, 5, 7, 14, 30... giorni con dato, cosi'
/// si "comprime" lo storico mantenendo la stessa densita' di punti. Il
/// passaggio fra due livelli e' continuo: i punti fini scivolano dentro il
/// punto aggregato che li contiene mentre la scala orizzontale si allarga.
/// I giorni senza dato sono esclusi e segnati da un taglio tratteggiato.
///
/// Gesti: trascina per scorrere; tocca un punto per leggerne il valore;
/// tocca ovunque altrove per chiudere la nuvola.
class ScrollDayChart extends StatefulWidget {
  const ScrollDayChart({
    super.key,
    required this.points,
    this.window = kChartWindow,
    this.height = 140,
    this.guide,
    this.guideLabel,
    this.format,
    this.color,
    this.onWindowChanged,
    this.emptyLabel,
    this.fixedScale = false,
    this.aggregate = true,
    this.level,
  });

  final List<DayPoint> points;
  final int window;
  final double height;
  final double? guide;
  final String? guideLabel;
  final String Function(double v)? format;
  final Color? color;

  /// Indici [start, end] (inclusi) dei giorni visibili, per riassunti esterni.
  final void Function(int start, int end)? onWindowChanged;
  final String? emptyLabel;

  /// Scala Y da 0 al massimo di TUTTO lo storico (al livello corrente),
  /// uguale mentre scorri: serve a confrontare periodi lontani.
  final bool fixedScale;

  /// Mostra lo slider di aggregazione (se lo storico e' piu' lungo della
  /// finestra).
  final bool aggregate;

  /// Giorni con dato per punto, fissi: niente slider (Andamento, dove il
  /// livello lo decide il periodo scelto). Null = lo sceglie lo slider.
  final int? level;

  @override
  State<ScrollDayChart> createState() => _ScrollDayChartState();
}

class _ScrollDayChartState extends State<ScrollDayChart>
    with SingleTickerProviderStateMixin {
  /// Scorrimento in giorni con dato dal bordo destro (0 = ultimo a destra).
  double _scroll = 0;

  /// Livello continuo: indice in [_levels] con parte frazionaria durante
  /// il passaggio fra due livelli.
  double _lv = 0;
  int? _sel;
  int _lastStart = -1, _lastEnd = -1;
  final Map<int, List<_Bucket>> _cache = {};

  late final AnimationController _snap = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 260))
    ..addListener(() {
      final a = _snapAnim;
      if (a != null) setState(() => _setLevel(a.value));
    });
  Animation<double>? _snapAnim;

  int get _n => widget.points.length;

  /// Livelli utili: fino al primo che fa stare tutto lo storico in una
  /// finestra.
  List<int> get _levels {
    final fixed = widget.level;
    if (fixed != null) return [fixed];
    final out = <int>[];
    for (final l in kAggLevels) {
      out.add(l);
      if ((_n / l).ceil() <= widget.window) break;
    }
    return out;
  }

  @override
  void didUpdateWidget(ScrollDayChart old) {
    super.didUpdateWidget(old);
    if (!identical(old.points, widget.points)) {
      _cache.clear();
      if (old.points.length != widget.points.length) _sel = null;
      final maxLv = (_levels.length - 1).toDouble();
      if (_lv > maxLv) _lv = maxLv;
      _scroll = _scroll.clamp(0.0, _maxScroll);
    }
  }

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  List<_Bucket> _buckets(int size) => _cache.putIfAbsent(size, () {
        final out = <_Bucket>[];
        final pts = widget.points;
        for (var start = 0; start < _n; start += size) {
          final end = math.min(start + size - 1, _n - 1);
          var sum = 0.0;
          Color? col;
          var k = 0;
          String? env;
          for (var o = start; o <= end; o++) {
            final p = pts[_n - 1 - o];
            sum += p.value;
            k++;
            // Offset crescente = piu' vecchio: tiene il cambio piu' recente.
            env ??= p.envChange;
            final pc = p.color;
            if (pc != null) {
              col = col == null ? pc : Color.lerp(col, pc, 1 / k);
            }
          }
          out.add(_Bucket(start, end, sum / k, col, pts[_n - 1 - end].day,
              pts[_n - 1 - start].day, env));
        }
        return out;
      });

  // ---- livello continuo ----
  int get _i1 => _lv.floor().clamp(0, _levels.length - 1);
  int get _i2 => _lv.ceil().clamp(0, _levels.length - 1);
  double get _frac => _lv - _lv.floor();
  int get _l1 => _levels[_i1];
  int get _l2 => _levels[_i2];

  /// Giorni per punto, continuo (geometrico fra i due livelli).
  double get _per =>
      _i1 == _i2 ? _l1.toDouble() : _l1 * math.pow(_l2 / _l1, _frac).toDouble();

  double get _maxScroll =>
      math.max(0.0, _n - widget.window * _per).toDouble();

  void _setLevel(double v) {
    // Il bordo destro resta fermo: lo storico si comprime verso sinistra.
    _lv = v.clamp(0.0, (_levels.length - 1).toDouble());
    _scroll = _scroll.clamp(0.0, _maxScroll);
    _sel = null;
  }

  void _snapTo(double target) {
    if (MediaQuery.of(context).disableAnimations) {
      setState(() => _setLevel(target));
      return;
    }
    _snapAnim = Tween(begin: _lv, end: target)
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(_snap);
    _snap.forward(from: 0);
  }

  (int, int) _visibleRaw() {
    if (_n == 0) return (0, -1);
    final per = _per;
    final newest = _scroll.floor().clamp(0, _n - 1);
    final oldest =
        (_scroll + widget.window * per - 1).ceil().clamp(0, _n - 1);
    return (_n - 1 - oldest, _n - 1 - newest);
  }

  void _notify() {
    final cb = widget.onWindowChanged;
    if (cb == null) return;
    final (s, e) = _visibleRaw();
    if (s == _lastStart && e == _lastEnd) return;
    _lastStart = s;
    _lastEnd = e;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) cb(s, e);
    });
  }

  void _jumpToLatest() => setState(() {
        _scroll = 0;
        _sel = null;
      });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final line = widget.color ?? c.accent;
    final fmt = widget.format ??
        ((v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1));
    _notify();
    final (vs, ve) = _visibleRaw();
    final months = s.months;
    String day(DateTime d) =>
        '${d.day} ${months[d.month - 1].substring(0, 3).toLowerCase()}';
    String rangeText() {
      if (_n == 0) return '';
      final a = widget.points[vs].day, b = widget.points[ve].day;
      return a == b ? day(a) : '${day(a)} – ${day(b)}';
    }

    final atLatest = _scroll < 0.5;
    final levels = _levels;
    final showSlider = widget.aggregate && levels.length > 1;
    final nearest = levels[_lv.round().clamp(0, levels.length - 1)];
    const labelH = 18.0;
    return TapRegion(
      onTapOutside: _sel == null ? null : (_) => setState(() => _sel = null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                child: Text(rangeText(),
                    style: WayFonts.mono(size: 10, color: c.inkSoft)),
              ),
              if (!atLatest)
                GestureDetector(
                  onTap: _jumpToLatest,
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
          SizedBox(
            height: widget.height + labelH,
            child: _n == 0
                ? Center(
                    child: Text(widget.emptyLabel ?? '',
                        style: WayFonts.mono(size: 10, color: c.inkFaint)))
                : LayoutBuilder(builder: (context, cons) {
                    final w = cons.maxWidth;
                    final per = _per;
                    final step = (w - 8) / ((widget.window - 1) * per);
                    double xAt(double o) =>
                        w - 4 - (o - _scroll - (per - 1) / 2) * step;
                    final settled = _i1 == _i2 || _frac == 0;
                    final cur = _buckets(_l1);
                    int? nearestAt(double x) {
                      var best = -1;
                      var bd = double.infinity;
                      for (var i = 0; i < cur.length; i++) {
                        final d = (xAt(cur[i].center) - x).abs();
                        if (d < bd) {
                          bd = d;
                          best = i;
                        }
                      }
                      return best < 0 || bd > 28 ? null : best;
                    }

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (d) => setState(() {
                        _sel = null;
                        _scroll = (_scroll + d.delta.dx / step)
                            .clamp(0.0, _maxScroll);
                      }),
                      onHorizontalDragEnd: (d) => setState(() {
                        // Un colpo deciso scorre qualche punto in piu', poi
                        // aggancia al punto.
                        final v = d.primaryVelocity ?? 0;
                        final p = _per;
                        final target = _scroll + v / 900 * p;
                        _scroll = ((target / p).roundToDouble() * p)
                            .clamp(0.0, _maxScroll);
                      }),
                      onTapUp: (d) {
                        if (!settled) return;
                        final i = nearestAt(d.localPosition.dx);
                        setState(() => _sel = (i == null || _sel == i) ? null : i);
                      },
                      child: ClipRect(
                        child: CustomPaint(
                          size: Size(w, widget.height + labelH),
                          painter: _DayChartPainter(
                            points: widget.points,
                            fine: _buckets(_l1),
                            coarse: _buckets(_l2),
                            l1: _l1,
                            l2: _l2,
                            morph: _i1 == _i2
                                ? 0
                                : Curves.easeInOut.transform(_frac),
                            xAt: xAt,
                            chartH: widget.height,
                            guide: widget.guide,
                            guideLabel: widget.guideLabel,
                            sel: settled ? _sel : null,
                            fixedScale: widget.fixedScale,
                            fmt: fmt,
                            cutLabel: s.daysCut,
                            months: months,
                            line: line,
                            env: c.advice,
                            grid: c.line,
                            // In Andamento la guida e' il confronto: va letta.
                            guideLine: widget.level == null
                                ? c.line
                                : c.inkFaint.withValues(alpha: 0.55),
                            surface: c.surface,
                            ink: c.ink,
                            faint: c.inkFaint,
                          ),
                        ),
                      ),
                    );
                  }),
          ),
          if (showSlider) ...[
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.unfold_less_rounded,
                  size: 15,
                  color: c.inkFaint,
                  semanticLabel: null),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    activeTrackColor: line.withValues(alpha: 0.7),
                    inactiveTrackColor: c.surface3,
                    thumbColor: line,
                    overlayColor: line.withValues(alpha: 0.12),
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 7),
                    tickMarkShape:
                        const RoundSliderTickMarkShape(tickMarkRadius: 1.5),
                    activeTickMarkColor: c.surface,
                    inactiveTickMarkColor: c.inkFaint.withValues(alpha: 0.5),
                  ),
                  child: Slider(
                    value: _lv,
                    min: 0,
                    max: (levels.length - 1).toDouble(),
                    semanticFormatterCallback: (_) => s.perPoint(nearest),
                    onChangeStart: (_) => _snap.stop(),
                    onChanged: (v) => setState(() => _setLevel(v)),
                    onChangeEnd: (v) => _snapTo(v.roundToDouble()),
                  ),
                ),
              ),
              SizedBox(
                width: 96,
                child: Text(s.perPoint(nearest),
                    maxLines: 1,
                    textAlign: TextAlign.right,
                    style: WayFonts.mono(size: 9.5, color: c.inkSoft)),
              ),
            ]),
          ],
        ],
      ),
    );
  }
}

class _DayChartPainter extends CustomPainter {
  _DayChartPainter({
    required this.points,
    required this.fine,
    required this.coarse,
    required this.l1,
    required this.l2,
    required this.morph,
    required this.xAt,
    required this.chartH,
    required this.guide,
    required this.guideLabel,
    required this.sel,
    required this.fixedScale,
    required this.fmt,
    required this.cutLabel,
    required this.months,
    required this.line,
    required this.env,
    required this.grid,
    required this.guideLine,
    required this.surface,
    required this.ink,
    required this.faint,
  });

  final List<DayPoint> points;
  final List<_Bucket> fine, coarse;
  final int l1, l2;

  /// 0 = livello fine, 1 = livello aggregato (i fini sono collassati).
  final double morph;
  final double Function(double offset) xAt;
  final double chartH;
  final double? guide;
  final String? guideLabel;
  final int? sel;
  final bool fixedScale;
  final String Function(double) fmt;
  final String Function(int) cutLabel;
  final List<String> months;
  final Color line, env, grid, guideLine, surface, ink, faint;

  @override
  void paint(Canvas canvas, Size size) {
    const padTop = 12.0, padBottom = 4.0;
    final h = chartH - padTop - padBottom;
    final n = points.length;
    final e = morph;

    // Ogni punto fine resta al suo posto sull'asse e il suo valore scivola
    // sulla linea dell'aggregato (interpolata fra i centri dei punti
    // aggregati). A fine passaggio la linea fine coincide con quella
    // aggregata, quindi il cambio di livello non fa scatti; intanto la scala
    // orizzontale si allarga in modo continuo.
    double coarseAt(double o) {
      if (coarse.isEmpty) return 0;
      if (o <= coarse.first.center) return coarse.first.value;
      if (o >= coarse.last.center) return coarse.last.value;
      var k = (o / l2).floor().clamp(0, coarse.length - 2);
      while (k > 0 && coarse[k].center > o) {
        k--;
      }
      while (k < coarse.length - 2 && coarse[k + 1].center < o) {
        k++;
      }
      final a = coarse[k], b = coarse[k + 1];
      final f = (o - a.center) / (b.center - a.center);
      return a.value + (b.value - a.value) * f.clamp(0.0, 1.0);
    }

    Color? coarseColorAt(double o) {
      if (coarse.isEmpty) return null;
      final k = (o / l2).floor().clamp(0, coarse.length - 1);
      return coarse[k].color;
    }

    final pos = <(double, double, Color?)>[];
    for (final b in fine) {
      if (e <= 0 || identical(fine, coarse)) {
        pos.add((b.center, b.value, b.color));
        continue;
      }
      pos.add((
        b.center,
        b.value + (coarseAt(b.center) - b.value) * e,
        Color.lerp(b.color ?? line, coarseColorAt(b.center) ?? line, e),
      ));
    }

    // Scala Y.
    double lo = double.infinity, hi = -double.infinity;
    if (fixedScale) {
      double mx(List<_Bucket> bs) =>
          bs.fold(0.0, (m, b) => b.value > m ? b.value : m);
      lo = 0;
      hi = mx(fine) + (mx(coarse) - mx(fine)) * e;
    } else {
      for (final p in pos) {
        final x = xAt(p.$1);
        if (x < -40 || x > size.width + 40) continue;
        if (p.$2 < lo) lo = p.$2;
        if (p.$2 > hi) hi = p.$2;
      }
      if (lo == double.infinity) {
        lo = 0;
        hi = 1;
      }
    }
    final g = guide;
    if (g != null) {
      if (g < lo) lo = g;
      if (g > hi) hi = g;
    }
    double yMin, yMax;
    if ((hi - lo).abs() < 1e-9) {
      yMin = lo - 1;
      yMax = hi + 1;
    } else if (fixedScale) {
      yMin = 0;
      yMax = hi * 1.12;
    } else {
      final m = (hi - lo) * 0.15;
      yMin = lo - m;
      yMax = hi + m;
    }
    double yAt(double v) => padTop + h - ((v - yMin) / (yMax - yMin)) * h;

    // Inizio settimana (solo a un giorno per punto): filo leggerissimo.
    if (l1 == 1 && e < 1) {
      final weekPaint = Paint()
        ..color = grid.withValues(alpha: 0.35 * (1 - e))
        ..strokeWidth = 1;
      for (var j = 0; j < n; j++) {
        if (points[j].day.weekday == DateTime.monday &&
            points[j].cutBefore == 0) {
          final x = xAt(n - 1 - j + 0.5);
          canvas.drawLine(Offset(x, padTop), Offset(x, padTop + h), weekPaint);
        }
      }
    }

    if (g != null) {
      final gy = yAt(g);
      final gp = Paint()
        ..color = guideLine
        ..strokeWidth = 1;
      var gx = 0.0;
      while (gx < size.width) {
        canvas.drawLine(Offset(gx, gy), Offset(gx + 3, gy), gp);
        gx += 6;
      }
    }

    // Linea continua (i giorni esclusi non occupano spazio; il taglio e'
    // segnato sotto). Disegnata dal piu' vecchio al piu' recente.
    final pts = <Offset>[];
    final cols = <Color>[];
    for (var i = pos.length - 1; i >= 0; i--) {
      pts.add(Offset(xAt(pos[i].$1), yAt(pos[i].$2)));
      cols.add(pos[i].$3 ?? line);
    }
    if (pts.isNotEmpty) {
      final rect = Rect.fromLTRB(pts.first.dx, 0,
          pts.last.dx + (pts.length == 1 ? 1 : 0), size.height);
      Shader? shader(double a) {
        if (pts.length < 2 || (rect.width).abs() < 1e-6) return null;
        final span = pts.last.dx - pts.first.dx;
        return LinearGradient(
          colors: [for (final c in cols) c.withValues(alpha: a)],
          stops: [
            for (final p in pts)
              ((p.dx - pts.first.dx) / span).clamp(0.0, 1.0)
          ],
        ).createShader(rect);
      }

      final path = Path();
      _smooth(path, pts);
      final fill = Path()
        ..addPath(path, Offset.zero)
        ..lineTo(pts.last.dx, padTop + h)
        ..lineTo(pts.first.dx, padTop + h)
        ..close();
      canvas.drawPath(
          fill,
          Paint()
            ..shader = shader(0.12)
            ..color = line.withValues(alpha: 0.12));
      canvas.drawPath(
          path,
          Paint()
            ..shader = shader(1)
            ..color = line
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      // Pallini: quelli fini svaniscono, quelli aggregati compaiono.
      final fineA = identical(fine, coarse) ? 1.0 : 1 - e;
      if (fineA > 0.02) {
        for (var k = 0; k < pts.length; k++) {
          final x = pts[k].dx;
          if (x < -6 || x > size.width + 6) continue;
          canvas.drawCircle(pts[k], 2.2,
              Paint()..color = cols[k].withValues(alpha: fineA));
        }
      }
      if (!identical(fine, coarse) && e > 0.02) {
        for (final b in coarse) {
          final x = xAt(b.center);
          if (x < -6 || x > size.width + 6) continue;
          canvas.drawCircle(Offset(x, yAt(b.value)), 2.2,
              Paint()..color = (b.color ?? line).withValues(alpha: e));
        }
      }
    }

    // Tagli: tratteggio verticale fra i due giorni con dato + giorni esclusi.
    final cutPaint = Paint()
      ..color = faint.withValues(alpha: 0.7)
      ..strokeWidth = 1.2;
    var lastLabelX = double.infinity;
    for (var j = n - 1; j >= 1; j--) {
      final cut = points[j].cutBefore;
      if (cut <= 0) continue;
      final x = xAt(n - 1 - j + 0.5);
      if (x < -10 || x > size.width + 10) continue;
      var y = padTop + 10;
      while (y < padTop + h) {
        canvas.drawLine(
            Offset(x, y), Offset(x, (y + 3).clamp(0, padTop + h)), cutPaint);
        y += 6;
      }
      if (lastLabelX - x < 26) continue;
      lastLabelX = x;
      final tp = _tp(cutLabel(cut), faint, 8, FontWeight.w700);
      canvas.drawRect(
          Rect.fromLTWH(
              x - tp.width / 2 - 2, padTop - 2, tp.width + 4, tp.height + 2),
          Paint()..color = surface);
      tp.paint(canvas, Offset(x - tp.width / 2, padTop - 1));
    }

    // Cambi d'ambiente: linea continua fra i due giorni con dato e, in basso
    // a destra della linea, il nome dell'ambiente in cui si entra.
    final envPaint = Paint()
      ..color = env.withValues(alpha: 0.75)
      ..strokeWidth = 1.4;
    var envLabelX = double.infinity;
    for (var j = n - 1; j >= 1; j--) {
      final name = points[j].envChange;
      if (name == null) continue;
      final x = xAt(n - 1 - j + 0.5);
      if (x < -60 || x > size.width + 10) continue;
      canvas.drawLine(Offset(x, padTop + 10), Offset(x, padTop + h), envPaint);
      canvas.drawCircle(Offset(x, padTop + 10), 2.6, Paint()..color = env);
      final label = name.length > 12 ? '${name.substring(0, 11)}…' : name;
      final tp = _tp(label, env, 8, FontWeight.w700);
      final lx = math.min(x + 3, size.width - tp.width - 2);
      if (lx + tp.width + 4 > envLabelX) continue;
      envLabelX = lx;
      final ly = padTop + h - tp.height - 1;
      canvas.drawRect(
          Rect.fromLTWH(lx - 1, ly - 1, tp.width + 3, tp.height + 2),
          Paint()..color = surface.withValues(alpha: 0.85));
      tp.paint(canvas, Offset(lx, ly));
    }

    // Etichetta della guida (dopo i tagli, cosi' resta leggibile).
    if (g != null && guideLabel != null) {
      final gy = yAt(g);
      final tp = _tp(guideLabel!, faint, 8.5, FontWeight.w700);
      final lx = size.width - tp.width;
      final ly = (gy - tp.height - 2).clamp(0.0, chartH - tp.height);
      canvas.drawRect(
          Rect.fromLTWH(lx - 3, ly - 1, tp.width + 4, tp.height + 2),
          Paint()..color = surface);
      tp.paint(canvas, Offset(lx, ly));
    }

    // Etichette: quelle del livello fine sfumano, quelle dell'aggregato
    // compaiono; una ogni ~24 px.
    void labels(List<_Bucket> bs, int size1, double alpha) {
      if (alpha <= 0.02) return;
      var lastX = double.infinity;
      for (final b in bs) {
        final x = xAt(b.center);
        if (x < -10 || x > size.width + 10) continue;
        final d = b.last;
        final txt = size1 == 1
            ? '${d.day}'
            : (size1 >= 30
                ? months[d.month - 1].substring(0, 3).toLowerCase()
                : '${d.day}/${d.month}');
        final tp = _tp(txt, faint.withValues(alpha: alpha), 8.5,
            FontWeight.w500);
        final lx = (x - tp.width / 2).clamp(0.0, size.width - tp.width);
        if (lx + tp.width + 6 > lastX) continue;
        lastX = lx;
        tp.paint(canvas, Offset(lx, chartH + 4));
      }
    }

    // Un solo set alla volta (niente sovrapposizioni): il fine svanisce
    // nella prima meta' del passaggio, l'aggregato compare nella seconda.
    if (identical(fine, coarse) || e <= 0) {
      labels(fine, l1, 1);
    } else if (e < 0.5) {
      labels(fine, l1, 1 - 2 * e);
    } else {
      labels(coarse, l2, 2 * e - 1);
    }

    final i = sel;
    if (i != null && i >= 0 && i < fine.length) {
      final b = fine[i];
      final px = xAt(b.center);
      final py = yAt(b.value);
      canvas.drawLine(Offset(px, padTop), Offset(px, padTop + h),
          Paint()
            ..color = faint
            ..strokeWidth = 1);
      canvas.drawCircle(Offset(px, py), 4, Paint()..color = surface);
      canvas.drawCircle(
          Offset(px, py),
          4,
          Paint()
            ..color = b.color ?? line
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
      String dm(DateTime d) => '${d.day}/${d.month}';
      final when =
          b.first == b.last ? dm(b.last) : '${dm(b.first)}–${dm(b.last)}';
      final envTxt = b.envChange == null ? '' : '  ▸ ${b.envChange}';
      final tp = _tp('$when · ${fmt(b.value)}$envTxt', surface, 11,
          FontWeight.w700);
      final bw = tp.width + 12, bh = tp.height + 8;
      final bx = (px - bw / 2).clamp(0.0, size.width - bw).toDouble();
      final by = (py - bh - 8).clamp(0.0, chartH - bh).toDouble();
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(6)),
          Paint()..color = ink);
      tp.paint(canvas, Offset(bx + 6, by + 4));
    }
  }

  TextPainter _tp(String s, Color col, double size, FontWeight w) =>
      TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(
                fontFamily: 'SpaceMono',
                color: col,
                fontSize: size,
                fontWeight: w)),
        textDirection: TextDirection.ltr,
      )..layout();

  void _smooth(Path path, List<Offset> pts) {
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      path.addOval(Rect.fromCircle(center: pts.first, radius: 0.1));
      return;
    }
    path.moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = i == 0 ? pts[0] : pts[i - 1];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = i + 2 < pts.length ? pts[i + 2] : p2;
      final c1 =
          Offset(p1.dx + (p2.dx - p0.dx) / 6, p1.dy + (p2.dy - p0.dy) / 6);
      final c2 =
          Offset(p2.dx - (p3.dx - p1.dx) / 6, p2.dy - (p3.dy - p1.dy) / 6);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
  }

  @override
  bool shouldRepaint(_DayChartPainter old) => true;
}
