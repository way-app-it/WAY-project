import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/goals.dart';
import '../models/models.dart';
import '../models/wrapped.dart';
import '../services/share_origin.dart';
import '../state/providers.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import 'goals_screen.dart' show badgeLabel;

// Wrapped: slide a storie (barre in alto, tocco a destra/sinistra, tieni
// premuto per fermare). Ogni slide ha un colore pieno della palette e una
// frase sola; i format arrivano da [WrappedStats.formats].

/// Durata di una slide prima dell'avanzamento automatico.
const _slideDuration = Duration(seconds: 7);
const _enterDuration = Duration(milliseconds: 1900);

const _monthsEn = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
const _daysEn = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
  'Sunday',
];
const _daysIt = [
  'lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato',
  'domenica',
];

/// Nome del periodo: "novembre" / "November", "il 2026" / "2026".
String wrappedPeriodName(BuildContext context, WrappedPeriod p,
    {bool capital = false}) {
  final it = context.s.lang == AppLang.it;
  if (p.yearly) return '${p.year}';
  final n = it ? Dates.months[p.month - 1] : _monthsEn[p.month - 1];
  return capital ? '${n[0].toUpperCase()}${n.substring(1)}' : n;
}

String wrappedTypeName(BuildContext context, WayType t) {
  final it = context.s.lang == AppLang.it;
  return switch (t) {
    WayType.metronome => it ? 'Il Metronomo' : 'The Metronome',
    WayType.engine => it ? 'Il Motore' : 'The Engine',
    WayType.spark => it ? 'La Scintilla' : 'The Spark',
    WayType.explorer => it ? "L'Esploratore" : 'The Explorer',
  };
}

/// Apre il Wrapped di [p] a tutto schermo.
Future<void> openWrapped(BuildContext context, WrappedPeriod p,
    {bool preview = false}) {
  return Navigator.of(context).push(PageRouteBuilder<void>(
    settings: const RouteSettings(name: 'wrapped'),
    opaque: true,
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (_, __, ___) => WrappedScreen(period: p, preview: preview),
    transitionsBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
        child: child,
      ),
    ),
  ));
}

class WrappedScreen extends ConsumerStatefulWidget {
  const WrappedScreen(
      {super.key,
      required this.period,
      this.preview = false,
      this.formatsOverride});

  final WrappedPeriod period;

  /// Solo per i test: slide da mostrare al posto del sorteggio.
  @visibleForTesting
  final List<WrappedFormat>? formatsOverride;

  /// Anteprima (strumenti sviluppatore): non spegne il pallino.
  final bool preview;

  @override
  ConsumerState<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends ConsumerState<WrappedScreen>
    with TickerProviderStateMixin {
  late final WrappedStats _stats;
  late final List<WrappedFormat> _formats;
  late final List<_Look> _looks;
  late final AnimationController _story;
  late final AnimationController _enter;
  int _i = 0;
  bool _held = false;
  bool _waiting = false; // slide che aspetta un tocco (quiz)

  @override
  void initState() {
    super.initState();
    final data = ref.read(appProvider);
    _stats = data.wrappedStats(widget.period);
    _formats = widget.formatsOverride ?? _stats.formats();
    _looks = _assignLooks(_formats, wrappedSeed(widget.period));
    _story = AnimationController(vsync: this, duration: _slideDuration)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _next(auto: true);
      });
    _enter = AnimationController(vsync: this, duration: _enterDuration);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!widget.preview) {
        ref.read(appProvider.notifier).markWrappedSeen(widget.period.key);
      }
      _start();
    });
  }

  @override
  void dispose() {
    _story.dispose();
    _enter.dispose();
    super.dispose();
  }

  bool get _reduced => MediaQuery.of(context).disableAnimations;

  void _start() {
    _waiting = _formats[_i] == WrappedFormat.quiz;
    if (_reduced) {
      _enter.value = 1;
    } else {
      _enter.forward(from: 0);
    }
    _story.value = 0;
    if (!_waiting && _i < _formats.length - 1) _story.forward();
  }

  void _go(int i) {
    if (i < 0 || i >= _formats.length) return;
    setState(() => _i = i);
    _start();
  }

  void _next({bool auto = false}) {
    if (_i >= _formats.length - 1) {
      if (!auto) _story.value = 1;
      return;
    }
    _go(_i + 1);
  }

  void _prev() => _i == 0 ? _start() : _go(_i - 1);

  void _hold(bool on) {
    setState(() => _held = on);
    if (on) {
      _story.stop();
      _enter.stop();
    } else {
      if (_enter.value < 1 && !_reduced) _enter.forward();
      if (!_waiting && _i < _formats.length - 1) _story.forward();
    }
  }

  void _answered() {
    _waiting = false;
    _story.forward();
  }

  @override
  Widget build(BuildContext context) {
    final look = _looks[_i];
    final f = _formats[_i];
    final x = _SlideCtx(
      stats: _stats,
      anim: _enter,
      look: look,
      it: context.s.lang == AppLang.it,
      period: widget.period,
      periodName: wrappedPeriodName(context, widget.period),
      onAnswered: _answered,
      onReplay: () => _go(0),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: look.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: look.bg,
        body: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          color: look.bg,
          child: SafeArea(
            child: Stack(children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    final w = MediaQuery.of(context).size.width;
                    d.localPosition.dx < w * 0.3 ? _prev() : _next();
                  },
                  onLongPressStart: (_) => _hold(true),
                  onLongPressEnd: (_) => _hold(false),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 72, 24, 28),
                    child: _MinCanvas(
                      child: KeyedSubtree(
                        key: ValueKey(_i),
                        child: _buildSlide(f, x),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                top: 10,
                child: _Bars(
                  count: _formats.length,
                  index: _i,
                  progress: _story,
                  color: look.fg,
                ),
              ),
              Positioned(
                left: 16,
                right: 4,
                top: 22,
                child: Row(children: [
                  Expanded(
                    child: Text(
                      'WAY · ${wrappedPeriodName(context, widget.period).toUpperCase()}'
                      '${widget.period.yearly ? '' : ' ${widget.period.year}'}',
                      style: WayFonts.label(size: 11, color: look.fg),
                    ),
                  ),
                  if (_held)
                    Icon(Icons.pause_rounded, size: 18, color: look.fg),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .closeButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.close_rounded, color: look.fg),
                  ),
                ]),
              ),
              // Comandi per lettori di schermo (i tocchi laterali non si vedono).
              Positioned(
                left: 0,
                bottom: 0,
                child: Semantics(
                  button: true,
                  label: x.t('Slide precedente', 'Previous slide'),
                  onTap: _prev,
                  child: const SizedBox(width: 1, height: 1),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Semantics(
                  button: true,
                  label: x.t('Slide successiva', 'Next slide'),
                  onTap: _next,
                  child: const SizedBox(width: 1, height: 1),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildSlide(WrappedFormat f, _SlideCtx x) => switch (f) {
        WrappedFormat.intro => _Intro(x),
        WrappedFormat.presence => _Presence(x),
        WrappedFormat.quiz => _Quiz(x),
        WrappedFormat.points => _Points(x),
        WrappedFormat.perfectDays => _Perfect(x),
        WrappedFormat.clock => _Clock(x),
        WrappedFormat.weekday => _Weekday(x),
        WrappedFormat.halves => _Halves(x),
        WrappedFormat.topTasks => _TopTasks(x),
        WrappedFormat.taskStreak => _TaskStreak(x),
        WrappedFormat.volume => _Volume(x),
        WrappedFormat.abstinence => _Abstinence(x),
        WrappedFormat.levelUps => _LevelUps(x),
        WrappedFormat.comeback => _Comeback(x),
        WrappedFormat.bonus => _Bonus(x),
        WrappedFormat.goals => _Goals(x),
        WrappedFormat.badges => _Badges(x),
        WrappedFormat.compare => _Compare(x),
        WrappedFormat.type => _TypeCard(x),
      };
}

/// Sui telefoni bassi la slide si impagina su un'altezza minima e poi si
/// rimpicciolisce, invece di tagliare il testo.
class _MinCanvas extends StatelessWidget {
  const _MinCanvas({required this.child});
  final Widget child;

  static const minHeight = 700.0;
  static const minWidth = 340.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, box) {
      if (box.maxHeight >= minHeight && box.maxWidth >= minWidth) return child;
      final w = math.max(box.maxWidth, minWidth);
      final h = math.max(box.maxHeight, minHeight);
      return FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(width: w, height: h, child: child),
      );
    });
  }
}

// ------------------------------------------------------------------ look

/// Colore di una slide: fondo, testo, colore "forte" per i numeri.
class _Look {
  const _Look(this.bg, this.fg, this.strong, this.soft, this.panel,
      this.panelFg, this.dark);
  final Color bg;
  final Color fg;
  final Color strong;

  /// Testo secondario.
  final Color soft;

  /// Riquadri in contrasto (nero sui colori, superficie sul nero).
  final Color panel;
  final Color panelFg;
  final bool dark;
}

const _c = WayColors.dark;

