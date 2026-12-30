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
/// una linea verticale e l'icona [envIcon] (il nome si legge al tocco), cosi' un salto nel trend ha il suo contesto.
///
/// [tone] e' il bonus effettivo di quel giorno (frazione): da' il colore alla
/// curva, se il grafico ha un [ScrollDayChart.toneColor].
///
/// [guide] e' il riferimento di quel giorno: i punti che ce l'hanno formano
/// una linea tratteggiata che si muove con la curva.
///
/// [parts]: un valore per ogni curva di [ScrollDayChart.layers].
class DayPoint {
  const DayPoint(this.day, this.value,
      {this.tone = 0,
      this.cutBefore = 0,
      this.envChange,
      this.envIcon,
      this.guide,
      this.parts = const []});
  final DateTime day;
  final double value;
  final double tone;
  final int cutBefore;
  final String? envChange;
  final IconData? envIcon;
  final double? guide;
  final List<double> parts;

  DayPoint withParts(List<double> parts) =>
      DayPoint(day, value,
          tone: tone,
          cutBefore: cutBefore,
          envChange: envChange,
          envIcon: envIcon,
          guide: guide,
          parts: parts);

  DayPoint withGuide(double? guide) =>
      DayPoint(day, value,
          tone: tone,
          cutBefore: cutBefore,
          envChange: envChange,
          envIcon: envIcon,
          guide: guide,
          parts: parts);
}

/// Una curva di un grafico con piu' curve sovrapposte. I valori stanno in
/// [DayPoint.parts], alla stessa posizione.
class ChartLayer {
  const ChartLayer(
      {required this.label, required this.color, this.visible = true});
  final String label;
  final Color color;

  /// Falso = non si disegna e non compare nella nuvola.
  final bool visible;
}

/// Costruisce i punti da [first] a [last]: tiene solo i giorni per cui
/// [value] da' un numero, e conta come taglio i giorni [expected] rimasti
/// senza dato (quelli non previsti, es. fuori dai giorni della task, non
/// sono un buco e non generano taglio). [last] (oggi) entra solo se ha dato.
///
/// [env] da' l'ambiente di un giorno (chiave, nome e icona; null se non
/// noto): quando cambia fra due punti con dato consecutivi, il secondo porta
/// [DayPoint.envChange]. Un giorno con ambiente non noto non segna nulla.
List<DayPoint> buildDayPoints({
  required DateTime first,
  required DateTime last,
  required double? Function(DateTime) value,
  bool Function(DateTime)? expected,
  double Function(DateTime)? tone,
  ({String key, String label, IconData icon})? Function(DateTime)? env,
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
          tone: tone?.call(d) ?? 0,
          cutBefore: out.isEmpty ? 0 : cut,
          envChange: changed ? e.label : null,
          envIcon: changed ? e.icon : null));
      prevEnv = e?.key;
      cut = 0;
    } else if (expected == null || expected(d)) {
      cut++;
    }
    d = Dates.addDays(d, 1);
  }
  return out;
}

/// Punti a schermo nel grafico (20 giorni a un giorno per punto).
const int kChartWindow = 20;

/// Livelli di aggregazione (giorni con dato per punto) offerti dallo slider.
const List<int> kAggLevels = [1, 2, 3, 5, 7, 14, 30, 60, 90];

/// Un punto del grafico a un livello di aggregazione: media di [size] giorni
/// con dato consecutivi. Gli offset contano i giorni con dato dall'ultimo
/// (0 = il piu' recente), cosi' i giorni esclusi non occupano spazio.
class _Bucket {
  _Bucket(this.start, this.end, this.value, this.tone, this.first, this.last,
      [this.envChange, this.guide, this.parts = const []]);
  final int start, end; // offset inclusi (start <= end)
  final double value;
  final double tone;
  final DateTime first, last;

  /// Ultimo ambiente in cui si entra dentro il punto (null se nessun cambio).
  final String? envChange;

  /// Media dei [DayPoint.guide] dei suoi giorni (null = nessuno).
  final double? guide;