_Look _darkLook() => _Look(_c.canvas, _c.ink, _c.accent, _c.inkSoft,
    _c.surface, _c.ink, true);

_Look _colorLook(Color bg) => _Look(bg, _c.canvas, _c.canvas,
    _c.canvas.withValues(alpha: 0.72), _c.canvas, _c.ink, false);

/// Intro e tipo sempre sul nero; le altre ruotano tra neon, nero e i colori
/// semantici, col sorteggio del periodo e senza due colori uguali di fila.
List<_Look> _assignLooks(List<WrappedFormat> fs, int seed) {
  final palette = <_Look>[
    _colorLook(_c.accent),
    _darkLook(),
    _colorLook(_c.media),
    _colorLook(_c.easy),
    _colorLook(_c.advice),
    _colorLook(_c.hard),
  ];
  final r = math.Random(seed ^ 0x5a5a);
  final out = <_Look>[];
  for (final f in fs) {
    if (f == WrappedFormat.intro || f == WrappedFormat.type) {
      out.add(_darkLook());
      continue;
    }
    _Look l;
    var guard = 0;
    do {
      l = palette[r.nextInt(palette.length)];
      guard++;
    } while (guard < 20 && out.isNotEmpty && out.last.bg == l.bg);
    out.add(l);
  }
  // L'ultima slide del pool non resta nera prima del tipo (nero).
  if (out.length >= 2 && out[out.length - 2].dark) {
    out[out.length - 2] = _colorLook(_c.accent);
  }
  return out;
}

class _SlideCtx {
  const _SlideCtx({
    required this.stats,
    required this.anim,
    required this.look,
    required this.it,
    required this.period,
    required this.periodName,
    required this.onAnswered,
    required this.onReplay,
  });

  final WrappedStats stats;
  final Animation<double> anim;
  final _Look look;
  final bool it;
  final WrappedPeriod period;
  final String periodName;
  final VoidCallback onAnswered;
  final VoidCallback onReplay;

  String t(String itText, String en) => it ? itText : en;

  /// "a novembre" / "in November" / "nel 2026" / "in 2026".
  String get inPeriod => period.yearly
      ? t('nel $periodName', 'in $periodName')
      : t('a $periodName', 'in $periodName');

  String fmt(num v, {int decimals = 0}) {
    final neg = v < 0;
    final a = v.abs();
    final whole = a.truncate();
    final s = whole.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(it ? '.' : ',');
      b.write(s[i]);
    }
    var out = b.toString();
    if (decimals > 0) {
      final frac = ((a - whole) * math.pow(10, decimals)).round();
      out = '$out${it ? ',' : '.'}${frac.toString().padLeft(decimals, '0')}';
    }
    return neg ? '−$out' : out;
  }

  String dayName(int w) => it ? _daysIt[w] : _daysEn[w];

  String date(DateTime d) => it
      ? '${_daysIt[Dates.weekdayIndex(d)]} ${d.day}'
      : '${_daysEn[Dates.weekdayIndex(d)]} ${d.day}';

  String clock(int minute) =>
      '${minute ~/ 60}:${(minute % 60).toString().padLeft(2, '0')}';

  // Stili ricorrenti.
  TextStyle get kicker =>
      WayFonts.ui(size: 19, weight: FontWeight.w700, color: look.soft, height: 1.25);
  TextStyle hero([double size = 84]) => WayFonts.display(
      size: size, color: look.strong, letterSpacing: -size * 0.045, height: 0.98);
  TextStyle get lead => WayFonts.display(
      size: 24, color: look.fg, letterSpacing: -0.5, height: 1.18);
  TextStyle get body =>
      WayFonts.ui(size: 15, weight: FontWeight.w600, color: look.fg, height: 1.4);
}

// --------------------------------------------------------------- motion

/// Entra dal basso con dissolvenza, nella finestra [a, b] dell'animazione.
class _In extends StatelessWidget {
  const _In(this.x, this.a, this.child);
  final _SlideCtx x;
  final double a;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = CurvedAnimation(
      parent: x.anim,
      curve: Interval(a, math.min(1, a + 0.35), curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: c,
      child: child,
      builder: (_, ch) => Opacity(
        opacity: c.value,
        child: Transform.translate(
            offset: Offset(0, 26 * (1 - c.value)), child: ch),
      ),
    );
  }
}

/// Valore [0,1] dell'animazione d'ingresso nella finestra [a, b].
class _Anim extends StatelessWidget {
  const _Anim(this.x, this.a, this.b, this.builder,
      {this.curve = Curves.easeOutCubic});
  final _SlideCtx x;
  final double a;
  final double b;
  final Curve curve;
  final Widget Function(BuildContext, double) builder;

  @override
  Widget build(BuildContext context) {
    final c = CurvedAnimation(
        parent: x.anim, curve: Interval(a, math.min(1, b), curve: curve));
    return AnimatedBuilder(animation: c, builder: (ctx, _) => builder(ctx, c.value));
  }
}

class _Count extends StatelessWidget {
  const _Count(this.x, this.value, this.style,
      {this.decimals = 0, this.prefix = '', this.suffix = ''});
  final _SlideCtx x;
  final double value;
  final TextStyle style;
  final int decimals;
  final String prefix;
  final String suffix;

  @override
  Widget build(BuildContext context) => _Anim(
        x,
        0.05,
        0.75,
        (_, v) => Text('$prefix${x.fmt(value * v, decimals: decimals)}$suffix',
            style: style, maxLines: 1),
      );
}

class _Bars extends StatelessWidget {
  const _Bars(
      {required this.count,
      required this.index,
      required this.progress,
      required this.color});
  final int count;
  final int index;
  final Animation<double> progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      for (var k = 0; k < count; k++) ...[
        if (k > 0) const SizedBox(width: 4),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: Container(
              height: 3,
              color: color.withValues(alpha: 0.25),
              alignment: Alignment.centerLeft,
              child: k < index
                  ? Container(color: color)
                  : (k == index
                      ? AnimatedBuilder(
                          animation: progress,
                          builder: (_, __) => FractionallySizedBox(
                            widthFactor: progress.value,
                            child: Container(color: color),
                          ),
                        )
                      : null),
            ),
          ),
        ),
      ],
    ]);
  }
}

/// Riquadro in contrasto con occhiello e testo.
class _Card extends StatelessWidget {
  const _Card(this.x, {required this.label, required this.text, this.value});
  final _SlideCtx x;
  final String label;
  final String text;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final l = x.look;
    final tagColor = l.dark ? l.strong : l.bg;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: l.panel,
        borderRadius: BorderRadius.circular(18),
        border: l.dark ? Border.all(color: _c.line) : null,
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(),
                style: WayFonts.label(size: 11, color: tagColor)),
            const SizedBox(height: 6),
            Text(text,
                style: WayFonts.ui(
                    size: 16.5,
                    weight: FontWeight.w700,
                    color: l.panelFg,
                    height: 1.35)),
          ]),
        ),
        if (value != null) ...[
          const SizedBox(width: 12),
          Text(value!,
              style: WayFonts.mono(
                  size: 20, weight: FontWeight.w700, color: tagColor)),
        ],
      ]),
    );
  }
}

/// Struttura comune: titolo in alto, grafico al centro, chiusura in basso.
class _Layout extends StatelessWidget {
  const _Layout({required this.top, this.middle, this.bottom = const []});
  final List<Widget> top;
  final Widget? middle;
  final List<Widget> bottom;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...top,
        const SizedBox(height: 20),
        Expanded(
          child: middle == null
              ? const SizedBox()
              : Center(child: middle),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < bottom.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          bottom[i],
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- slides

class _Intro extends StatelessWidget {
  const _Intro(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final name = x.periodName.toUpperCase();
    final chunks = <String>[];
    if (x.period.yearly) {
      chunks.addAll([name.substring(0, 2), name.substring(2)]);
    } else if (x.it) {
      // Sillabe, come su un manifesto.
      const syll = [
        'GEN|NAIO', 'FEB|BRAIO', 'MAR|ZO', 'APRI|LE', 'MAG|GIO', 'GIU|GNO',
        'LU|GLIO', 'AGO|STO', 'SET|TEM|BRE', 'OT|TO|BRE', 'NO|VEM|BRE',
        'DI|CEM|BRE',
      ];
      chunks.addAll(syll[x.period.month - 1].split('|'));
    } else {
      chunks.add(name);
    }
    final days = x.stats.counted;
    return Stack(children: [
      Positioned(
        right: -90,
        top: 10,
        child: _Anim(
          x,
          0,
          0.8,
          (_, v) => Transform.rotate(
            angle: (1 - v) * -1.8,
            child: Opacity(
              opacity: v,
              child: Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: x.look.strong.withValues(alpha: 0.35), width: 2),
                ),
              ),
            ),
          ),
        ),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 40),
        Expanded(
          child: Align(
            alignment: Alignment.topLeft,
            child: FittedBox(
              alignment: Alignment.topLeft,
              fit: BoxFit.scaleDown,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < chunks.length; i++)
                    _In(x, 0.05 + i * 0.1,
                        Text(chunks[i], style: x.hero(118))),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _In(
          x,
          0.45,
          Text(
            x.period.yearly
                ? x.t('Un anno di strada.\nVediamo com’è andata.',
                    'A year on the way.\nLet’s see how it went.')
                : x.t('$days giorni di strada.\nVediamo com’è andata.',
                    '$days days on the way.\nLet’s see how it went.'),
            style: x.lead.copyWith(fontSize: 27),
          ),
        ),
        const SizedBox(height: 14),
        _In(
          x,
          0.6,
          Text(
            x.t('Tocca a destra per andare avanti, a sinistra per tornare indietro. Tieni premuto per fermare.',
                'Tap right to go on, left to go back. Hold to pause.'),
            style: WayFonts.ui(size: 14.5, color: x.look.soft),
          ),
        ),
        const SizedBox(height: 40),
      ]),
    ]);
  }
}

class _Presence extends StatelessWidget {
  const _Presence(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final l = x.look;
    final diff = s.prev == null ? null : s.present - s.prev!.present;
    final prevName = wrappedPeriodName(context, x.period.previous);
    String? note;
    if (diff != null && s.prev!.present > 0) {
      note = diff > 0
          ? (diff == 1
              ? x.t('Un giorno in più di $prevName.', 'One more day than $prevName.')
              : x.t('$diff giorni in più di $prevName.',
                  '$diff more days than $prevName.'))
          : (diff < 0
              ? (diff == -1
                  ? x.t('Un giorno in meno di $prevName: quasi pari.',
                      'One day fewer than $prevName: nearly even.')
                  : x.t('${-diff} giorni in meno di $prevName: si riparte.',
                      '${-diff} fewer days than $prevName: time to pick it up.'))
              : x.t('Gli stessi giorni di $prevName: costanza pura.',
                  'Same days as $prevName: pure consistency.'));
    }
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Presente', 'You showed up'), style: x.kicker)),
        _In(
          x,
          0.08,
          Text.rich(
            TextSpan(children: [
              TextSpan(text: '${s.present}', style: x.hero(96)),
              TextSpan(
                text: x.t(' giorni su ${s.counted}', ' days of ${s.counted}'),
                style: x.hero(34).copyWith(letterSpacing: -1),
              ),
            ]),
          ),
        ),
      ],
      middle: x.period.yearly ? _YearGrid(x) : _MonthGrid(x),
      bottom: [
        _In(
          x,
          0.7,
          _Card(x,
              label: x.t('Filotto più lungo', 'Longest run'),
              text: x.t('Giorni di fila con WAY aperto.',
                  'Days in a row with WAY.'),
              value: x.t('${s.presentRun} gg', '${s.presentRun} d')),
        ),
        if (note != null)
          _In(x, 0.8, Text(note, style: x.body.copyWith(color: l.fg))),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final p = x.period;
    final blanks = Dates.leadingBlanks(p.year, p.month);
    final l = x.look;
    final on = l.dark ? l.strong : l.fg;
    final cells = <Widget>[
      for (final d in (x.it ? Dates.dayShort : const ['M', 'T', 'W', 'T', 'F', 'S', 'S']))
        Center(
            child: Text(d,
                style: WayFonts.mono(
                    size: 11, weight: FontWeight.w700, color: l.soft))),
      for (var i = 0; i < blanks; i++) const SizedBox(),
      for (var i = 0; i < x.stats.presence.length; i++)
        _Anim(
          x,
          0.15 + i * 0.012,
          0.35 + i * 0.012,
          curve: Curves.easeOutBack,
          (_, v) {
            final here = x.stats.presence[i] == true;
            return Transform.scale(
              scale: v.clamp(0.0, 1.2),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: here ? on : null,
                  borderRadius: BorderRadius.circular(10),
                  border: here
                      ? null
                      : Border.all(color: l.fg.withValues(alpha: 0.22), width: 2),
                ),
                child: Text(
                  '${i + 1}',
                  style: WayFonts.mono(
                    size: 12,
                    weight: FontWeight.w700,
                    color: here
                        ? (l.dark ? l.bg : l.bg)
                        : l.fg.withValues(alpha: 0.45),
                  ),
                ),
              ),
            );
          },
        ),
    ];
    return GridView.count(
      crossAxisCount: 7,
      mainAxisSpacing: 7,
      crossAxisSpacing: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: cells,
    );
  }
}

class _YearGrid extends StatelessWidget {
  const _YearGrid(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final l = x.look;
    final on = l.dark ? l.strong : l.fg;
    final year = x.period.year;
    var idx = 0;
    final rows = <Widget>[];
    for (var m = 1; m <= 12; m++) {
      final n = Dates.daysInMonth(year, m);
      final start = idx;
      idx += n;
      rows.add(_Anim(
        x,
        0.1 + m * 0.03,
        0.5 + m * 0.03,
        (_, v) => Row(children: [
          SizedBox(
            width: 30,
            child: Text(
              (x.it ? Dates.months[m - 1] : _monthsEn[m - 1])
                  .substring(0, 3),
              style: WayFonts.mono(size: 11, color: l.soft),
            ),
          ),
          for (var d = 0; d < 31; d++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(1),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: d >= n
                      ? const SizedBox()
                      : Opacity(
                          opacity: d / 31 <= v ? 1 : 0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: x.stats.presence[start + d] == true
                                  ? on
                                  : l.fg.withValues(alpha: 0.12),
                            ),
                          ),
                        ),
                ),
              ),
            ),
        ]),
      ));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

class _Quiz extends StatefulWidget {
  const _Quiz(this.x);
  final _SlideCtx x;

  @override
  State<_Quiz> createState() => _QuizState();
}

class _QuizState extends State<_Quiz> {
  int? _picked;
  late final List<int> _options;

  @override
  void initState() {
    super.initState();
    final n = widget.x.stats.totalDone;
    final opts = {n, (n * 0.62).round(), (n * 1.45).round()}.toList();
    while (opts.length < 3) {
      opts.add(n + opts.length * 7);
    }
    opts.shuffle(math.Random(wrappedSeed(widget.x.period) + 7));
    _options = opts;
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    final l = x.look;
    final n = x.stats.totalDone;
    final perDay = x.stats.present == 0 ? 0 : n / x.stats.present;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Indovina', 'Guess'), style: x.kicker)),
        _In(
          x,
          0.08,
          Text(
            x.t('Quante task hai chiuso ${x.inPeriod}?',
                'How many tasks did you close ${x.inPeriod}?'),
            style: x.hero(44).copyWith(color: l.fg),
          ),
        ),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < _options.length; i++)
          _In(
            x,
            0.25 + i * 0.08,
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _QuizOption(
                x: x,
                value: _options[i],
                state: _picked == null
                    ? 0
                    : (_options[i] == n
                        ? 1
                        : (_picked == i ? -1 : 0)),
                onTap: _picked != null
                    ? null
                    : () {
                        setState(() => _picked = i);
                        x.onAnswered();
                      },
              ),
            ),
          ),
      ]),
      bottom: [
        AnimatedOpacity(
          duration: const Duration(milliseconds: 400),
          opacity: _picked == null ? 0 : 1,
          child: Text(
            _picked != null && _options[_picked!] == n
                ? x.t('Esatto: ${x.fmt(n)}. Più di ${perDay.floor()} al giorno in cui c’eri.',
                    'Right: ${x.fmt(n)}. Over ${perDay.floor()} a day when you showed up.')
                : x.t('Erano ${x.fmt(n)}: circa ${perDay.round()} per ogni giorno in cui c’eri.',
                    'It was ${x.fmt(n)}: about ${perDay.round()} for each day you showed up.'),
            style: x.lead.copyWith(fontSize: 21),
          ),
        ),
      ],
    );
  }
}

class _QuizOption extends StatelessWidget {
  const _QuizOption(
      {required this.x,
      required this.value,
      required this.state,
      required this.onTap});
  final _SlideCtx x;
  final int value;

  /// 0 neutra, 1 giusta, -1 sbagliata scelta.
  final int state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = x.look;
    final right = state == 1;
    final bg = right
        ? (l.dark ? l.strong : l.panel)
        : (state == -1 ? l.fg.withValues(alpha: 0.12) : Colors.transparent);
    final fg = right ? (l.dark ? l.bg : l.panelFg) : l.fg;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
            color: right ? Colors.transparent : l.fg.withValues(alpha: 0.35),
            width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: SizedBox(
          height: 64,
          width: double.infinity,
          child: Row(children: [
            const SizedBox(width: 22),
            Expanded(
              child: Text(x.fmt(value),
                  style: WayFonts.mono(
                      size: 24, weight: FontWeight.w700, color: fg)),
            ),
            if (state != 0)
              Icon(right ? Icons.check_rounded : Icons.close_rounded,
                  color: fg, size: 26),
            const SizedBox(width: 18),
          ]),
        ),
      ),
    );
  }
}