  /// Media dei [DayPoint.parts] dei suoi giorni.
  final List<double> parts;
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
    this.toneColor,
    this.dots = true,
    this.openLast = false,
    this.onWindowChanged,
    this.emptyLabel,
    this.fixedScale = false,
    this.aggregate = true,
    this.level,
    this.steady = false,
    this.tapGroup,
    this.layers,
  });

  final List<DayPoint> points;
  final int window;
  final double height;
  final double? guide;
  final String? guideLabel;
  final String Function(double v)? format;
  final Color? color;

  /// Colore della curva per un certo [DayPoint.tone]. Null = [color].
  final Color Function(double tone)? toneColor;

  /// Un pallino su ogni punto. Senza, resta solo quello di [openLast].
  final bool dots;

  /// L'ultimo punto e' un anello vuoto: la giornata e' ancora in corso.
  final bool openLast;

  /// Indici [start, end] (inclusi) dei giorni visibili, per riassunti esterni.
  final void Function(int start, int end)? onWindowChanged;
  final String? emptyLabel;

  /// Scala Y da 0 al massimo di TUTTO lo storico (al livello corrente),
  /// uguale mentre scorri: serve a confrontare periodi lontani.
  final bool fixedScale;

  /// Mostra lo slider di aggregazione (se lo storico e' piu' lungo della
  /// finestra).
  final bool aggregate;

  /// Giorni con dato per punto, scelti da fuori: niente slider. Quando
  /// cambia, il grafico passa al nuovo livello con un'animazione, tenendo
  /// ferma la data che si sta guardando. Null = lo sceglie lo slider.
  final int? level;

  /// Con [level]: scala Y da 0 al giorno piu' alto, uguale a ogni livello, e
  /// storico piu' corto della finestra allargato a tutta la larghezza.
  final bool steady;

  /// Gruppo dei tocchi che non chiudono la nuvola (il selettore del livello).
  final Object? tapGroup;

  /// Piu' curve sovrapposte al posto di quella dei [DayPoint.value], che
  /// restano a decidere la scala: devono essere il massimo delle curve.
  final List<ChartLayer>? layers;

  @override
  State<ScrollDayChart> createState() => _ScrollDayChartState();
}