class _Points extends StatelessWidget {
  const _Points(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final l = x.look;
    final best = s.bestDay;
    // Anno: medie settimanali, cosi' le barre restano leggibili.
    final series = <int?>[];
    if (x.period.yearly) {
      for (var i = 0; i < s.pcts.length; i += 7) {
        final w = s.pcts.skip(i).take(7).whereType<int>().toList();
        series.add(w.isEmpty ? null : (w.reduce((a, b) => a + b) / w.length).round());
      }
    } else {
      series.addAll(s.pcts);
    }
    final maxV = math.max(100, series.whereType<int>().fold(0, math.max));
    final bestIdx = x.period.yearly || best == null
        ? -1
        : best.day.difference(x.period.start).inDays;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Hai messo insieme', 'You put together'), style: x.kicker)),
        _Count(x, s.points, x.hero(88)),
        _In(
          x,
          0.15,
          Text(
            x.t('punti, con una media del ${s.avgPct.round()}%.',
                'points, averaging ${s.avgPct.round()}%.'),
            style: x.lead,
          ),
        ),
      ],
      middle: SizedBox(
        height: 190,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < series.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: _Anim(
                x,
                0.25 + i * 0.01,
                0.6 + i * 0.01,
                (_, v) {
                  final p = series[i];
                  final h = p == null ? 4.0 : math.max(6.0, 180 * p / maxV * v);
                  final hi = i == bestIdx;
                  final color = p == null
                      ? l.fg.withValues(alpha: 0.12)
                      : (hi
                          ? (l.dark ? l.strong : l.panel)
                          : (l.dark
                              ? (p >= 75 ? _c.accentSoft : _c.surface3)
                              : l.fg.withValues(alpha: p >= 75 ? 0.55 : 0.28)));
                  return Container(
                    height: h,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(3)),
                    ),
                  );
                },
              ),
            ),
          ],
        ]),
      ),
      bottom: [
        if (best != null)
          _In(
            x,
            0.7,
            _Card(
              x,
              label: x.t('Giorno migliore', 'Best day'),
              text: x.period.yearly
                  ? '${best.day.day} ${x.it ? Dates.months[best.day.month - 1] : _monthsEn[best.day.month - 1]}, ${best.pct}%'
                  : x.t('${_cap(x.date(best.day))}, al ${best.pct}%',
                      '${x.date(best.day)}, at ${best.pct}%'),
            ),
          ),
      ],
    );
  }
}

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

class _Perfect extends StatelessWidget {
  const _Perfect(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final l = x.look;
    final on = l.dark ? l.strong : l.fg;
    final valid = s.pcts.whereType<int>().toList();
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Giorni chiusi al 100% o più', 'Days closed at 100% or more'),
            style: x.kicker)),
        _Count(x, s.perfectDays.toDouble(), x.hero(110)),
        _In(
          x,
          0.15,
          Text(
            x.t('giorni perfetti su ${valid.length}.',
                'perfect days out of ${valid.length}.'),
            style: x.lead,
          ),
        ),
      ],
      middle: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < valid.length && i < 70; i++)
            _Anim(
              x,
              0.2 + i * 0.008,
              0.45 + i * 0.008,
              curve: Curves.easeOutBack,
              (_, v) => Transform.scale(
                scale: v.clamp(0.0, 1.2),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: valid[i] >= 100 ? on : null,
                    border: valid[i] >= 100
                        ? null
                        : Border.all(color: l.fg.withValues(alpha: 0.25), width: 2),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottom: [
        _In(
          x,
          0.75,
          Text(
            s.perfectDays * 4 >= valid.length
                ? x.t('Uno ogni ${(valid.length / s.perfectDays).toStringAsFixed(0)} giorni: ormai è un’abitudine.',
                    'One every ${(valid.length / s.perfectDays).toStringAsFixed(0)} days: it’s a habit now.')
                : x.t('Ogni giorno perfetto alza il bonus costanza del giorno dopo.',
                    'Every perfect day feeds the next day’s streak bonus.'),
            style: x.body,
          ),
        ),
      ],
    );
  }
}

class _Clock extends StatelessWidget {
  const _Clock(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final l = x.look;
    final kind = s.chronotype;
    final title = switch (kind) {
      'lark' => x.t('un’allodola.', 'an early bird.'),
      'owl' => x.t('un gufo.', 'a night owl.'),
      _ => x.t('un tipo diurno.', 'a daytime person.'),
    };
    final share = switch (kind) {
      'lark' => s.morningShare,
      'owl' => s.eveningShare,
      _ => 1 - s.morningShare - s.eveningShare,
    };
    final when = switch (kind) {
      'lark' => x.t('prima delle 10', 'before 10am'),
      'owl' => x.t('dopo le 19', 'after 7pm'),
      _ => x.t('tra le 10 e le 19', 'between 10am and 7pm'),
    };
    final peak = s.peakMinute;
    final on = l.dark ? l.strong : l.fg;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Il tuo orologio dice che sei', 'Your clock says you are'),
            style: x.kicker)),
        _In(x, 0.08, Text(title, style: x.hero(58).copyWith(color: l.fg))),
      ],
      middle: SizedBox(
        width: 290,
        height: 290,
        child: _Anim(
          x,
          0.15,
          0.85,
          (_, v) => CustomPaint(
            painter: _ClockPainter(
              minutes: s.minutes,
              t: v,
              dot: on,
              faint: l.fg.withValues(alpha: 0.2),
              label: l.fg,
              highlight: kind,
            ),
            child: Center(
              child: Opacity(
                opacity: v,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(peak == null ? '' : x.clock(peak),
                      style: WayFonts.mono(
                          size: 28, weight: FontWeight.w700, color: l.fg)),
                  Text(x.t('ora di punta', 'peak time'),
                      style: WayFonts.ui(
                          size: 12.5, weight: FontWeight.w700, color: l.soft)),
                ]),
              ),
            ),
          ),
        ),
      ),
      bottom: [
        _In(
          x,
          0.7,
          Text(
            x.t('Il ${(share * 100).round()}% delle tue task è chiuso $when.',
                '${(share * 100).round()}% of your tasks were closed $when.'),
            style: x.lead.copyWith(fontSize: 22),
          ),
        ),
      ],
    );
  }
}

class _ClockPainter extends CustomPainter {
  _ClockPainter({
    required this.minutes,
    required this.t,
    required this.dot,
    required this.faint,
    required this.label,
    required this.highlight,
  });
  final List<int> minutes;
  final double t;
  final Color dot;
  final Color faint;
  final Color label;
  final String highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 22;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = faint;
    canvas.drawCircle(c, r, ring);
    // Spicchio della fascia che ti descrive.
    final (a0, a1) = switch (highlight) {
      'lark' => (5.0, 10.0),
      'owl' => (19.0, 24.0),
      _ => (10.0, 19.0),
    };
    double ang(double h) => h / 24 * 2 * math.pi - math.pi / 2;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      ang(a0),
      (a1 - a0) / 24 * 2 * math.pi * t,
      true,
      Paint()..color = faint.withValues(alpha: 0.35),
    );
    for (final (h, s) in [(0, '0'), (6, '6'), (12, '12'), (18, '18')]) {
      final a = ang(h.toDouble());
      final p = c + Offset(math.cos(a), math.sin(a)) * (r + 14);
      final tp = TextPainter(
        text: TextSpan(
            text: s,
            style: WayFonts.mono(size: 11, weight: FontWeight.w700, color: label)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
    // Un punto per chiusura; le chiusure vicine si impilano verso il centro.
    final sorted = [...minutes]..sort();
    final shown = (sorted.length * t).round();
    final used = <int, int>{};
    final paint = Paint()..color = dot;
    for (var i = 0; i < shown && i < 400; i++) {
      final m = sorted[i];
      final bin = m ~/ 15;
      final k = used.update(bin, (v) => v + 1, ifAbsent: () => 0);
      final rr = r - 10 - (k % 6) * 12;
      final a = ang(m / 60);
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * rr, 5, paint);
    }
  }

  @override
  bool shouldRepaint(_ClockPainter o) => o.t != t || o.dot != dot;
}

class _Weekday extends StatelessWidget {
  const _Weekday(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final l = x.look;
    final best = s.bestWeekday!;
    final worst = s.worstWeekday!;
    final short = x.it
        ? const ['Lun', 'Mar', 'Mer', 'Gio', 'Ven', 'Sab', 'Dom']
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final strong = l.dark ? l.strong : l.fg;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Il giorno in cui sei imbattibile', 'The day you’re unstoppable'),
            style: x.kicker)),
        _In(
          x,
          0.08,
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text('${x.dayName(best)}.', style: x.hero(80).copyWith(color: l.fg)),
          ),
        ),
      ],
      middle: SizedBox(
        height: 240,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _Anim(
                x,
                0.2 + i * 0.05,
                0.6 + i * 0.05,
                (_, v) {
                  final val = s.weekdayAvg[i];
                  final h = val == null ? 4.0 : math.max(8.0, 170 * math.min(val, 130) / 130 * v);
                  return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Opacity(
                      opacity: v,
                      child: Text(val == null ? '–' : '${val.round()}%',
                          style: WayFonts.mono(
                              size: 11.5, weight: FontWeight.w700, color: l.fg)),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: h,
                      decoration: BoxDecoration(
                        color: i == best
                            ? strong
                            : l.fg.withValues(alpha: i == worst ? 0.15 : 0.38),
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(10), bottom: Radius.circular(4)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(short[i],
                        style: WayFonts.ui(
                            size: 13,
                            weight: i == best ? FontWeight.w800 : FontWeight.w600,
                            color: l.fg)),
                  ]);
                },
              ),
            ),
          ],
        ]),
      ),
      bottom: [
        _In(
          x,
          0.75,
          _Card(
            x,
            label: x.t('Il tuo punto debole', 'Your weak spot'),
            text: x.t(
                'Di ${x.dayName(worst)} scendi al ${s.weekdayAvg[worst]!.round()}%. Basta una task leggera per tenere il ritmo.',
                'On ${x.dayName(worst)} you drop to ${s.weekdayAvg[worst]!.round()}%. One light task keeps the rhythm.'),
          ),
        ),
      ],
    );
  }
}

class _Halves extends StatelessWidget {
  const _Halves(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final h = x.stats.halves!;
    final l = x.look;
    final up = h.second > h.first;
    final maxV = math.max(h.first, h.second);
    Widget bar(String label, double v, bool strong, double a) => _Anim(
          x,
          a,
          a + 0.4,
          (_, t) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: x.body)),
              Text('${(v * t).round()}%',
                  style: WayFonts.mono(size: 18, weight: FontWeight.w700, color: l.fg)),
            ]),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (_, c) => Container(
                height: 54,
                width: math.max(8, c.maxWidth * v / maxV * t),
                decoration: BoxDecoration(
                  color: strong
                      ? (l.dark ? l.strong : l.fg)
                      : l.fg.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ]),
        );
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('La forma del tuo mese', 'The shape of your month'),
            style: x.kicker)),
        _In(
          x,
          0.08,
          Text(
            up
                ? x.t('In crescendo.', 'Crescendo.')
                : x.t('Partenza a razzo.', 'Rocket start.'),
            style: x.hero(64).copyWith(color: l.fg),
          ),
        ),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        bar(x.t('Prima metà', 'First half'), h.first, !up, 0.2),
        const SizedBox(height: 22),
        bar(x.t('Seconda metà', 'Second half'), h.second, up, 0.35),
      ]),
      bottom: [
        _In(
          x,
          0.75,
          Text(
            up
                ? x.t('Hai chiuso più forte di come hai iniziato: +${(h.second - h.first).round()} punti di media.',
                    'You finished stronger than you started: +${(h.second - h.first).round()} points on average.')
                : x.t('Sei partito forte e poi hai rallentato di ${(h.first - h.second).round()} punti. Il prossimo mese tieni il passo dei primi giorni.',
                    'Strong start, then ${(h.first - h.second).round()} points slower. Next month keep the pace of the first days.'),
            style: x.lead.copyWith(fontSize: 20),
          ),
        ),
      ],
    );
  }
}

class _TopTasks extends StatelessWidget {
  const _TopTasks(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final l = x.look;
    final top = x.stats.topTasks;
    final first = top.first;
    String sub(WrappedTaskStat t) => x.t(
        '${t.done} su ${t.scheduled} · filotto di ${t.bestRun}',
        '${t.done} of ${t.scheduled} · run of ${t.bestRun}');
    final totalPts = x.stats.tasks.fold(0.0, (a, t) => a + t.points);
    final share = totalPts <= 0 ? 0 : first.points / totalPts;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Le tue task del mese', 'Your top tasks'), style: x.kicker)),
        _In(
          x,
          0.08,
          Text(x.t('Quella che non hai mai mollato.', 'The one you never dropped.'),
              style: x.hero(38).copyWith(color: l.fg)),
        ),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        _In(
          x,
          0.2,
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: l.dark ? l.strong : l.panel,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(children: [
              Text('1',
                  style: WayFonts.display(
                      size: 56,
                      color: l.dark ? l.bg : l.panelFg,
                      letterSpacing: -3,
                      height: 1)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(first.task.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WayFonts.display(
                          size: 23, color: l.dark ? l.bg : l.panelFg)),
                  Text(sub(first),
                      style: WayFonts.ui(
                          size: 13.5,
                          weight: FontWeight.w700,
                          color: l.dark ? l.bg : l.panelFg)),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        for (var i = 1; i < top.length; i++)
          _In(
            x,
            0.3 + i * 0.08,
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              decoration: BoxDecoration(
                border: Border(
                    bottom: BorderSide(color: l.fg.withValues(alpha: 0.15))),
              ),
              child: Row(children: [
                SizedBox(
                  width: 34,
                  child: Text('${i + 1}',
                      style: WayFonts.mono(
                          size: 22,
                          weight: FontWeight.w700,
                          color: l.dark ? l.strong : l.fg)),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(top[i].task.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 17, weight: FontWeight.w700, color: l.fg)),
                    Text(sub(top[i]),
                        style: WayFonts.ui(size: 13, color: l.soft)),
                  ]),
                ),
              ]),
            ),
          ),
      ]),
      bottom: [
        if (share >= 0.15)
          _In(
            x,
            0.8,
            Text(
              x.t('${first.task.name} vale da sola il ${(share * 100).round()}% dei tuoi punti.',
                  '${first.task.name} alone is ${(share * 100).round()}% of your points.'),
              style: x.body.copyWith(color: l.soft),
            ),
          ),
      ],
    );
  }
}

class _TaskStreak extends StatelessWidget {
  const _TaskStreak(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final t = x.stats.longestRun!;
    final l = x.look;
    final on = l.dark ? l.strong : l.fg;
    final n = t.bestRun;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('La tua serie più lunga', 'Your longest streak'), style: x.kicker)),
        _Count(x, n.toDouble(), x.hero(120), suffix: ''),
        _In(x, 0.15,
            Text(x.t('volte di fila: ${t.task.name}.', 'in a row: ${t.task.name}.'),
                style: x.lead)),
      ],
      middle: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var i = 0; i < n && i < 60; i++)
            _Anim(
              x,
              0.25 + i * 0.01,
              0.4 + i * 0.01,
              curve: Curves.easeOutBack,
              (_, v) => Transform.scale(
                scale: v.clamp(0.0, 1.2),
                child: Container(
                  width: 30,
                  height: 14,
                  decoration: BoxDecoration(
                    color: on,
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottom: [
        _In(
          x,
          0.75,
          Text(
            x.t('Su ${t.scheduled} occorrenze ne hai chiuse ${t.done}.',
                'You closed ${t.done} of ${t.scheduled} occurrences.'),
            style: x.body,
          ),
        ),
      ],
    );
  }
}

class _Volume extends StatelessWidget {
  const _Volume(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final t = x.stats.topVolume!;
    final l = x.look;
    final times = t.task.target <= 0 ? 0 : t.volume / t.task.target;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Il numero del mese', 'The number of the month'),
            style: x.kicker)),
        _Count(x, t.volume, x.hero(104),
            decimals: t.volume < 100 && t.volume % 1 != 0 ? 1 : 0),
        _In(x, 0.15, Text(x.t('in totale su ${t.task.name}.', 'in total on ${t.task.name}.'),
            style: x.lead)),
      ],
      middle: _Anim(
        x,
        0.3,
        0.9,
        (_, v) => Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < math.min(times.floor(), 60); i++)
              Opacity(
                opacity: i / math.max(1, math.min(times, 60)) <= v ? 1 : 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: l.dark ? l.strong : l.fg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottom: [
        _In(
          x,
          0.75,
          _Card(
            x,
            label: x.t('Fa', 'That’s'),
            text: x.t(
                '${times.toStringAsFixed(0)} volte il tuo target di ${x.fmt(t.task.target, decimals: t.task.target % 1 == 0 ? 0 : 1)}.',
                '${times.toStringAsFixed(0)} times your target of ${x.fmt(t.task.target, decimals: t.task.target % 1 == 0 ? 0 : 1)}.'),
          ),
        ),
      ],
    );
  }
}