class _ScrollDayChartState extends State<ScrollDayChart>
    with TickerProviderStateMixin {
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

  // ---- livello scelto da fuori ([ScrollDayChart.level]) ----
  late int _from = widget.level ?? 1;
  late int _to = _from;

  /// Avanzamento da [_from] a [_to].
  double _t = 1;

  /// Data che resta ferma mentre il livello cambia: offset e posizione sullo
  /// schermo (null = bordo destro, cioe' oggi). Sopravvive ai cambi
  /// successivi, cosi' tornando indietro si ritrova la stessa vista.
  ({double offset, double? x})? _anchor;

  /// Offset del punto toccato, per ritrovarlo a un altro livello.
  int? _selOffset;
  double _width = 0;

  late final AnimationController _morph = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 650))
    ..addListener(() => setState(() {
          _t = _morph.value;
          if (_t >= 1) _settleLevel();
          _scroll = _anchoredScroll(_per, _window);
        }));

  late final AnimationController _glide = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 320))
    ..addListener(() {
      final a = _glideAnim;
      if (a != null) setState(() => _scroll = a.value.clamp(0.0, _maxScroll));
    });
  Animation<double>? _glideAnim;

  void _settleLevel() {
    _from = _to;
    _t = 1;
    final o = _selOffset;
    _sel = o == null ? null : o ~/ _to;
  }

  void _goToLevel(int level) {
    _glide.stop();
    _anchor ??= switch (_selOffset) {
      final o? => (offset: o.toDouble(), x: _xOf(o.toDouble())),
      null when _scroll < 0.5 => (offset: 0, x: null),
      null => () {
          final mid = _scroll + (_window * _per - 1) / 2;
          return (offset: mid, x: _xOf(mid));
        }(),
    };
    if (_t < 1 && level == _from) {
      // Ripensamento a meta' strada: torna indietro da dove si trova.
      _from = _to;
      _to = level;
      _t = 1 - _t;
    } else {
      _from = _to;
      _to = level;
      _t = 0;
    }
    _sel = null;
    if (MediaQuery.of(context).disableAnimations || _n == 0) {
      _morph.stop();
      _settleLevel();
      _scroll = _anchoredScroll(_per, _window);
    } else {
      _morph.forward(from: _t);
    }
  }

  /// Un gesto interrompe il passaggio e libera la data tenuta ferma.
  void _release() {
    _morph.stop();
    _glide.stop();
    if (widget.level != null && _t < 1) _settleLevel();
    _anchor = null;
    _selOffset = null;
    _sel = null;
  }

  double _stepAt(double per, double window) =>
      (_width - 8) / ((window - 1) * per);

  double _xOf(double o) =>
      _width - 4 - (o - _scroll - (_per - 1) / 2) * _stepAt(_per, _window);

  /// Scorrimento che lascia [_anchor] dov'e' con questa scala.
  double _anchoredScroll(double per, double window) {
    final a = _anchor;
    final x = a?.x;
    final s = a == null
        ? _scroll
        : x == null
            ? 0.0
            : a.offset -
                (per - 1) / 2 -
                (_width - 4 - x) / _stepAt(per, window);
    return s.clamp(0.0, math.max(0.0, _n - window * per)).toDouble();
  }

  /// Punti a schermo a un livello: meno di [ScrollDayChart.window] se lo
  /// storico e' piu' corto.
  double _windowAt(int level) => widget.steady
      ? (_n / level).ceil().clamp(2, math.max(2, widget.window)).toDouble()
      : widget.window.toDouble();

  double get _window => _l1 == _l2
      ? _windowAt(_l1)
      : _windowAt(_l1) *
          math.pow(_windowAt(_l2) / _windowAt(_l1), _frac).toDouble();

  int get _n => widget.points.length;

  /// Livelli utili: fino al primo che fa stare tutto lo storico in una
  /// finestra.
  List<int> get _levels {
    final out = <int>[];
    for (final l in kAggLevels) {
      out.add(l);
      if ((_n / l).ceil() <= widget.window) break;
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    // Creati subito: se nascono solo in dispose(), perche' il grafico si
    // chiude senza averli usati, il ticker cerca un contesto gia' smontato.
    _snap;
    _morph;
    _glide;
  }

  @override
  void didUpdateWidget(ScrollDayChart old) {
    super.didUpdateWidget(old);
    if (!identical(old.points, widget.points)) {
      _cache.clear();
      if (old.points.length != widget.points.length) {
        _sel = null;
        _selOffset = null;
        _anchor = null;
      }
      final maxLv = (_levels.length - 1).toDouble();
      if (_lv > maxLv) _lv = maxLv;
      _scroll = _scroll.clamp(0.0, _maxScroll);
    }
    final level = widget.level;
    if (level != null && level != _to) _goToLevel(level);
  }

  @override
  void dispose() {
    _snap.dispose();
    _morph.dispose();
    _glide.dispose();
    super.dispose();
  }

  List<_Bucket> _buckets(int size) => _cache.putIfAbsent(size, () {
        final out = <_Bucket>[];
        final pts = widget.points;
        for (var start = 0; start < _n; start += size) {
          final end = math.min(start + size - 1, _n - 1);
          var sum = 0.0;
          var tone = 0.0;
          var guide = 0.0;
          var k = 0, g = 0;
          final parts = List.filled(pts[_n - 1 - start].parts.length, 0.0);
          String? env;
          for (var o = start; o <= end; o++) {
            final p = pts[_n - 1 - o];
            sum += p.value;
            k++;
            // Offset crescente = piu' vecchio: tiene il cambio piu' recente.
            env ??= p.envChange;
            tone += p.tone;
            for (var i = 0; i < parts.length; i++) {
              parts[i] += p.parts[i];
            }
            final pg = p.guide;
            if (pg != null) {
              guide += pg;
              g++;
            }
          }
          out.add(_Bucket(start, end, sum / k, tone / k, pts[_n - 1 - end].day,
              pts[_n - 1 - start].day, env, g == 0 ? null : guide / g,
              [for (final v in parts) v / k]));
        }
        return out;
      });

  // ---- livello continuo ----
  // [_l1] e' sempre il livello piu' fine, [_l2] quello piu' aggregato.
  int get _i1 => _lv.floor().clamp(0, _levels.length - 1);
  int get _i2 => _lv.ceil().clamp(0, _levels.length - 1);
  int get _l1 =>
      widget.level == null ? _levels[_i1] : math.min(_from, _to);
  int get _l2 =>
      widget.level == null ? _levels[_i2] : math.max(_from, _to);
  double get _frac {
    if (widget.level == null) return _lv - _lv.floor();
    final e = Curves.easeInOutCubic.transform(_t);
    return _from <= _to ? e : 1 - e;
  }

  /// Giorni per punto, continuo (geometrico fra i due livelli).
  double get _per =>
      _l1 == _l2 ? _l1.toDouble() : _l1 * math.pow(_l2 / _l1, _frac).toDouble();

  double get _maxScroll =>
      math.max(0.0, _n - _window * _per).toDouble();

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

  (int, int) _visibleRaw() => _visibleAt(_scroll, _per, _window);

  (int, int) _visibleAt(double scroll, double per, double window) {
    if (_n == 0) return (0, -1);
    // Un margine minimo assorbe gli errori di arrotondamento.
    final newest = (scroll + 1e-6).floor().clamp(0, _n - 1);
    final oldest =
        (scroll + window * per - 1 - 1e-6).ceil().clamp(0, _n - 1);
    return (_n - 1 - oldest, _n - 1 - newest);
  }

  void _notify() {
    final cb = widget.onWindowChanged;
    if (cb == null) return;
    // Durante un passaggio vale gia' la finestra d'arrivo: i riassunti non
    // cambiano a ogni fotogramma.
    final (s, e) = widget.level != null && _t < 1
        ? _visibleAt(_anchoredScroll(_to.toDouble(), _windowAt(_to)),
            _to.toDouble(), _windowAt(_to))
        : _visibleRaw();
    if (s == _lastStart && e == _lastEnd) return;
    _lastStart = s;
    _lastEnd = e;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) cb(s, e);
    });
  }

  void _jumpToLatest() {
    setState(_release);
    _scrollTo(0);
  }

  /// Porta lo scorrimento a [target]: animato solo col livello da fuori.
  void _scrollTo(double target) {
    if (widget.level == null || MediaQuery.of(context).disableAnimations) {
      setState(() => _scroll = target);
      return;
    }
    _glideAnim = Tween(begin: _scroll, end: target)
        .chain(CurveTween(curve: Curves.easeOutCubic))
        .animate(_glide);
    _glide.forward(from: 0);
  }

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
      // Scorrendo si esce dall'anno in corso: allora serve scriverlo.
      final now = Dates.today().year;
      String full(DateTime d) =>
          widget.level != null && (a.year != now || b.year != now)
              ? '${day(d)} ${d.year}'
              : day(d);
      return a == b ? full(a) : '${full(a)} – ${full(b)}';
    }

    final atLatest = _scroll < 0.5;
    final levels = _levels;
    final showSlider =
        widget.level == null && widget.aggregate && levels.length > 1;
    final nearest = levels[_lv.round().clamp(0, levels.length - 1)];
    const labelH = 18.0;
    return TapRegion(
      groupId: widget.tapGroup,
      onTapOutside: _sel == null
          ? null
          : (_) => setState(() {
                _sel = null;
                _selOffset = null;
              }),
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
                    if (_width != w) {
                      // Le posizioni salvate valevano per l'altra larghezza.
                      if (_width > 0) _anchor = null;
                      _width = w;
                    }
                    final step = _stepAt(per, _window);
                    double xAt(double o) =>
                        w - 4 - (o - _scroll - (per - 1) / 2) * step;
                    final settled = widget.level == null
                        ? _i1 == _i2 || _frac == 0
                        : _t >= 1;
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
                        _release();
                        _scroll = (_scroll + d.delta.dx / step)
                            .clamp(0.0, _maxScroll);
                      }),
                      onHorizontalDragEnd: (d) {
                        // Un colpo deciso scorre qualche punto in piu', poi
                        // aggancia al punto.
                        final v = d.primaryVelocity ?? 0;
                        final p = _per;
                        final target = _scroll + v / 900 * p;
                        _scrollTo(((target / p).roundToDouble() * p)
                            .clamp(0.0, _maxScroll));
                      },
                      onTapUp: (d) {
                        if (!settled) return;
                        final i = nearestAt(d.localPosition.dx);
                        setState(() {
                          _sel = (i == null || _sel == i) ? null : i;
                          _selOffset =
                              _sel == null ? null : cur[_sel!].center.round();
                          _anchor = null;
                        });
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
                            morph: _l1 == _l2
                                ? 0
                                : widget.level != null
                                    ? _frac
                                    : Curves.easeInOut.transform(_frac),
                            xAt: xAt,
                            chartH: widget.height,
                            guide: widget.guide,
                            guideLabel: widget.guideLabel,
                            sel: settled ? _sel : null,
                            mark: settled ? null : _selOffset?.toDouble(),
                            fixedScale: widget.fixedScale || widget.steady,
                            top: widget.steady
                                ? _buckets(1).fold<double>(
                                    0, (m, b) => math.max(m, b.value))
                                : null,
                            labelSize: widget.steady ? 11 : null,
                            fmt: fmt,
                            cutLabel: s.daysCut,
                            months: months,
                            line: line,
                            toneColor: widget.toneColor,
                            layers: widget.layers,
                            dots: widget.dots,
                            openLast: widget.openLast,
                            env: c.advice,
                            grid: c.line,
                            // In Andamento la guida e' la media: va letta.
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

/// Colore della curva lungo l'asse X. Il bonus salta da un giorno all'altro
/// (una serie che si interrompe vale decine di punti): colorare ogni punto
/// col suo valore dava stacchi netti. Qui il BONUS, non il colore, si
/// interpola fra i punti e si sfuma sui giorni vicini; cosi' le tinte
/// intermedie sono quelle della scala e non diventano grigie.
class _ToneRamp {
  _ToneRamp(List<Offset> pts, List<double> tones, this.width,
      Color Function(double)? toneColor, Color line)
      : _colors = _build(pts, tones, width, toneColor, line);

  final double width;
  final List<Color> _colors;

  /// Ampiezza della sfumatura in px, uguale a ogni livello.
  static const double _sigma = 18;

  static const double _step = 4;

  static List<Color> _build(List<Offset> pts, List<double> tones, double width,
      Color Function(double)? toneColor, Color line) {
    final n = (width / _step).ceil() + 1;
    if (toneColor == null) return List.filled(n, line);
    const reach = _sigma * 3 ~/ _step;
    // Bonus interpolato, con margine ai lati per sfumare anche i bordi.
    var k = 0;
    final raw = [
      for (var i = -reach; i < n + reach; i++)
        () {
          final x = i * _step;
          while (k < pts.length - 2 && pts[k + 1].dx < x) {
            k++;
          }
          if (pts.length == 1) return tones[0];
          final a = pts[k], b = pts[k + 1];
          final f = ((x - a.dx) / (b.dx - a.dx)).clamp(0.0, 1.0);
          return tones[k] + (tones[k + 1] - tones[k]) * f;
        }(),
    ];
    final weights = [
      for (var d = -reach; d <= reach; d++)
        math.exp(-math.pow(d * _step / _sigma, 2) / 2),
    ];
    final total = weights.reduce((a, b) => a + b);
    return [
      for (var i = 0; i < n; i++)
        () {
          var v = 0.0;
          for (var w = 0; w < weights.length; w++) {
            v += raw[i + w] * weights[w];
          }
          return toneColor(v / total);
        }(),
    ];
  }

  Color at(double x) {
    final p = (x / _step).clamp(0.0, _colors.length - 1.0);
    final i = math.min(p.floor(), _colors.length - 2);
    return Color.lerp(_colors[i], _colors[i + 1], p - i)!;
  }

  Shader shader(double alpha) => LinearGradient(
        colors: [for (final c in _colors) c.withValues(alpha: alpha)],
      ).createShader(Rect.fromLTWH(0, 0, (_colors.length - 1) * _step, 1));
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
    required this.mark,
    required this.top,
    required this.labelSize,
    required this.fixedScale,
    required this.fmt,
    required this.cutLabel,
    required this.months,
    required this.line,
    required this.toneColor,
    required this.layers,
    required this.dots,
    required this.openLast,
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

  /// Offset del punto toccato mentre il livello cambia: resta la sua linea.
  final double? mark;

  /// Massimo della scala fissa, uguale a ogni livello (null = lo decide il
  /// livello).
  final double? top;

  /// Corpo dei testi nel grafico (null = quelli piccoli di sempre).
  final double? labelSize;
  final bool fixedScale;
  final String Function(double) fmt;
  final String Function(int) cutLabel;
  final List<String> months;
  final Color Function(double)? toneColor;
  final List<ChartLayer>? layers;
  final bool dots;
  final bool openLast;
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
    double coarseAt(double o, double Function(_Bucket) of) {
      if (coarse.isEmpty) return 0;
      if (o <= coarse.first.center) return of(coarse.first);
      if (o >= coarse.last.center) return of(coarse.last);
      var k = (o / l2).floor().clamp(0, coarse.length - 2);
      while (k > 0 && coarse[k].center > o) {
        k--;
      }
      while (k < coarse.length - 2 && coarse[k + 1].center < o) {
        k++;
      }
      final a = coarse[k], b = coarse[k + 1];
      final f = (o - a.center) / (b.center - a.center);
      return of(a) + (of(b) - of(a)) * f.clamp(0.0, 1.0);
    }

    double coarseToneAt(double o) {
      if (coarse.isEmpty) return 0;
      final k = (o / l2).floor().clamp(0, coarse.length - 1);
      return coarse[k].tone;
    }

    final pos = <(double, double, double)>[];
    for (final b in fine) {
      if (e <= 0 || identical(fine, coarse)) {
        pos.add((b.center, b.value, b.tone));
        continue;
      }
      pos.add((
        b.center,
        b.value + (coarseAt(b.center, (x) => x.value) - b.value) * e,
        b.tone + (coarseToneAt(b.center) - b.tone) * e,
      ));
    }

    // Scala Y.
    double lo = double.infinity, hi = -double.infinity;
    if (fixedScale) {
      double mx(List<_Bucket> bs) =>
          bs.fold(0.0, (m, b) => b.value > m ? b.value : m);
      lo = 0;
      hi = top ?? mx(fine) + (mx(coarse) - mx(fine)) * e;
      if (layers != null) {
        // Piu' curve: si parte da zero, ma l'altezza segue i giorni a schermo.
        // Un obiettivo rimasto solo mesi fa (100%) schiaccerebbe tutte le
        // altre in fondo.
        final seen = [
          for (final p in pos)
            if (xAt(p.$1) >= -40 && xAt(p.$1) <= size.width + 40) p.$2,
        ];
        if (seen.isNotEmpty) hi = seen.reduce(math.max);
      }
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

    // Riferimento che si muove: stesso passaggio fra i livelli della curva.
    void movingGuide(List<_Bucket> bs, double alpha) {
      if (alpha <= 0.02) return;
      final path = Path();
      var started = false;
      for (final b in bs.reversed) {
        final v = b.guide;
        if (v == null) continue;
        final p = Offset(xAt(b.center), yAt(v));
        started ? path.lineTo(p.dx, p.dy) : path.moveTo(p.dx, p.dy);
        started = true;
      }
      final paint = Paint()
        ..color = guideLine.withValues(alpha: guideLine.a * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      final dashes = Path();
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 6) {
          dashes.addPath(m.extractPath(d, d + 3), Offset.zero);
        }
      }
      canvas.drawPath(dashes, paint);
    }

    if (identical(fine, coarse)) {
      movingGuide(fine, 1);
    } else {
      movingGuide(fine, 1 - e);
      movingGuide(coarse, e);
    }

    // Linea continua (i giorni esclusi non occupano spazio; il taglio e'
    // segnato sotto). Disegnata dal piu' vecchio al piu' recente.
    final pts = <Offset>[];
    final tones = <double>[];
    for (var i = pos.length - 1; i >= 0; i--) {
      pts.add(Offset(xAt(pos[i].$1), yAt(pos[i].$2)));
      tones.add(pos[i].$3);
    }
    final ls = layers;
    if (ls != null) {
      // Curve sovrapposte: solo linee, le aree una sull'altra si
      // sporcherebbero a vicenda.
      for (final (i, l) in ls.indexed) {
        if (!l.visible) continue;
        double of(_Bucket b) => b.parts[i];
        final line = [
          for (final b in fine.reversed)
            Offset(
                xAt(b.center),
                yAt(e <= 0 || identical(fine, coarse)
                    ? of(b)
                    : of(b) + (coarseAt(b.center, of) - of(b)) * e)),
        ];
        canvas.drawPath(
            _layerPath(line, yAt(0)),
            Paint()
              ..color = l.color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round);
        // Anello di oggi, o l'unico punto che c'e'.
        // Scorrendo nel passato oggi e' fuori dal grafico, e l'anello con lui.
        if ((openLast || line.length == 1) &&
            of(fine.first) > 0 &&
            line.last.dx <= size.width + 6) {
          final at =
              Offset(math.min(line.last.dx, size.width - 5), line.last.dy);
          canvas.drawCircle(at, 4, Paint()..color = surface);
          canvas.drawCircle(
              at,
              4,
              Paint()
                ..color = l.color
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2);
        }
      }
    } else if (pts.isNotEmpty) {
      final x0 = pts.first.dx, x1 = pts.last.dx;
      final tint = _ToneRamp(pts, tones, size.width, toneColor, line);
      final path = Path();
      _smooth(path, pts);
      if (x1 > x0) {
        final base = padTop + h;
        final fill = Path.from(path)
          ..lineTo(x1, base)
          ..lineTo(x0, base)
          ..close();
        // L'area non deve avere bordi: svanisce verso il basso e dove
        // finiscono i dati. Le maschere si applicano in un livello a parte.
        final area = Rect.fromLTRB(0, 0, size.width, base);
        canvas.saveLayer(area, Paint());
        canvas.drawPath(fill, Paint()..shader = tint.shader(0.12));
        void fade(Alignment from, Alignment to, Rect r, double end) =>
            canvas.drawRect(
                area,
                Paint()
                  ..blendMode = BlendMode.dstIn
                  ..shader = LinearGradient(
                    begin: from,
                    end: to,
                    colors: const [Color(0x00FFFFFF), Color(0xFFFFFFFF)],
                    stops: [0, end],
                  ).createShader(r));
        fade(Alignment.bottomCenter, Alignment.topCenter, area, 0.5);
        final sides = Rect.fromLTRB(x0, 0, x1, base);
        final soft = math.min(0.5, 24 / sides.width);
        fade(Alignment.centerLeft, Alignment.centerRight, sides, soft);
        fade(Alignment.centerRight, Alignment.centerLeft, sides, soft);
        canvas.restore();
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = tint.at(x0)
            ..shader = x1 > x0 ? tint.shader(1) : null
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      // Pallini: quelli fini svaniscono, quelli aggregati compaiono.
      void dot(Offset p, double alpha, {required bool newest}) {
        if (p.dx < -6 || p.dx > size.width + 6) return;
        final col = tint.at(p.dx);
        if (newest && openLast) {
          // Dentro la card: attaccato al bordo l'anello verrebbe tagliato.
          final at = Offset(math.min(p.dx, size.width - 5), p.dy);
          canvas.drawCircle(
              at, 4, Paint()..color = surface.withValues(alpha: alpha));
          canvas.drawCircle(
              at,
              4,
              Paint()
                ..color = col.withValues(alpha: alpha)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2);
          return;
        }
        if (!dots) return;
        canvas.drawCircle(p, 2.2,
            Paint()..color = col.withValues(alpha: alpha));
      }

      final fineA = identical(fine, coarse) ? 1.0 : 1 - e;
      if (fineA > 0.02) {
        for (var i = 0; i < pts.length; i++) {
          dot(pts[i], fineA, newest: i == pts.length - 1);
        }
      }
      if (!identical(fine, coarse) && e > 0.02) {
        for (final b in coarse) {
          dot(Offset(xAt(b.center), yAt(b.value)), e,
              newest: identical(b, coarse.first));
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
      final tp = _tp(cutLabel(cut), faint, labelSize ?? 8, FontWeight.w700);
      canvas.drawRect(
          Rect.fromLTWH(
              x - tp.width / 2 - 2, padTop - 2, tp.width + 4, tp.height + 2),
          Paint()..color = surface);
      tp.paint(canvas, Offset(x - tp.width / 2, padTop - 1));
    }

    // Cambi d'ambiente: linea continua fra i due giorni con dato e, in basso
    // sulla linea, l'icona dell'ambiente in cui si entra.
    final envPaint = Paint()
      ..color = env.withValues(alpha: 0.75)
      ..strokeWidth = 1.4;
    const iconR = 10.0;
    var envIconX = double.infinity;
    for (var j = n - 1; j >= 1; j--) {
      final name = points[j].envChange;
      if (name == null) continue;
      final x = xAt(n - 1 - j + 0.5);
      if (x < -10 || x > size.width + 10) continue;
      canvas.drawLine(Offset(x, padTop + 10), Offset(x, padTop + h), envPaint);
      canvas.drawCircle(Offset(x, padTop + 10), 2.6, Paint()..color = env);
      final icon = points[j].envIcon;
      // Due cambi vicini: resta l'icona del piu' recente.
      if (icon == null || envIconX - x < 2 * iconR) continue;
      envIconX = x;
      final at = Offset(x, padTop + h - iconR);
      canvas.drawCircle(at, iconR, Paint()..color = surface);
      final tp = TextPainter(
        text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(
                fontFamily: icon.fontFamily,
                package: icon.fontPackage,
                color: env,
                fontSize: 15,
                height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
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
        final tp = _tp(txt, faint.withValues(alpha: alpha),
            labelSize ?? 8.5, FontWeight.w500);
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

    final mk = mark;
    if (mk != null) {
      canvas.drawLine(Offset(xAt(mk), padTop), Offset(xAt(mk), padTop + h),
          Paint()
            ..color = faint
            ..strokeWidth = 1);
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
      String dm(DateTime d) => '${d.day}/${d.month}';
      final when =
          b.first == b.last ? dm(b.last) : '${dm(b.first)}–${dm(b.last)}';
      final envTxt = b.envChange == null ? '' : '  ▸ ${b.envChange}';
      if (ls != null) {
        _layersBubble(canvas, size, ls, b, px, yAt, '$when$envTxt');
        return;
      }
      canvas.drawCircle(Offset(px, py), 4, Paint()..color = surface);
      canvas.drawCircle(
          Offset(px, py),
          4,
          Paint()
            ..color = toneColor?.call(b.tone) ?? line
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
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

  /// Nuvola con tutte le curve del punto [b], dalla piu' alta. Sta di fianco
  /// alla linea del punto, per non coprire le curve che descrive.
  void _layersBubble(Canvas canvas, Size size, List<ChartLayer> ls, _Bucket b,
      double px, double Function(double) yAt, String title) {
    final shown = [
      for (var i = 0; i < ls.length; i++)
        if (ls[i].visible && b.parts[i] > 0) i,
    ]..sort((x, y) => b.parts[y].compareTo(b.parts[x]));
    for (final i in shown.reversed) {
      final at = Offset(px, yAt(b.parts[i]));
      canvas.drawCircle(at, 5, Paint()..color = surface);
      canvas.drawCircle(at, 3.5, Paint()..color = ls[i].color);
    }
    const dot = 12.0, pad = 7.0, gap = 14.0;
    final room = size.width / 2 - gap - 2 * pad;
    final rows = [
      _tp(title, surface, 11, FontWeight.w700, maxWidth: room),
      for (final i in shown)
        _tp('${fmt(b.parts[i])} ${ls[i].label}', surface, 11, FontWeight.w500,
            maxWidth: room - dot),
    ];
    var bw = rows.first.width, bh = 2 * pad - 4;
    for (final (k, r) in rows.indexed) {
      bw = math.max(bw, r.width + (k == 0 ? 0 : dot));
      bh += r.height;
    }
    bw += 2 * pad;
    final bx = px > size.width / 2 ? px - gap - bw : px + gap;
    var y = math.max(0.0, (chartH - bh) / 2);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(bx, y, bw, bh), const Radius.circular(6)),
        Paint()..color = ink);
    y += pad - 2;
    for (final (k, r) in rows.indexed) {
      if (k > 0) {
        canvas.drawCircle(Offset(bx + pad + 4, y + r.height / 2), 4,
            Paint()..color = ls[shown[k - 1]].color);
      }
      r.paint(canvas, Offset(bx + pad + (k == 0 ? 0 : dot), y));
      y += r.height;
    }
  }

  /// Curva di un [ChartLayer]: non scavalca mai i valori fra cui passa (una
  /// quota non scende sotto zero) e si interrompe dove resta a zero, cioe' su
  /// [base].
  Path _layerPath(List<Offset> pts, double base) {
    final path = Path();
    var open = false;
    for (var i = 0; i < pts.length - 1; i++) {
      final p1 = pts[i], p2 = pts[i + 1];
      if (base - p1.dy < 0.01 && base - p2.dy < 0.01) {
        open = false;
        continue;
      }
      if (!open) path.moveTo(p1.dx, p1.dy);
      open = true;
      final p0 = i == 0 ? p1 : pts[i - 1];
      final p3 = i + 2 < pts.length ? pts[i + 2] : p2;
      final lo = math.min(p1.dy, p2.dy), hi = math.max(p1.dy, p2.dy);
      path.cubicTo(
          p1.dx + (p2.dx - p0.dx) / 6,
          (p1.dy + (p2.dy - p0.dy) / 6).clamp(lo, hi),
          p2.dx - (p3.dx - p1.dx) / 6,
          (p2.dy - (p3.dy - p1.dy) / 6).clamp(lo, hi),
          p2.dx,
          p2.dy);
    }
    return path;
  }

  TextPainter _tp(String s, Color col, double size, FontWeight w,
          {double maxWidth = double.infinity}) =>
      TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(
                fontFamily: 'SpaceMono',
                color: col,
                fontSize: size,
                fontWeight: w)),
        textDirection: TextDirection.ltr,
        maxLines: maxWidth.isFinite ? 1 : null,
        ellipsis: maxWidth.isFinite ? '…' : null,
      )..layout(maxWidth: maxWidth);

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