class _Abstinence extends StatelessWidget {
  const _Abstinence(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final a = x.stats.abstinence.first;
    final l = x.look;
    final others = x.stats.abstinence.skip(1).where((e) => e.days > 0).toList();
    return _Layout(
      top: [
        _In(x, 0, Text(a.task.name, style: x.kicker)),
        _Count(x, a.days.toDouble(), x.hero(120)),
        _In(x, 0.15, Text(x.t('giorni puliti, e il conto continua.', 'days clean, and counting.'),
            style: x.lead)),
      ],
      middle: SizedBox(
        width: 240,
        height: 240,
        child: _Anim(
          x,
          0.2,
          0.9,
          (_, v) => CustomPaint(
            painter: _RingPainter(
              value: (a.days % 30 == 0 && a.days > 0 ? 1 : (a.days % 30) / 30) * v,
              track: l.fg.withValues(alpha: 0.15),
              color: l.dark ? l.strong : l.fg,
            ),
            child: Center(
              child: Text(
                x.t('${a.days ~/ 7} settimane', '${a.days ~/ 7} weeks'),
                style: WayFonts.mono(size: 20, weight: FontWeight.w700, color: l.fg),
              ),
            ),
          ),
        ),
      ),
      bottom: [
        for (final o in others.take(2))
          _In(
            x,
            0.75,
            _Card(x,
                label: o.task.name,
                text: x.t('Anche qui tieni duro.', 'Holding on here too.'),
                value: x.t('${o.days} gg', '${o.days} d')),
          ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.track, required this.color});
  final double value;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 12;
    final c = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, p..color = track);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2,
        2 * math.pi * value.clamp(0.0, 1.0), false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.value != value || o.color != color;
}

class _LevelUps extends StatelessWidget {
  const _LevelUps(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final l = x.look;
    final ups = s.levelUps.take(5).toList();
    Color diff(int lv) => switch (difficultyForLevel(lv)) {
          Difficulty.easy => _c.easy,
          Difficulty.media => _c.media,
          Difficulty.hard => _c.hard,
        };
    String diffName(int lv) => switch (difficultyForLevel(lv)) {
          Difficulty.easy => x.t('Facile', 'Easy'),
          Difficulty.media => x.t('Media', 'Medium'),
          Difficulty.hard => x.t('Difficile', 'Hard'),
        };
    final crossed = ups
        .where((u) => difficultyForLevel(u.to) != difficultyForLevel(u.from))
        .toList();
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Questo mese hai sbloccato', 'This month you unlocked'),
            style: x.kicker)),
        _In(
          x,
          0.08,
          Text(
            s.levelsGained == 1
                ? x.t('1 livello', '1 level')
                : x.t('${s.levelsGained} livelli', '${s.levelsGained} levels'),
            style: x.hero(84).copyWith(color: l.fg),
          ),
        ),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < ups.length; i++)
          _In(
            x,
            0.2 + i * 0.08,
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              decoration: BoxDecoration(
                color: l.dark ? _c.surface : l.panel,
                border: l.dark ? Border.all(color: _c.line) : null,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(ups[i].task.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 16, weight: FontWeight.w700, color: _c.ink)),
                    Text(diffName(ups[i].to),
                        style: WayFonts.ui(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: diff(ups[i].to))),
                  ]),
                ),
                Text('LV${ups[i].from}',
                    style: WayFonts.mono(size: 13, color: _c.inkFaint)),
                const SizedBox(width: 6),
                Icon(Icons.arrow_forward_rounded, size: 16, color: _c.accent),
                const SizedBox(width: 6),
                _Anim(
                  x,
                  0.35 + i * 0.08,
                  0.6 + i * 0.08,
                  curve: Curves.easeOutBack,
                  (_, v) => Transform.scale(
                    scale: v.clamp(0.0, 1.3),
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _c.accent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('LV${ups[i].to}',
                          style: WayFonts.mono(
                              size: 14,
                              weight: FontWeight.w700,
                              color: _c.accentInk)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
      ]),
      bottom: [
        if (crossed.isNotEmpty)
          _In(
            x,
            0.8,
            Text(
              x.t('${crossed.first.task.name} è diventata ${diffName(crossed.first.to)}.',
                  '${crossed.first.task.name} is now ${diffName(crossed.first.to)}.'),
              style: x.lead.copyWith(fontSize: 19),
            ),
          ),
      ],
    );
  }
}

class _Comeback extends StatelessWidget {
  const _Comeback(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final r = x.stats.comeback!;
    final resume = x.stats.toResume;
    final l = x.look;
    Widget bar(String label, double v, double a) => _Anim(
          x,
          a,
          a + 0.4,
          (_, t) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: x.body)),
              Text('${(v * 100).round()}%',
                  style: WayFonts.mono(size: 15, weight: FontWeight.w700, color: l.fg)),
            ]),
            const SizedBox(height: 6),
            Container(
              height: 22,
              decoration: BoxDecoration(
                color: l.fg.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: math.max(0.06, v * t),
                child: Container(
                  decoration: BoxDecoration(
                    color: l.dark ? l.strong : l.fg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            ),
          ]),
        );
    final p = x.period;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('La rimonta del mese', 'Comeback of the month'), style: x.kicker)),
        _In(
          x,
          0.08,
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text('${r.task.name}.', style: x.hero(62).copyWith(color: l.fg)),
          ),
        ),
        const SizedBox(height: 10),
        _In(
          x,
          0.15,
          Text(
            x.t('Era arrugginita, ora è quasi pulita.',
                'It was rusty, now it’s almost clean.'),
            style: x.body,
          ),
        ),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        bar(x.t('Inizio ${p.yearly ? 'anno' : 'mese'}', 'Start of ${p.yearly ? 'year' : 'month'}'), r.before, 0.25),
        const SizedBox(height: 16),
        bar(x.t('Fine ${p.yearly ? 'anno' : 'mese'}', 'End of ${p.yearly ? 'year' : 'month'}'), r.after, 0.4),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(x.t('Ruggine della task', 'Task rust'),
              style: WayFonts.ui(size: 12.5, weight: FontWeight.w700, color: l.soft)),
        ),
      ]),
      bottom: [
        if (resume != null)
          _In(
            x,
            0.75,
            _Card(
              x,
              label: x.t('Da riprendere', 'To pick up again'),
              text: x.t(
                  '${resume.task.name}: ${resume.done} volte su ${resume.scheduled}. Ruggine al ${(resume.after * 100).round()}%.',
                  '${resume.task.name}: ${resume.done} of ${resume.scheduled}. Rust at ${(resume.after * 100).round()}%.'),
            ),
          ),
      ],
    );
  }
}

class _Bonus extends StatelessWidget {
  const _Bonus(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final l = x.look;
    final share = s.points <= 0 ? 0.0 : s.bonusPoints / s.points;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('La costanza ti ha regalato', 'Consistency gave you'),
            style: x.kicker)),
        _Count(x, s.bonusPoints, x.hero(100), prefix: '+'),
        _In(x, 0.15, Text(x.t('punti bonus.', 'bonus points.'), style: x.lead)),
      ],
      middle: _Anim(
        x,
        0.25,
        0.85,
        (_, v) => Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: 64,
            child: Row(children: [
              Expanded(
                flex: math.max(1, ((1 - share) * 1000).round()),
                child: Container(
                  decoration: BoxDecoration(
                    color: l.fg.withValues(alpha: 0.25),
                    borderRadius:
                        const BorderRadius.horizontal(left: Radius.circular(16)),
                  ),
                ),
              ),
              Expanded(
                flex: math.max(1, (share * 1000 * v).round()),
                child: Container(
                  decoration: BoxDecoration(
                    color: l.dark ? l.strong : l.fg,
                    borderRadius:
                        const BorderRadius.horizontal(right: Radius.circular(16)),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: Text(x.t('punti delle task', 'task points'),
                    style: WayFonts.ui(size: 12.5, weight: FontWeight.w700, color: l.soft))),
            Text(x.t('bonus ${(share * 100).round()}%', 'bonus ${(share * 100).round()}%'),
                style: WayFonts.ui(size: 12.5, weight: FontWeight.w800, color: l.fg)),
          ]),
        ]),
      ),
      bottom: [
        _In(
          x,
          0.75,
          Text(
            x.t('Il bonus cresce con i giorni di fila e si mangia la ruggine: più sei regolare, più vale ogni task.',
                'The bonus grows with your streak and shrinks with rust: the steadier you are, the more each task is worth.'),
            style: x.body,
          ),
        ),
      ],
    );
  }
}

class _Goals extends StatelessWidget {
  const _Goals(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final gs = x.stats.goals;
    final g = gs.first;
    final l = x.look;
    final unit = g.goal.symbol(x.it);
    final delta = g.to - g.from;
    final dec = g.goal.unit == GoalUnit.kg ||
            g.goal.unit == GoalUnit.distance ||
            g.goal.unit == GoalUnit.sprint ||
            delta.abs() % 1 != 0
        ? 1
        : 0;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Verso ${g.goal.name}', 'Towards ${g.goal.name}'),
            style: x.kicker, maxLines: 2)),
        _Count(x, delta.abs(), x.hero(80),
            decimals: dec,
            prefix: delta < 0 ? '−' : '+',
            suffix: unit.isEmpty ? '' : ' $unit'),
        _In(
          x,
          0.15,
          Text(
            x.t('da ${x.fmt(g.from, decimals: dec)} a ${x.fmt(g.to, decimals: dec)}',
                'from ${x.fmt(g.from, decimals: dec)} to ${x.fmt(g.to, decimals: dec)}'),
            style: x.lead.copyWith(fontSize: 21),
          ),
        ),
      ],
      middle: SizedBox(
        width: 230,
        height: 230,
        child: _Anim(
          x,
          0.2,
          0.9,
          (_, v) => CustomPaint(
            painter: _RingPainter(
              value: g.progress * v,
              track: l.fg.withValues(alpha: 0.15),
              color: l.dark ? l.strong : l.fg,
            ),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${(g.progress * 100 * v).round()}%',
                    style: WayFonts.mono(size: 32, weight: FontWeight.w700, color: l.fg)),
                SizedBox(
                  width: 140,
                  child: Text(
                    x.t('della strada fino a ${x.fmt(g.goal.target, decimals: dec)}',
                        'of the way to ${x.fmt(g.goal.target, decimals: dec)}'),
                    textAlign: TextAlign.center,
                    style: WayFonts.ui(size: 12.5, color: l.soft),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
      bottom: [
        for (final o in gs.skip(1).take(2))
          _In(
            x,
            0.75,
            _Card(
              x,
              label: o.goal.name,
              text: x.t('${(o.progress * 100).round()}% della strada',
                  '${(o.progress * 100).round()}% of the way'),
              value: '${x.fmt(o.from, decimals: o.from % 1 == 0 && o.to % 1 == 0 ? 0 : 1)} → ${x.fmt(o.to, decimals: o.from % 1 == 0 && o.to % 1 == 0 ? 0 : 1)}',
            ),
          ),
      ],
    );
  }
}

class _Badges extends ConsumerWidget {
  const _Badges(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final ids = x.stats.badges;
    final l = x.look;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('In bacheca ${x.inPeriod}', 'Added to your shelf ${x.inPeriod}'),
            style: x.kicker)),
        _Count(x, ids.length.toDouble(), x.hero(120)),
        _In(x, 0.15,
            Text(ids.length == 1 ? x.t('badge nuovo.', 'new badge.') : x.t('badge nuovi.', 'new badges.'),
                style: x.lead)),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < ids.length && i < 4; i++)
          _In(
            x,
            0.25 + i * 0.1,
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: l.dark ? _c.surface : l.panel,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(children: [
                Icon(Icons.workspace_premium_rounded, color: _c.accent, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(badgeLabel(context, data, ids[i]),
                      style: WayFonts.ui(
                          size: 15, weight: FontWeight.w700, color: _c.ink)),
                ),
              ]),
            ),
          ),
        if (ids.length > 4)
          Text(x.t('e altri ${ids.length - 4}', 'and ${ids.length - 4} more'),
              style: x.body),
      ]),
    );
  }
}

class _Compare extends StatelessWidget {
  const _Compare(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final p = s.prev!;
    final l = x.look;
    final prevName = wrappedPeriodName(context, x.period.previous);
    final rows = [
      (x.t('Giorni presenti', 'Days present'), s.present.toDouble(), p.present.toDouble(), ''),
      (x.t('Media del giorno', 'Daily average'), s.avgPct, p.avgPct, '%'),
      (x.t('Punti', 'Points'), s.points, p.points, ''),
    ];
    final wins = rows.where((r) => r.$2 > r.$3).length;
    return _Layout(
      top: [
        _In(x, 0, Text(x.t('Tu contro te', 'You vs you'), style: x.kicker)),
        _In(
          x,
          0.08,
          Text(
            wins >= 2
                ? x.t('${_cap(x.periodName)} batte $prevName $wins a ${3 - wins}.',
                    '${_cap(x.periodName)} beats $prevName $wins to ${3 - wins}.')
                : x.t('${_cap(prevName)} batte ${x.periodName} ${3 - wins} a $wins. Si rilancia.',
                    '${_cap(prevName)} beats ${x.periodName} ${3 - wins} to $wins. Rematch.'),
            style: x.hero(44).copyWith(color: l.fg),
          ),
        ),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 18),
          _Anim(x, 0.2 + i * 0.12, 0.6 + i * 0.12, (_, v) {
            final r = rows[i];
            final m = math.max(1.0, math.max(r.$2, r.$3));
            final up = r.$2 >= r.$3;
            Widget line(double val, bool now) => Row(children: [
                  SizedBox(
                    width: 74,
                    child: Text(now ? _cap(x.periodName) : _cap(prevName),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(size: 12, weight: FontWeight.w700, color: l.soft)),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: math.max(0.03, val / m * v),
                        child: Container(
                          height: 16,
                          decoration: BoxDecoration(
                            color: now
                                ? (l.dark ? l.strong : l.fg)
                                : l.fg.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]);
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(r.$1, style: x.body.copyWith(fontWeight: FontWeight.w800))),
                Text('${x.fmt(r.$2)}${r.$4}',
                    style: WayFonts.mono(size: 15, weight: FontWeight.w700, color: l.fg)),
                Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                    size: 16, color: l.fg),
              ]),
              const SizedBox(height: 6),
              line(r.$2, true),
              const SizedBox(height: 4),
              line(r.$3, false),
            ]);
          }),
        ],
      ]),
    );
  }
}

// ----------------------------------------------------------- tipo WAY

class _TypeCard extends StatefulWidget {
  const _TypeCard(this.x);
  final _SlideCtx x;

  @override
  State<_TypeCard> createState() => _TypeCardState();
}

class _TypeCardState extends State<_TypeCard> {
  final _shot = GlobalKey();
  bool _sharing = false;

  String _desc(WayType t) {
    final x = widget.x;
    return switch (t) {
      WayType.metronome => x.t(
          'Costante più che esplosivo: ci sei quasi sempre e chiudi le task senza strafare.',
          'Steady rather than explosive: you show up and close tasks without overdoing it.'),
      WayType.engine => x.t(
          'Costante e oltre il target: non ti limiti a esserci, alzi l’asticella.',
          'Steady and over target: you don’t just show up, you raise the bar.'),
      WayType.spark => x.t(
          'Quando ci sei vai forte, ma non ci sei sempre.',
          'When you’re in, you go hard. You’re just not always in.'),
      WayType.explorer => x.t(
          'Stai ancora trovando il tuo ritmo: è il momento di provare e aggiustare.',
          'Still finding your rhythm: the time to try things and adjust.'),
    };
  }

  String _hint(WayType t) {
    final x = widget.x;
    final next = x.period.yearly ? x.t('il prossimo anno', 'next year') : x.t('il prossimo mese', 'next month');
    return switch (t) {
      WayType.metronome => x.t('Per diventare Il Motore $next: supera il target più spesso.',
          'To become The Engine $next: beat your target more often.'),
      WayType.engine => x.t('Resta Il Motore $next: dove sei sempre oltre, prova un level up.',
          'Stay The Engine $next: where you’re always over, try a level up.'),
      WayType.spark => x.t('Per diventare Il Motore $next: presentati più spesso, anche con giornate leggere.',
          'To become The Engine $next: show up more often, even on light days.'),
      WayType.explorer => x.t('Per diventare Il Metronomo $next: poche task, chiuse spesso.',
          'To become The Metronome $next: fewer tasks, closed often.'),
    };
  }

  Future<void> _share(Rect origin) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final x = widget.x;
    final text = x.t(
        'Il mio ${x.periodName} su WAY: ${wrappedTypeName(context, x.stats.type)}',
        'My ${x.periodName} on WAY: ${wrappedTypeName(context, x.stats.type)}');
    final failed = context.s.shareFailed;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final b = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 3);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/way_wrapped_${widget.x.period.key}.png');
      await f.writeAsBytes(png!.buffer.asUint8List());
      await Share.shareXFiles([XFile(f.path)],
          text: text, sharePositionOrigin: origin);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.x;
    final s = x.stats;
    final type = s.type;
    final prev = s.prev;
    final prevOk = prev != null && prev.present >= 5;
    final ink = _c.accentInk;
    Widget stat(String v, String k) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v,
                maxLines: 1,
                style: WayFonts.mono(size: 17, weight: FontWeight.w700, color: ink)),
            Text(k,
                style: WayFonts.ui(size: 11.5, weight: FontWeight.w700, color: ink)),
          ]),
        );
    final peak = s.peakMinute;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _In(
        x,
        0,
        Text(
            x.period.yearly
                ? x.t('Il tuo tipo del ${x.periodName}', 'Your type for ${x.periodName}')
                : x.t('Il tuo tipo di ${x.periodName}', 'Your type for ${x.periodName}'),
            style: x.kicker),
      ),
      const SizedBox(height: 12),
      Expanded(
        child: _Anim(
          x,
          0.05,
          0.4,
          curve: Curves.easeOutBack,
          (_, v) => Transform.scale(
            scale: 0.85 + 0.15 * v,
            child: Opacity(
              opacity: v.clamp(0.0, 1.0),
              child: RepaintBoundary(
                key: _shot,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                  decoration: BoxDecoration(
                    color: _c.accent,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                        'WAY · ${x.periodName.toUpperCase()}${x.period.yearly ? '' : ' ${x.period.year}'}',
                        style: WayFonts.label(size: 11, color: ink)),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(wrappedTypeName(context, type),
                          style: WayFonts.display(
                              size: 44, color: ink, letterSpacing: -2, height: 1)),
                    ),
                    const SizedBox(height: 8),
                    Text(_desc(type),
                        style: WayFonts.ui(
                            size: 14.5, weight: FontWeight.w600, color: ink, height: 1.35)),
                    const SizedBox(height: 14),
                    Expanded(
                      child: _Quadrant(
                        x: x,
                        c: s.consistency,
                        p: s.push,
                        prevC: prevOk ? prev.consistency : null,
                        prevP: prevOk ? prev.push : null,
                        prevName: wrappedPeriodName(context, x.period.previous),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(
                          child: Text(x.t('costanza →', 'consistency →'),
                              style: WayFonts.ui(size: 11, weight: FontWeight.w700, color: ink.withValues(alpha: 0.7)))),
                      Text(x.t('↑ oltre il target', '↑ over target'),
                          style: WayFonts.ui(size: 11, weight: FontWeight.w700, color: ink.withValues(alpha: 0.7))),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      stat('${s.present}/${s.counted}', x.t('giorni', 'days')),
                      stat('${s.avgPct.round()}%', x.t('media', 'average')),
                      stat('+${s.levelsGained}', x.t('livelli', 'levels')),
                      stat(peak == null ? x.fmt(s.totalDone) : x.clock(peak),
                          peak == null ? x.t('task', 'tasks') : x.t('ora top', 'peak')),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      _In(x, 0.5, Text(_hint(type), style: x.body.copyWith(color: x.look.soft))),
      const SizedBox(height: 16),
      _In(
        x,
        0.6,
        Row(children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: Builder(builder: (btnCtx) => FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _c.accent,
                  foregroundColor: _c.accentInk,
                  shape: const StadiumBorder(),
                  textStyle: WayFonts.ui(size: 16, weight: FontWeight.w800),
                ),
                onPressed: _sharing ? null : () => _share(shareOrigin(btnCtx)),
                icon: const Icon(Icons.ios_share_rounded, size: 19),
                label: Text(x.t('Condividi', 'Share')),
              )),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 52,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _c.ink,
                  side: BorderSide(color: _c.surface3),
                  shape: const StadiumBorder(),
                  textStyle: WayFonts.ui(size: 16, weight: FontWeight.w700),
                ),
                onPressed: x.onReplay,
                child: Text(x.t('Rivedi', 'Replay')),
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _Quadrant extends StatelessWidget {
  const _Quadrant({
    required this.x,
    required this.c,
    required this.p,
    required this.prevC,
    required this.prevP,
    required this.prevName,
  });
  final _SlideCtx x;
  final double c;
  final double p;
  final double? prevC;
  final double? prevP;
  final String prevName;

  @override
  Widget build(BuildContext context) {
    final ink = _c.accentInk;
    // Le soglie dei tipi (0.7 e 0.35) cadono sulle linee di mezzo.
    double fx(double v) => v < 0.7 ? v / 0.7 * 0.5 : 0.5 + (v - 0.7) / 0.3 * 0.5;
    double fy(double v) => v < 0.35 ? v / 0.35 * 0.5 : 0.5 + (v - 0.35) / 0.65 * 0.5;
    final current = WrappedStats.typeOf(c, p);
    TextStyle lab(WayType t) => WayFonts.ui(
        size: 11,
        weight: t == current ? FontWeight.w800 : FontWeight.w700,
        color: ink.withValues(alpha: t == current ? 1 : 0.55));
    return LayoutBuilder(builder: (_, box) {
      final w = box.maxWidth, h = box.maxHeight;
      Offset pos(double cc, double pp) => Offset(
          (12 + (w - 24) * fx(cc)).clamp(12, w - 12),
          (h - 12 - (h - 24) * fy(pp)).clamp(12, h - 12));
      final now = pos(c, p);
      return Container(
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(left: w / 2, top: 8, bottom: 8, child: Container(width: 1, color: ink.withValues(alpha: 0.25))),
          Positioned(top: h / 2, left: 8, right: 8, child: Container(height: 1, color: ink.withValues(alpha: 0.25))),
          Positioned(left: 10, top: 8, child: Text(wrappedTypeName(context, WayType.spark), style: lab(WayType.spark))),
          Positioned(right: 10, top: 8, child: Text(wrappedTypeName(context, WayType.engine), style: lab(WayType.engine))),
          Positioned(left: 10, bottom: 8, child: Text(wrappedTypeName(context, WayType.explorer), style: lab(WayType.explorer))),
          Positioned(right: 10, bottom: 8, child: Text(wrappedTypeName(context, WayType.metronome), style: lab(WayType.metronome))),
          if (prevC != null && prevP != null) ...[
            Positioned(
              left: pos(prevC!, prevP!).dx - 7,
              top: pos(prevC!, prevP!).dy - 7,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ink.withValues(alpha: 0.5), width: 2),
                ),
              ),
            ),
            Positioned(
              left: pos(prevC!, prevP!).dx - 30,
              top: pos(prevC!, prevP!).dy + 9,
              child: SizedBox(
                width: 60,
                child: Text(prevName,
                    textAlign: TextAlign.center,
                    style: WayFonts.ui(size: 11, weight: FontWeight.w700, color: ink.withValues(alpha: 0.65))),
              ),
            ),
          ],
          Positioned(
            left: now.dx - 10,
            top: now.dy - 10,
            child: _Anim(
              x,
              0.4,
              0.7,
              curve: Curves.elasticOut,
              (_, v) => Transform.scale(
                scale: v,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: ink),
                ),
              ),
            ),
          ),
        ]),
      );
    });
  }
}

// ------------------------------------------------------------- profilo

/// Sezione del profilo: card del Wrapped piu' recente (col pallino finche'
/// non lo apri) e archivio dei precedenti.
class WrappedProfileSection extends ConsumerWidget {
  const WrappedProfileSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final s = context.s;
    final it = s.lang == AppLang.it;
    String t(String a, String b) => it ? a : b;
    if (data.tasks.isEmpty) return const SizedBox.shrink();
    final latest = data.latestWrapped;
    final archive = data.wrappedArchive(max: 6);
    final isNew = data.wrappedNew;

    Widget main;
    if (latest != null) {
      final name = wrappedPeriodName(context, latest, capital: true);
      main = Semantics(
        button: true,
        label: t('Il tuo $name, Wrapped', 'Your $name, Wrapped') +
            (isNew ? ', ${s.wrappedReady}' : ''),
        excludeSemantics: true,
        child: Material(
          color: c.accent,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => openWrapped(context, latest),
            child: Stack(children: [
              Positioned(
                right: -30,
                bottom: -46,
                child: Text(
                  latest.yearly ? '${latest.year % 100}' : '${latest.month}',
                  style: WayFonts.display(
                      size: 180,
                      color: c.accentInk.withValues(alpha: 0.08),
                      letterSpacing: -10,
                      height: 1),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        if (isNew) ...[
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                                color: c.accentInk, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          isNew ? '${s.wrappedNewTag} · WRAPPED' : 'WRAPPED',
                          style: WayFonts.label(size: 11, color: c.accentInk),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Text(
                        t('Il tuo\n$name', 'Your\n$name'),
                        style: WayFonts.display(
                            size: 34,
                            color: c.accentInk,
                            letterSpacing: -1.5,
                            height: 1),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: 220,
                        child: Text(
                          latest.yearly
                              ? t('Il racconto del tuo anno, in slide.',
                                  'Your year, told in slides.')
                              : t('Il racconto del tuo mese, in slide.',
                                  'Your month, told in slides.'),
                          style: WayFonts.ui(
                              size: 14,
                              weight: FontWeight.w600,
                              color: c.accentInk),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          color: c.accentInk,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(s.wrappedWatch,
                              style: WayFonts.ui(
                                  size: 15,
                                  weight: FontWeight.w800,
                                  color: c.accent)),
                          const SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded,
                              size: 17, color: c.accent),
                        ]),
                      ),
                    ]),
              ),
            ]),
          ),
        ),
      );
    } else {
      final now = Dates.today();
      final next = DateTime(now.year, now.month + 1, 1);
      final nextName = it
          ? Dates.months[next.month - 1]
          : _monthsEn[next.month - 1];
      main = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.surface3),
        ),
        child: Row(children: [
          Icon(Icons.auto_awesome_outlined, color: c.accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      t('Il prossimo Wrapped arriva il 1° $nextName',
                          'Your next Wrapped lands on $nextName 1'),
                      style: WayFonts.ui(
                          size: 14, weight: FontWeight.w700, color: c.ink)),
                  const SizedBox(height: 2),
                  Text(
                      t('Il racconto del mese in slide. Serve almeno $wrappedMinPresentMonth giorni di presenza.',
                          'Your month told in slides. It needs at least $wrappedMinPresentMonth days present.'),
                      style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
                ]),
          ),
        ]),
      );
    }

    const chipColors = [
      Color(0xFFB59CFF),
      Color(0xFF7DD8A6),
      Color(0xFF8AB4FF),
      Color(0xFFFF7B6E),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      main,
      if (archive.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(s.wrappedArchive,
            style: WayFonts.label(size: 11, color: c.inkFaint)),
        const SizedBox(height: 10),
        SizedBox(
          height: 84,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: archive.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final p = archive[i];
              return Material(
                color: chipColors[i % chipColors.length],
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => openWrapped(context, p),
                  child: Container(
                    width: 108,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(wrappedPeriodName(context, p, capital: true),
                            style: WayFonts.ui(
                                size: 15,
                                weight: FontWeight.w800,
                                color: c.accentInk)),
                        Text(p.yearly ? t('anno', 'year') : '${p.year}',
                            style: WayFonts.mono(
                                size: 11,
                                weight: FontWeight.w700,
                                color: c.accentInk)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ]);
  }
}
