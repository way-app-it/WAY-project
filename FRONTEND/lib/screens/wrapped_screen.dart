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
const _monthsEs = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];
const _monthsFr = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', //
  'août', 'septembre', 'octobre', 'novembre', 'décembre',
];
const _monthsShortFr = [
  'jan', 'fév', 'mar', 'avr', 'mai', 'jun', 'jul', //
  'aoû', 'sep', 'oct', 'nov', 'déc',
];
const _daysIt = [
  'lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato', //
  'domenica',
];
const _daysEn = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday',
];
const _daysEs = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', //
  'domingo',
];
const _daysFr = [
  'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', //
  'dimanche',
];

/// Un testo del Wrapped nelle quattro lingue dell'app. Tutte obbligatorie:
/// un racconto a meta' tra due lingue e' peggio di nessun racconto.
T _pick<T>(AppLang lang, T it, T en, T es, T fr) => switch (lang) {
      AppLang.it => it,
      AppLang.en => en,
      AppLang.es => es,
      AppLang.fr => fr,
    };

String _monthName(AppLang lang, int month) =>
    _pick(lang, Dates.months, _monthsEn, _monthsEs, _monthsFr)[month - 1];

/// Nome del periodo: "novembre" / "November", "2026".
String wrappedPeriodName(BuildContext context, WrappedPeriod p,
    {bool capital = false}) {
  if (p.yearly) return '${p.year}';
  final n = _monthName(context.s.lang, p.month);
  return capital ? _cap(n) : n;
}

String wrappedTypeName(BuildContext context, WayType t) {
  final lang = context.s.lang;
  return switch (t) {
    WayType.metronome => _pick(
        lang, 'Il Metronomo', 'The Metronome', 'El Metrónomo', 'Le Métronome'),
    WayType.engine =>
      _pick(lang, 'Il Motore', 'The Engine', 'El Motor', 'Le Moteur'),
    WayType.spark =>
      _pick(lang, 'La Scintilla', 'The Spark', 'La Chispa', 'L’Étincelle'),
    WayType.explorer => _pick(lang, 'L’Esploratore', 'The Explorer',
        'El Explorador', 'L’Explorateur'),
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
  bool _held = false; // dito premuto, o foglio di condivisione aperto
  bool _paused = false; // pulsante pausa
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
        // Solo il timer manda avanti: la barra piena messa a mano no.
        if (s == AnimationStatus.completed && _auto && !_last) _next();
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

  /// Con lettore di schermo o animazioni ridotte la storia non avanza da sola:
  /// si va avanti solo toccando.
  bool get _auto => !_reduced && !MediaQuery.of(context).accessibleNavigation;

  bool get _last => _i >= _formats.length - 1;

  void _start() {
    setState(() => _waiting = _formats[_i] == WrappedFormat.quiz);
    if (_reduced) {
      _enter.value = 1;
    } else {
      _enter.forward(from: 0);
    }
    _story.value = 0;
    _sync();
  }

  /// Fa correre o ferma il timer della slide secondo lo stato attuale.
  void _sync() {
    if (_last || !_auto) {
      _story.value = 1;
    } else if (_held || _paused || _waiting) {
      _story.stop();
    } else {
      _story.forward();
    }
  }

  void _go(int i) {
    if (i < 0 || i >= _formats.length) return;
    _i = i;
    _start();
  }

  void _next() {
    if (!_last) _go(_i + 1);
  }

  void _prev() => _i == 0 ? _start() : _go(_i - 1);

  void _hold(bool on) {
    setState(() => _held = on);
    if (on) {
      _enter.stop();
    } else if (_enter.value < 1 && !_reduced) {
      _enter.forward();
    }
    _sync();
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    _sync();
  }

  void _answered() {
    setState(() => _waiting = false);
    _sync();
  }

  /// Il foglio di condivisione della slide che stai guardando.
  Future<void> _share() async {
    final f = _formats[_i];
    final look = _looks[_i];
    final messenger = ScaffoldMessenger.of(context);
    final failedText = context.s.shareFailed;
    _hold(true);
    final failed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _c.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => _ShareSheet(
        period: widget.period,
        hasNames: _formatsWithNames.contains(f),
        caption: _caption(f),
        look: look,
        slide: (hideNames) => _buildSlide(
            f,
            _ctx(look,
                anim: kAlwaysCompleteAnimation,
                hideNames: hideNames,
                sharing: true)),
      ),
    );
    if (!mounted) return;
    _hold(false);
    if (failed == true) {
      messenger.showSnackBar(SnackBar(content: Text(failedText)));
    }
  }

  String _caption(WrappedFormat f) {
    final name = wrappedPeriodName(context, widget.period);
    final lang = context.s.lang;
    final mine = _pick(lang, 'Il mio $name su WAY', 'My $name on WAY',
        'Mi $name en WAY', 'Mon $name sur WAY');
    final type = f == WrappedFormat.type
        ? ': ${wrappedTypeName(context, _stats.type)}'
        : '';
    return '$mine$type · $_site';
  }

  _SlideCtx _ctx(_Look look,
          {required Animation<double> anim,
          bool hideNames = false,
          bool sharing = false}) =>
      _SlideCtx(
        stats: _stats,
        anim: anim,
        look: look,
        lang: context.s.lang,
        period: widget.period,
        periodName: wrappedPeriodName(context, widget.period),
        hideNames: hideNames,
        sharing: sharing,
        onAnswered: _answered,
        onReplay: () => _go(0),
        onShare: _share,
      );

  @override
  Widget build(BuildContext context) {
    final look = _looks[_i];
    final f = _formats[_i];
    final x = _ctx(look, anim: _enter);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: look.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: look.bg,
        // Oltre 1,2 i numeri non stanno piu' nella slide e si taglierebbero
        // ("30/30" diventava "30/3"): qui il testo parte gia' grande.
        body: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: AnimatedContainer(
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.label(size: 11, color: look.fg),
                      ),
                    ),
                    if (_auto && !_last)
                      IconButton(
                        tooltip: _paused
                            ? x.t('Riprendi', 'Resume', 'Reanudar', 'Reprendre')
                            : x.t('Metti in pausa', 'Pause', 'Pausar',
                                'Mettre en pause'),
                        onPressed: _togglePause,
                        icon: Icon(
                            _paused || _held
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            color: look.fg),
                      ),
                    // Il tipo ha gia' il suo pulsante grande; il quiz prima
                    // della risposta non ha niente da raccontare.
                    if (f != WrappedFormat.intro &&
                        f != WrappedFormat.type &&
                        !_waiting)
                      IconButton(
                        tooltip: x.t(
                            'Condividi questa slide',
                            'Share this slide',
                            'Compartir esta pantalla',
                            'Partager cet écran'),
                        onPressed: _share,
                        icon: Icon(Icons.ios_share_rounded,
                            size: 21, color: look.fg),
                      ),
                    IconButton(
                      tooltip:
                          MaterialLocalizations.of(context).closeButtonTooltip,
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
                    label: x.t(
                      'Slide precedente',
                      'Previous slide',
                      'Pantalla anterior',
                      'Écran précédent',
                    ),
                    onTap: _prev,
                    child: const SizedBox(width: 1, height: 1),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Semantics(
                    button: true,
                    label: x.t(
                      'Slide successiva',
                      'Next slide',
                      'Pantalla siguiente',
                      'Écran suivant',
                    ),
                    onTap: _next,
                    child: const SizedBox(width: 1, height: 1),
                  ),
                ),
              ]),
            ),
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

/// Altezza minima su cui si impagina una slide. Sopra questa soglia e' il
/// grafico al centro a cedere spazio ([_Layout]); solo sui telefoni ancora
/// piu' bassi si rimpicciolisce tutto, invece di tagliare il testo.
class _MinCanvas extends StatelessWidget {
  const _MinCanvas({required this.child});
  final Widget child;

  static const minHeight = 540.0;
  static const minWidth = 320.0;

  @override
  Widget build(BuildContext context) {
    final scale =
        math.max(1.0, MediaQuery.textScalerOf(context).scale(100) / 100);
    return LayoutBuilder(builder: (_, box) {
      final w = math.max(box.maxWidth, minWidth);
      final h = math.max(box.maxHeight, minHeight * scale);
      if (w == box.maxWidth && h == box.maxHeight) return child;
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

_Look _darkLook() =>
    _Look(_c.canvas, _c.ink, _c.accent, _c.inkSoft, _c.surface, _c.ink, true);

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
    required this.lang,
    required this.period,
    required this.periodName,
    required this.hideNames,
    required this.sharing,
    required this.onAnswered,
    required this.onReplay,
    required this.onShare,
  });

  final WrappedStats stats;
  final Animation<double> anim;
  final _Look look;
  final AppLang lang;
  final WrappedPeriod period;
  final String periodName;
  final VoidCallback onAnswered;
  final VoidCallback onReplay;
  final VoidCallback onShare;

  /// Immagine da condividere senza i nomi scritti dall'utente: una task puo'
  /// essere privata ("Niente alcol").
  final bool hideNames;

  /// La slide e' disegnata dentro l'immagine da condividere.
  final bool sharing;

  bool get it => lang == AppLang.it;

  String t(String it, String en, String es, String fr) =>
      _pick(lang, it, en, es, fr);

  String name(Task task) => hideNames
      ? t('una task', 'one task', 'una tarea', 'une tâche')
      : task.name;

  /// "a novembre" / "in November", "nel 2026" / "in 2026".
  String get inPeriod => t(period.yearly ? 'nel $periodName' : 'a $periodName',
      'in $periodName', 'en $periodName', 'en $periodName');

  /// Numero per la lingua scelta, arrotondato (mai troncato) ai [decimals].
  String fmt(num v, {int decimals = 0}) {
    final parts = v.abs().toStringAsFixed(decimals).split('.');
    final s = parts.first;
    final sep = t('.', ',', '.', '\u202f');
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(sep);
      b.write(s[i]);
    }
    if (decimals > 0) b.write('${t(',', '.', ',', ',')}${parts.last}');
    final zero = parts.every((p) => int.parse(p) == 0);
    return v < 0 && !zero ? '−$b' : '$b';
  }

  String dayName(int w) => _pick(lang, _daysIt, _daysEn, _daysEs, _daysFr)[w];

  String date(DateTime d) => '${dayName(Dates.weekdayIndex(d))} ${d.day}';

  /// "27 settembre" / "September 27".
  String longDate(DateTime d) {
    final m = _monthName(lang, d.month);
    return t(d.day == 1 ? '1° $m' : '${d.day} $m', '$m ${d.day}',
        '${d.day} de $m', d.day == 1 ? '1er $m' : '${d.day} $m');
  }

  String clock(int minute) =>
      '${minute ~/ 60}:${(minute % 60).toString().padLeft(2, '0')}';

  // Stili ricorrenti.
  TextStyle get kicker => WayFonts.ui(
      size: 19, weight: FontWeight.w700, color: look.soft, height: 1.25);
  TextStyle hero([double size = 84]) => WayFonts.display(
      size: size,
      color: look.strong,
      letterSpacing: -size * 0.045,
      height: 0.98);
  TextStyle get lead => WayFonts.display(
      size: 24, color: look.fg, letterSpacing: -0.5, height: 1.18);
  TextStyle get body => WayFonts.ui(
      size: 15, weight: FontWeight.w600, color: look.fg, height: 1.4);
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
    return AnimatedBuilder(
        animation: c, builder: (ctx, _) => builder(ctx, c.value));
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
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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

/// Una riga sola: se non ci sta si stringe, senza spezzare una parola o
/// staccare il numero dal resto.
class _OneLine extends StatelessWidget {
  const _OneLine(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: child,
      );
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
              : LayoutBuilder(
                  builder: (_, box) => Center(
                    // Se manca altezza si stringe il grafico, non i testi.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: box.maxWidth,
                        child: Center(child: middle),
                      ),
                    ),
                  ),
                ),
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
        'GEN|NAIO',
        'FEB|BRAIO',
        'MAR|ZO',
        'APRI|LE',
        'MAG|GIO',
        'GIU|GNO',
        'LU|GLIO',
        'AGO|STO',
        'SET|TEM|BRE',
        'OT|TO|BRE',
        'NO|VEM|BRE',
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
                    _In(x, 0.05 + i * 0.1, Text(chunks[i], style: x.hero(118))),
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
            x.period.yearly && x.stats.trackedFrom == null
                ? x.t(
                    'Un anno di strada.\nVediamo com’è andata.',
                    'A year on the way.\nLet’s see how it went.',
                    'Un año de camino.\nVeamos cómo ha ido.',
                    'Un an de chemin.\nVoyons ce que ça a donné.')
                : x.t(
                    '$days giorni di strada.\nVediamo com’è andata.',
                    '$days days on the way.\nLet’s see how it went.',
                    '$days días de camino.\nVeamos cómo ha ido.',
                    '$days jours de chemin.\nVoyons ce que ça a donné.'),
            style: x.lead.copyWith(fontSize: 27),
          ),
        ),
        const SizedBox(height: 14),
        _In(
          x,
          0.6,
          Text(
            x.t(
              'Tocca a destra per andare avanti, a sinistra per tornare indietro. Tieni premuto per fermare.',
              'Tap right to go on, left to go back. Hold to pause.',
              'Toca a la derecha para avanzar, a la izquierda para volver. Mantén pulsado para parar.',
              'Touche à droite pour avancer, à gauche pour revenir. Maintiens appuyé pour arrêter.',
            ),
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
    final prev = s.comparable;
    final from = s.trackedFrom;
    String? note;
    if (from != null) {
      final d = x.longDate(from);
      final dal = from.day == 8 || from.day == 11 ? 'dall’' : 'dal ';
      note = x.t(
          'Si conta $dal$d, il tuo primo giorno su WAY.',
          'Counting from $d, your first day on WAY.',
          'Contando desde el $d, tu primer día en WAY.',
          'On compte à partir du $d, ton premier jour sur WAY.');
    } else if (prev != null) {
      // Quote, non giorni: un mese pieno di 30 vale quanto uno di 31.
      final a = (s.presenceShare * 100).round();
      final b = (prev.presenceShare * 100).round();
      final than = wrappedPeriodName(context, x.period.previous);
      final inThan = x.period.yearly ? 'nel $than' : 'a $than';
      if (a == b) {
        note = a == 100
            ? x.t(
                'Presenza piena, come $inThan.',
                'Full attendance, just like $than.',
                'Presencia total, igual que en $than.',
                'Présence totale, comme en $than.')
            : x.t(
                'Lo stesso ritmo di $than: costanza pura.',
                'Same rhythm as $than: pure consistency.',
                'El mismo ritmo que en $than: pura constancia.',
                'Le même rythme qu’en $than : de la pure régularité.');
      } else if (a > b) {
        note = x.t(
            'C’eri il $a% dei giorni, $inThan il $b%: più presente.',
            'You were here $a% of days, up from $b% in $than.',
            'Estuviste el $a% de los días, frente al $b% en $than.',
            'Tu étais là $a\u00a0% des jours, contre $b\u00a0% en $than.');
      } else {
        note = x.t(
            'C’eri il $a% dei giorni, $inThan il $b%: si riparte.',
            'You were here $a% of days, $b% in $than: time to pick it up.',
            'Estuviste el $a% de los días, en $than el $b%: toca retomar.',
            'Tu étais là $a\u00a0% des jours, $b\u00a0% en $than : on repart.');
      }
    }
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  'Presente',
                  'You showed up',
                  'Estuviste',
                  'Tu étais là',
                ),
                style: x.kicker)),
        _In(
          x,
          0.08,
          _OneLine(Text.rich(
            TextSpan(children: [
              TextSpan(text: '${s.present}', style: x.hero(96)),
              TextSpan(
                text: x.t(
                  ' giorni su ${s.counted}',
                  ' days of ${s.counted}',
                  ' días de ${s.counted}',
                  ' jours sur ${s.counted}',
                ),
                style: x.hero(34).copyWith(letterSpacing: -1),
              ),
            ]),
          )),
        ),
      ],
      middle: x.period.yearly ? _YearGrid(x) : _MonthGrid(x),
      bottom: [
        _In(
          x,
          0.7,
          _Card(x,
              label: x.t(
                'Filotto più lungo',
                'Longest run',
                'Racha más larga',
                'Plus longue série',
              ),
              text: x.t(
                'Giorni di fila con WAY aperto.',
                'Days in a row with WAY.',
                'Días seguidos con WAY.',
                'Jours d’affilée avec WAY.',
              ),
              value: x.t(
                '${s.presentRun} gg',
                '${s.presentRun} d',
                '${s.presentRun} d',
                '${s.presentRun} j',
              )),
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
      for (final d in _pick(x.lang, Dates.dayShort, const [
        'M', 'T', 'W', 'T', 'F', 'S', 'S', //
      ], const [
        'L', 'M', 'X', 'J', 'V', 'S', 'D', //
      ], const [
        'L', 'M', 'M', 'J', 'V', 'S', 'D', //
      ]))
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
            final state = x.stats.presence[i];
            final here = state == true;
            return Transform.scale(
              scale: v.clamp(0.0, 1.2),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: here ? on : null,
                  borderRadius: BorderRadius.circular(10),
                  // Fuori dal conto (prima di iniziare, o non ancora
                  // arrivato): niente casella, non e' un'assenza.
                  border: here || state == null
                      ? null
                      : Border.all(
                          color: l.fg.withValues(alpha: 0.22), width: 2),
                ),
                child: Text(
                  '${i + 1}',
                  style: WayFonts.mono(
                    size: 12,
                    weight: FontWeight.w700,
                    color: here
                        ? l.bg
                        : l.fg.withValues(alpha: state == null ? 0.25 : 0.55),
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
              x.lang == AppLang.fr
                  ? _monthsShortFr[m - 1]
                  : _monthName(x.lang, m).substring(0, 3),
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
                              color: switch (x.stats.presence[start + d]) {
                                true => on,
                                false => l.fg.withValues(alpha: 0.25),
                                // Fuori dal conto: solo una traccia.
                                null => l.fg.withValues(alpha: 0.07),
                              },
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

  /// Nell'immagine da condividere la risposta e' gia' svelata.
  bool get _open => _picked != null || widget.x.sharing;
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
    final perDayText = x.fmt(perDay, decimals: perDay < 3 ? 1 : 0);
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  'Indovina',
                  'Guess',
                  'Adivina',
                  'Devine',
                ),
                style: x.kicker)),
        _In(
          x,
          0.08,
          Text(
            x.t(
              'Quante task hai chiuso ${x.inPeriod}?',
              'How many tasks did you close ${x.inPeriod}?',
              '¿Cuántas tareas cerraste ${x.inPeriod}?',
              'Combien de tâches as-tu bouclées ${x.inPeriod} ?',
            ),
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
                state: !_open
                    ? 0
                    : (_options[i] == n ? 1 : (_picked == i ? -1 : 0)),
                onTap: _open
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
          opacity: _open ? 1 : 0,
          child: Text(
            _picked != null && _options[_picked!] == n
                ? x.t(
                    'Esatto: ${x.fmt(n)}. Circa $perDayText per ogni giorno in cui c’eri.',
                    'Right: ${x.fmt(n)}. About $perDayText for each day you showed up.',
                    'Exacto: ${x.fmt(n)}. Unas $perDayText por cada día que estuviste.',
                    'Exact : ${x.fmt(n)}. Environ $perDayText par jour où tu étais là.')
                : x.t(
                    'Erano ${x.fmt(n)}: circa $perDayText per ogni giorno in cui c’eri.',
                    'It was ${x.fmt(n)}: about $perDayText for each day you showed up.',
                    'Eran ${x.fmt(n)}: unas $perDayText por cada día que estuviste.',
                    'C’était ${x.fmt(n)} : environ $perDayText par jour où tu étais là.'),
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
    // Si parte dal primo giorno contato, non da mesi vuoti.
    final days = s.pcts.skip(s.firstIndex).take(s.counted).toList();
    final series = <int?>[];
    if (x.period.yearly) {
      for (var i = 0; i < days.length; i += 7) {
        final w = days.skip(i).take(7).whereType<int>().toList();
        series.add(
            w.isEmpty ? null : (w.reduce((a, b) => a + b) / w.length).round());
      }
    } else {
      series.addAll(days);
    }
    final maxV = math.max(100, series.whereType<int>().fold(0, math.max));
    final bestIdx = x.period.yearly || best == null
        ? -1
        : wrappedDaysBetween(x.period.start, best.day) - s.firstIndex;
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  'Hai messo insieme',
                  'You put together',
                  'Has reunido',
                  'Tu as cumulé',
                ),
                style: x.kicker)),
        _Count(x, s.points, x.hero(88)),
        _In(
          x,
          0.15,
          Text(
            x.t(
              'punti, con una media del ${s.avgPct.round()}%.',
              'points, averaging ${s.avgPct.round()}%.',
              'puntos, con una media del ${s.avgPct.round()}%.',
              'points, avec une moyenne de ${s.avgPct.round()}\u00a0%.',
            ),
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
              label: x.t(
                'Giorno migliore',
                'Best day',
                'Mejor día',
                'Meilleur jour',
              ),
              text: x.period.yearly
                  ? '${x.longDate(best.day)}, ${best.pct}%'
                  : '${_cap(x.date(best.day))}, ${best.pct}%',
            ),
          ),
      ],
    );
  }
}

String _cap(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Lato di un segno perche' [n] segni stiano al centro della slide.
double _dotSize(int n, double max) =>
    n <= 70 ? max : math.max(8, math.min(max, math.sqrt(72000 / n) / 1.3));

class _Perfect extends StatelessWidget {
  const _Perfect(this.x);
  final _SlideCtx x;

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final l = x.look;
    final on = l.dark ? l.strong : l.fg;
    final valid = s.pcts.whereType<int>().toList();
    final dot = _dotSize(valid.length, 26);
    final every = (valid.length / s.perfectDays).round();
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  'Giorni chiusi al 100% o più',
                  'Days closed at 100% or more',
                  'Días cerrados al 100% o más',
                  'Jours bouclés à 100\u00a0% ou plus',
                ),
                style: x.kicker)),
        _Count(x, s.perfectDays.toDouble(), x.hero(110)),
        _In(
          x,
          0.15,
          Text(
            x.t(
              'giorni perfetti su ${valid.length}.',
              'perfect days out of ${valid.length}.',
              'días perfectos de ${valid.length}.',
              'jours parfaits sur ${valid.length}.',
            ),
            style: x.lead,
          ),
        ),
      ],
      middle: Wrap(
        spacing: dot * 0.3,
        runSpacing: dot * 0.3,
        children: [
          for (var i = 0; i < valid.length; i++)
            _Anim(
              x,
              0.2 + 0.4 * i / valid.length,
              0.45 + 0.4 * i / valid.length,
              curve: Curves.easeOutBack,
              (_, v) => Transform.scale(
                scale: v.clamp(0.0, 1.2),
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: valid[i] >= 100 ? on : null,
                    border: valid[i] >= 100
                        ? null
                        : Border.all(
                            color: l.fg.withValues(alpha: 0.25), width: 2),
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
            every <= 4
                ? (every <= 1
                    ? x.t(
                        'Quasi uno al giorno: ormai è un’abitudine.',
                        'Nearly one a day: it’s a habit now.',
                        'Casi uno al día: ya es un hábito.',
                        'Presque un par jour : c’est devenu une habitude.')
                    : x.t(
                        'Circa uno ogni $every giorni: ormai è un’abitudine.',
                        'About one every $every days: it’s a habit now.',
                        'Más o menos uno cada $every días: ya es un hábito.',
                        'Environ un tous les $every jours : c’est devenu une habitude.'))
                : x.t(
                    'Ogni giorno perfetto alza il bonus costanza del giorno dopo.',
                    'Every perfect day feeds the next day’s streak bonus.',
                    'Cada día perfecto sube el bonus de constancia del día siguiente.',
                    'Chaque jour parfait augmente le bonus de régularité du lendemain.'),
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
      'lark' => x.t(
          'un’allodola.',
          'an early bird.',
          'alondra.',
          'du matin.',
        ),
      'owl' => x.t(
          'un gufo.',
          'a night owl.',
          'búho.',
          'du soir.',
        ),
      _ => x.t(
          'un tipo diurno.',
          'a daytime person.',
          'de día.',
          'de la journée.',
        ),
    };
    final share = switch (kind) {
      'lark' => s.morningShare,
      'owl' => s.eveningShare,
      _ => s.dayShare,
    };
    final when = switch (kind) {
      'lark' => x.t(
          'prima delle 10',
          'before 10am',
          'antes de las 10',
          'avant 10 h',
        ),
      'owl' => x.t(
          'dopo le 19',
          'after 7pm',
          'después de las 19',
          'après 19 h',
        ),
      _ => x.t(
          'tra le 10 e le 19',
          'between 10am and 7pm',
          'entre las 10 y las 19',
          'entre 10 h et 19 h',
        ),
    };
    final peak = s.peakMinute;
    final on = l.dark ? l.strong : l.fg;
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  'Il tuo orologio dice che sei',
                  'Your clock says you are',
                  'Tu reloj dice que eres',
                  'Ton horloge dit que tu es',
                ),
                style: x.kicker)),
        _In(x, 0.08,
            _OneLine(Text(title, style: x.hero(58).copyWith(color: l.fg)))),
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
                  Text(
                      x.t(
                        'ora di punta',
                        'peak time',
                        'hora punta',
                        'heure de pointe',
                      ),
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
            x.t(
              'Il ${(share * 100).round()}% delle tue task è chiuso $when.',
              '${(share * 100).round()}% of your tasks were closed $when.',
              'El ${(share * 100).round()}% de tus tareas se cierra $when.',
              '${(share * 100).round()}\u00a0% de tes tâches sont bouclées $when.',
            ),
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
            style:
                WayFonts.mono(size: 11, weight: FontWeight.w700, color: label)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
    // Un punto per chiusura; le chiusure vicine si impilano verso il centro.
    final sorted = [...minutes]..sort();
    // Al massimo 400 punti, presi lungo tutta la giornata: tenere solo i primi
    // farebbe sparire le chiusure della sera.
    final n = math.min(sorted.length, 400);
    final shown = (n * t).round();
    final used = <int, int>{};
    final paint = Paint()..color = dot;
    for (var i = 0; i < shown; i++) {
      final m = sorted[i * sorted.length ~/ n];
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
    final short = _pick(
      x.lang,
      const ['Lun', 'Mar', 'Mer', 'Gio', 'Ven', 'Sab', 'Dom'],
      const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
      const ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'],
      const ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'],
    );
    final strong = l.dark ? l.strong : l.fg;
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  'Il giorno in cui sei imbattibile',
                  'The day you’re unstoppable',
                  'El día en que nadie te para',
                  'Le jour où rien ne t’arrête',
                ),
                style: x.kicker)),
        _In(
          x,
          0.08,
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text('${x.dayName(best)}.',
                style: x.hero(80).copyWith(color: l.fg)),
          ),
        ),
      ],
      middle: SizedBox(
        height: 260,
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
                  final h = val == null
                      ? 4.0
                      : math.max(8.0, 170 * math.min(val, 130) / 130 * v);
                  return Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Opacity(
                          opacity: v,
                          child: Text(val == null ? '–' : '${val.round()}%',
                              style: WayFonts.mono(
                                  size: 11.5,
                                  weight: FontWeight.w700,
                                  color: l.fg)),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: h,
                          decoration: BoxDecoration(
                            color: i == best
                                ? strong
                                : l.fg.withValues(
                                    alpha: i == worst ? 0.15 : 0.38),
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(10),
                                bottom: Radius.circular(4)),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(short[i],
                            style: WayFonts.ui(
                                size: 13,
                                weight: i == best
                                    ? FontWeight.w800
                                    : FontWeight.w600,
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
            label: x.t(
              'Il tuo punto debole',
              'Your weak spot',
              'Tu punto débil',
              'Ton point faible',
            ),
            text: x.t(
              'Di ${x.dayName(worst)} scendi al ${s.weekdayAvg[worst]!.round()}%. Basta una task leggera per tenere il ritmo.',
              'On ${x.dayName(worst)} you drop to ${s.weekdayAvg[worst]!.round()}%. One light task keeps the rhythm.',
              'El ${x.dayName(worst)} bajas al ${s.weekdayAvg[worst]!.round()}%. Basta una tarea ligera para mantener el ritmo.',
              'Le ${x.dayName(worst)}, tu descends à ${s.weekdayAvg[worst]!.round()}\u00a0%. Une tâche légère suffit pour garder le rythme.',
            ),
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
          (_, t) =>
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: x.body)),
              Text('${(v * t).round()}%',
                  style: WayFonts.mono(
                      size: 18, weight: FontWeight.w700, color: l.fg)),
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
        _In(
            x,
            0,
            Text(
                x.t(
                  x.period.yearly
                      ? 'La forma del tuo anno'
                      : 'La forma del tuo mese',
                  x.period.yearly
                      ? 'The shape of your year'
                      : 'The shape of your month',
                  x.period.yearly ? 'La forma de tu año' : 'La forma de tu mes',
                  x.period.yearly
                      ? 'La forme de ton année'
                      : 'La forme de ton mois',
                ),
                style: x.kicker)),
        _In(
          x,
          0.08,
          Text(
            up
                ? x.t(
                    'In crescendo.',
                    'Crescendo.',
                    'In crescendo.',
                    'Crescendo.',
                  )
                : x.t(
                    'Partenza a razzo.',
                    'Rocket start.',
                    'Salida a tope.',
                    'Départ canon.',
                  ),
            style: x.hero(64).copyWith(color: l.fg),
          ),
        ),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        bar(
            x.t(
              'Prima metà',
              'First half',
              'Primera mitad',
              'Première moitié',
            ),
            h.first,
            !up,
            0.2),
        const SizedBox(height: 22),
        bar(
            x.t(
              'Seconda metà',
              'Second half',
              'Segunda mitad',
              'Seconde moitié',
            ),
            h.second,
            up,
            0.35),
      ]),
      bottom: [
        _In(
          x,
          0.75,
          Text(
            up
                ? x.t(
                    'Hai chiuso più forte di come hai iniziato: +${(h.second - h.first).round()} punti di media.',
                    'You finished stronger than you started: +${(h.second - h.first).round()} points on average.',
                    'Terminaste más fuerte de lo que empezaste: +${(h.second - h.first).round()} puntos de media.',
                    'Tu as fini plus fort que tu n’as commencé : +${(h.second - h.first).round()} points de moyenne.',
                  )
                : x.t(
                    'Partenza forte, poi ${(h.first - h.second).round()} punti di media in meno. La prossima volta tieni il passo dei primi giorni.',
                    'Strong start, then ${(h.first - h.second).round()} points lower on average. Next time, keep the pace of the first days.',
                    'Empezaste fuerte y luego bajaste ${(h.first - h.second).round()} puntos de media. La próxima vez, mantén el ritmo de los primeros días.',
                    'Départ fort, puis ${(h.first - h.second).round()} points de moins en moyenne. La prochaine fois, garde le rythme des premiers jours.',
                  ),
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
          '${t.done} of ${t.scheduled} · run of ${t.bestRun}',
          '${t.done} de ${t.scheduled} · racha de ${t.bestRun}',
          '${t.done} sur ${t.scheduled} · série de ${t.bestRun}',
        );
    final totalPts = x.stats.tasks.fold(0.0, (a, t) => a + t.points);
    final share = totalPts <= 0 ? 0 : first.points / totalPts;
    // "Mai mollata" solo se e' vero.
    final loyal = first.rate >= 0.9;
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  x.period.yearly
                      ? 'Le tue task dell’anno'
                      : 'Le tue task del mese',
                  x.period.yearly
                      ? 'Your top tasks this year'
                      : 'Your top tasks this month',
                  x.period.yearly ? 'Tus tareas del año' : 'Tus tareas del mes',
                  x.period.yearly
                      ? 'Tes tâches de l’année'
                      : 'Tes tâches du mois',
                ),
                style: x.kicker)),
        _In(
          x,
          0.08,
          Text(
              x.t(
                loyal
                    ? 'Quella che non hai mai mollato.'
                    : 'Quella che hai fatto di più.',
                loyal
                    ? 'The one you never dropped.'
                    : 'The one you did the most.',
                loyal ? 'La que nunca soltaste.' : 'La que más hiciste.',
                loyal
                    ? 'Celle que tu n’as jamais lâchée.'
                    : 'Celle que tu as faite le plus.',
              ),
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
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_cap(x.name(first.task)),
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
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_cap(x.name(top[i].task)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WayFonts.ui(
                                size: 17,
                                weight: FontWeight.w700,
                                color: l.fg)),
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
              x.t(
                '${_cap(x.name(first.task))} vale da sola il ${(share * 100).round()}% dei tuoi punti.',
                '${_cap(x.name(first.task))} alone is ${(share * 100).round()}% of your points.',
                '${_cap(x.name(first.task))} vale por sí sola el ${(share * 100).round()}% de tus puntos.',
                '${_cap(x.name(first.task))} vaut à elle seule ${(share * 100).round()}\u00a0% de tes points.',
              ),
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
    final unit = _dotSize(n * 2, 30);
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  'La tua serie più lunga',
                  'Your longest streak',
                  'Tu racha más larga',
                  'Ta plus longue série',
                ),
                style: x.kicker)),
        _Count(x, n.toDouble(), x.hero(120), suffix: ''),
        _In(
            x,
            0.15,
            Text(
                x.t(
                  'volte di fila con ${x.name(t.task)}.',
                  'times in a row: ${x.name(t.task)}.',
                  'veces seguidas con ${x.name(t.task)}.',
                  'fois d’affilée avec ${x.name(t.task)}.',
                ),
                style: x.lead)),
      ],
      middle: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var i = 0; i < n; i++)
            _Anim(
              x,
              0.25 + 0.5 * i / n,
              0.4 + 0.5 * i / n,
              curve: Curves.easeOutBack,
              (_, v) => Transform.scale(
                scale: v.clamp(0.0, 1.2),
                child: Container(
                  width: unit,
                  height: unit * 0.47,
                  decoration: BoxDecoration(
                    color: on,
                    borderRadius: BorderRadius.circular(unit / 4),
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
            x.t(
              '${t.done} volte su ${t.scheduled} in programma.',
              '${t.done} of ${t.scheduled} planned times.',
              '${t.done} de ${t.scheduled} veces previstas.',
              '${t.done} fois sur ${t.scheduled} prévues.',
            ),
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
    // Le quantita' non hanno un'unita' ("90" di che cosa?): il numero che si
    // capisce da solo e' quante volte ci sta il target.
    final times = x.stats.topVolumeTimes;
    final shown = math.min(times, 366);
    final side = _dotSize(shown, 22);
    String q(double v) => x.fmt(v, decimals: v % 1 == 0 ? 0 : 1);
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.period.yearly
                    ? x.t('Il numero dell’anno', 'The number of the year',
                        'El número del año', 'Le chiffre de l’année')
                    : x.t('Il numero del mese', 'The number of the month',
                        'El número del mes', 'Le chiffre du mois'),
                style: x.kicker)),
        _Count(x, times.toDouble(), x.hero(104), suffix: '×'),
        _In(
            x,
            0.15,
            Text(
                x.t(
                    'il target di ${x.name(t.task)}.',
                    'your target for ${x.name(t.task)}.',
                    'el objetivo de ${x.name(t.task)}.',
                    'l’objectif de ${x.name(t.task)}.'),
                style: x.lead)),
      ],
      middle: _Anim(
        x,
        0.3,
        0.9,
        (_, v) => Wrap(
          spacing: side * 0.28,
          runSpacing: side * 0.28,
          children: [
            for (var i = 0; i < shown; i++)
              Opacity(
                opacity: i / shown <= v ? 1 : 0,
                child: Container(
                  width: side,
                  height: side,
                  decoration: BoxDecoration(
                    color: l.dark ? l.strong : l.fg,
                    borderRadius: BorderRadius.circular(side * 0.28),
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
            label: x.t('In totale', 'In total', 'En total', 'Au total'),
            text: x.t(
                '${q(t.volume)}, con il target di oggi a ${q(t.task.target)}.',
                '${q(t.volume)}, with today’s target at ${q(t.task.target)}.',
                '${q(t.volume)}, con el objetivo de hoy en ${q(t.task.target)}.',
                '${q(t.volume)}, avec l’objectif d’aujourd’hui à ${q(t.task.target)}.'),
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
    final full = a.days ~/ 30;
    final left = a.days % 30 == 0 ? 0 : 30 - a.days % 30;
    final rings = left == 0 ? full : full + 1;
    final ring =
        rings == 1 ? 220.0 : (rings == 2 ? 140.0 : (rings <= 6 ? 96.0 : 68.0));
    final others = x.stats.abstinence.skip(1).where((e) => e.days > 0).toList();
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.hideNames
                    ? x.t('Un’astinenza', 'Staying off it', 'Una abstinencia',
                        'Une abstinence')
                    : a.task.name,
                style: x.kicker)),
        _Count(x, a.days.toDouble(), x.hero(120)),
        _In(
            x,
            0.15,
            Text(
                x.t(
                  'giorni puliti di fila.',
                  'days clean in a row.',
                  'días limpios seguidos.',
                  'jours sans craquer d’affilée.',
                ),
                style: x.lead)),
      ],
      // Un anello pieno ogni 30 giorni, piu' quello in corso: un traguardo
      // lungo non torna mai a sembrare appena iniziato.
      middle: _Anim(
        x,
        0.2,
        0.9,
        (_, v) => Column(mainAxisSize: MainAxisSize.min, children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: ring * 0.12,
            runSpacing: ring * 0.12,
            children: [
              for (var i = 0; i < rings; i++)
                SizedBox(
                  width: ring,
                  height: ring,
                  child: CustomPaint(
                    painter: _RingPainter(
                      value: ((a.days * v - i * 30) / 30).clamp(0.0, 1.0),
                      track: l.fg.withValues(alpha: 0.15),
                      color: l.dark ? l.strong : l.fg,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            left == 0
                ? (full == 1
                    ? x.t('30 giorni pieni', '30 full days',
                        '30 días completos', '30 jours complets')
                    : x.t('$full mesi pieni', '$full full months',
                        '$full meses completos', '$full mois complets'))
                : x.t(
                    'Mese ${full + 1}: ${left == 1 ? 'manca 1 giorno' : 'mancano $left giorni'}',
                    'Month ${full + 1}: $left ${left == 1 ? 'day' : 'days'} to go',
                    'Mes ${full + 1}: ${left == 1 ? 'falta 1 día' : 'faltan $left días'}',
                    'Mois ${full + 1} : encore $left ${left == 1 ? 'jour' : 'jours'}'),
            textAlign: TextAlign.center,
            style:
                WayFonts.mono(size: 17, weight: FontWeight.w700, color: l.fg),
          ),
        ]),
      ),
      bottom: [
        for (final o in others.take(2))
          _In(
            x,
            0.75,
            _Card(x,
                label: x.hideNames
                    ? x.t('Un’altra', 'Another one', 'Otra', 'Une autre')
                    : o.task.name,
                text: x.t(
                  'Anche qui tieni duro.',
                  'Holding on here too.',
                  'Aquí también aguantas.',
                  'Ici aussi, tu tiens bon.',
                ),
                value: x.t(
                  '${o.days} gg',
                  '${o.days} d',
                  '${o.days} d',
                  '${o.days} j',
                )),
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
    // Lo spessore segue la misura: 20 px sull'anello grande.
    final w = size.shortestSide / 12;
    final r = (size.shortestSide - w) / 2;
    final c = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, p..color = track);
    if (value <= 0) return; // il tratto tondo lascerebbe un punto pieno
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
          Difficulty.easy => x.t(
              'Facile',
              'Easy',
              'Fácil',
              'Facile',
            ),
          Difficulty.media => x.t(
              'Media',
              'Medium',
              'Media',
              'Moyenne',
            ),
          Difficulty.hard => x.t(
              'Difficile',
              'Hard',
              'Difícil',
              'Difficile',
            ),
        };
    final crossed = ups
        .where((u) => difficultyForLevel(u.to) != difficultyForLevel(u.from))
        .toList();
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  x.period.yearly
                      ? 'Quest’anno hai sbloccato'
                      : 'Questo mese hai sbloccato',
                  x.period.yearly
                      ? 'This year you unlocked'
                      : 'This month you unlocked',
                  x.period.yearly
                      ? 'Este año desbloqueaste'
                      : 'Este mes desbloqueaste',
                  x.period.yearly
                      ? 'Cette année, tu as débloqué'
                      : 'Ce mois-ci, tu as débloqué',
                ),
                style: x.kicker)),
        _In(
          x,
          0.08,
          _OneLine(Text(
            s.levelsGained == 1
                ? x.t(
                    '1 livello',
                    '1 level',
                    '1 nivel',
                    '1 niveau',
                  )
                : x.t(
                    '${s.levelsGained} livelli',
                    '${s.levelsGained} levels',
                    '${s.levelsGained} niveles',
                    '${s.levelsGained} niveaux',
                  ),
            style: x.hero(84).copyWith(color: l.fg),
          )),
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
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_cap(x.name(ups[i].task)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WayFonts.ui(
                                size: 16,
                                weight: FontWeight.w700,
                                color: _c.ink)),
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
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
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
        if (s.levelUps.length > ups.length)
          _In(
            x,
            0.7,
            Text(
                x.t(
                    'e altre ${s.levelUps.length - ups.length} task',
                    'and ${s.levelUps.length - ups.length} more tasks',
                    'y ${s.levelUps.length - ups.length} tareas más',
                    'et ${s.levelUps.length - ups.length} autres tâches'),
                style: x.body),
          ),
        if (crossed.isNotEmpty)
          _In(
            x,
            0.8,
            Text(
              x.t(
                '${_cap(x.name(crossed.first.task))} è diventata ${diffName(crossed.first.to)}.',
                '${_cap(x.name(crossed.first.task))} is now ${diffName(crossed.first.to)}.',
                '${_cap(x.name(crossed.first.task))} ahora es ${diffName(crossed.first.to)}.',
                '${_cap(x.name(crossed.first.task))} est maintenant ${diffName(crossed.first.to)}.',
              ),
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
          (_, t) =>
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: x.body)),
              Text('${(v * 100).round()}%',
                  style: WayFonts.mono(
                      size: 15, weight: FontWeight.w700, color: l.fg)),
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
                // A zero la barra e' vuota: niente ruggine, niente segno.
                widthFactor: v < 0.005 ? 0 : math.max(0.06, v * t),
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
        _In(
            x,
            0,
            Text(
                x.t(
                  x.period.yearly
                      ? 'La rimonta dell’anno'
                      : 'La rimonta del mese',
                  x.period.yearly
                      ? 'Comeback of the year'
                      : 'Comeback of the month',
                  x.period.yearly
                      ? 'La remontada del año'
                      : 'La remontada del mes',
                  x.period.yearly
                      ? 'Le retour de l’année'
                      : 'Le retour du mois',
                ),
                style: x.kicker)),
        _In(
          x,
          0.08,
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text('${_cap(x.name(r.task))}.',
                style: x.hero(62).copyWith(color: l.fg)),
          ),
        ),
        const SizedBox(height: 10),
        _In(
          x,
          0.15,
          Text(
            x.t(
              r.after < 0.005
                  ? 'Era arrugginita, ora è pulita.'
                  : r.after <= 0.2
                      ? 'Era arrugginita, ora è quasi pulita.'
                      : 'Era più arrugginita: ora la ruggine è scesa.',
              r.after < 0.005
                  ? 'It was rusty, now it’s clean.'
                  : r.after <= 0.2
                      ? 'It was rusty, now it’s almost clean.'
                      : 'It was rustier: the rust has come down.',
              r.after < 0.005
                  ? 'Estaba oxidada, ahora está limpia.'
                  : r.after <= 0.2
                      ? 'Estaba oxidada, ahora está casi limpia.'
                      : 'Estaba más oxidada: el óxido ha bajado.',
              r.after < 0.005
                  ? 'Elle était rouillée, elle est propre.'
                  : r.after <= 0.2
                      ? 'Elle était rouillée, elle est presque propre.'
                      : 'Elle était plus rouillée : la rouille a baissé.',
            ),
            style: x.body,
          ),
        ),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        bar(
            x.t(
              'Inizio ${p.yearly ? 'anno' : 'mese'}',
              'Start of ${p.yearly ? 'year' : 'month'}',
              'Inicio del ${p.yearly ? 'año' : 'mes'}',
              'Début ${p.yearly ? 'de l’année' : 'du mois'}',
            ),
            r.before,
            0.25),
        const SizedBox(height: 16),
        bar(
            x.t(
              'Fine ${p.yearly ? 'anno' : 'mese'}',
              'End of ${p.yearly ? 'year' : 'month'}',
              'Fin del ${p.yearly ? 'año' : 'mes'}',
              'Fin ${p.yearly ? 'de l’année' : 'du mois'}',
            ),
            r.after,
            0.4),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
              x.t(
                'Ruggine della task',
                'Task rust',
                'Óxido de la tarea',
                'Rouille de la tâche',
              ),
              style: WayFonts.ui(
                  size: 12.5, weight: FontWeight.w700, color: l.soft)),
        ),
      ]),
      bottom: [
        if (resume != null)
          _In(
            x,
            0.75,
            _Card(
              x,
              label: x.t(
                'Da riprendere',
                'To pick up again',
                'Para retomar',
                'À reprendre',
              ),
              text: x.t(
                '${_cap(x.name(resume.task))}: ${resume.done} volte su ${resume.scheduled}. Ruggine al ${(resume.after * 100).round()}%.',
                '${_cap(x.name(resume.task))}: ${resume.done} of ${resume.scheduled}. Rust at ${(resume.after * 100).round()}%.',
                '${_cap(x.name(resume.task))}: ${resume.done} de ${resume.scheduled}. Óxido al ${(resume.after * 100).round()}%.',
                '${_cap(x.name(resume.task))} : ${resume.done} sur ${resume.scheduled}. Rouille à ${(resume.after * 100).round()}\u00a0%.',
              ),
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
        _In(
            x,
            0,
            Text(
                x.t(
                  'La costanza ti ha regalato',
                  'Consistency gave you',
                  'La constancia te ha dado',
                  'La régularité t’a offert',
                ),
                style: x.kicker)),
        _Count(x, s.bonusPoints, x.hero(100), prefix: '+'),
        _In(
            x,
            0.15,
            Text(
                x.t(
                  'punti bonus.',
                  'bonus points.',
                  'puntos de bonus.',
                  'points bonus.',
                ),
                style: x.lead)),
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
                    borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(16)),
                  ),
                ),
              ),
              Expanded(
                flex: math.max(1, (share * 1000 * v).round()),
                child: Container(
                  decoration: BoxDecoration(
                    color: l.dark ? l.strong : l.fg,
                    borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(16)),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: Text(
                    x.t(
                      'punti delle task',
                      'task points',
                      'puntos de las tareas',
                      'points des tâches',
                    ),
                    style: WayFonts.ui(
                        size: 12.5, weight: FontWeight.w700, color: l.soft))),
            Text(
                x.t(
                  'bonus ${(share * 100).round()}%',
                  'bonus ${(share * 100).round()}%',
                  'bonus ${(share * 100).round()}%',
                  'bonus ${(share * 100).round()}\u00a0%',
                ),
                style: WayFonts.ui(
                    size: 12.5, weight: FontWeight.w800, color: l.fg)),
          ]),
        ]),
      ),
      bottom: [
        _In(
          x,
          0.75,
          Text(
            x.t(
              'Il bonus cresce con i giorni di fila e cala con la ruggine: più sei regolare, più vale ogni task.',
              'The bonus grows with your streak and shrinks with rust: the steadier you are, the more each task is worth.',
              'El bonus crece con los días seguidos y baja con el óxido: cuanta más constancia, más vale cada tarea.',
              'Le bonus augmente avec les jours d’affilée et baisse avec la rouille : plus tu tiens le rythme, plus chaque tâche compte.',
            ),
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
    final pct = (g.progress * 100).round();
    final l = x.look;
    final unit = g.goal.symbol(x.it);
    final delta = g.to - g.from;
    String goalName(WrappedGoal o) => x.hideNames
        ? x.t('un obiettivo', 'a goal', 'un objetivo', 'un objectif')
        : o.goal.name;
    final dec = g.goal.unit == GoalUnit.kg ||
            g.goal.unit == GoalUnit.distance ||
            g.goal.unit == GoalUnit.sprint ||
            delta.abs() % 1 != 0
        ? 1
        : 0;
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t(
                  'Verso ${goalName(g)}',
                  'Towards ${goalName(g)}',
                  'Hacia ${goalName(g)}',
                  'Vers ${goalName(g)}',
                ),
                style: x.kicker,
                maxLines: 2)),
        // Peso e risparmi sono privati quanto il nome: senza nomi resta solo
        // la strada fatta.
        if (x.hideNames)
          _Count(x, pct.toDouble(), x.hero(80), suffix: '%')
        else
          _Count(x, delta.abs(), x.hero(80),
              decimals: dec,
              prefix: delta < 0 ? '−' : '+',
              suffix: unit.isEmpty ? '' : ' $unit'),
        if (!x.hideNames) const SizedBox(height: 6),
        if (!x.hideNames)
          _In(
            x,
            0.15,
            Text(
              x.t(
                'da ${x.fmt(g.from, decimals: dec)} a ${x.fmt(g.to, decimals: dec)}',
                'from ${x.fmt(g.from, decimals: dec)} to ${x.fmt(g.to, decimals: dec)}',
                'de ${x.fmt(g.from, decimals: dec)} a ${x.fmt(g.to, decimals: dec)}',
                'de ${x.fmt(g.from, decimals: dec)} à ${x.fmt(g.to, decimals: dec)}',
              ),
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
                    style: WayFonts.mono(
                        size: 32, weight: FontWeight.w700, color: l.fg)),
                SizedBox(
                  width: 140,
                  child: Text(
                    x.t(
                      x.hideNames
                          ? 'della strada'
                          : 'della strada fino a ${x.fmt(g.goal.target, decimals: dec)}',
                      x.hideNames
                          ? 'of the way'
                          : 'of the way to ${x.fmt(g.goal.target, decimals: dec)}',
                      x.hideNames
                          ? 'del camino'
                          : 'del camino hasta ${x.fmt(g.goal.target, decimals: dec)}',
                      x.hideNames
                          ? 'du chemin'
                          : 'du chemin jusqu’à ${x.fmt(g.goal.target, decimals: dec)}',
                    ),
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
              label: goalName(o),
              text: x.t(
                '${(o.progress * 100).round()}% della strada',
                '${(o.progress * 100).round()}% of the way',
                '${(o.progress * 100).round()}% del camino',
                '${(o.progress * 100).round()}\u00a0% du chemin',
              ),
              value: x.hideNames
                  ? null
                  : '${x.fmt(o.from, decimals: o.from % 1 == 0 && o.to % 1 == 0 ? 0 : 1)} → ${x.fmt(o.to, decimals: o.from % 1 == 0 && o.to % 1 == 0 ? 0 : 1)}',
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
        _In(
            x,
            0,
            Text(
                x.t(
                  'In bacheca ${x.inPeriod}',
                  'Added to your shelf ${x.inPeriod}',
                  'En tu vitrina ${x.inPeriod}',
                  'Dans ta vitrine ${x.inPeriod}',
                ),
                style: x.kicker)),
        _Count(x, ids.length.toDouble(), x.hero(120)),
        _In(
            x,
            0.15,
            Text(
                ids.length == 1
                    ? x.t(
                        'badge nuovo.',
                        'new badge.',
                        'insignia nueva.',
                        'nouveau badge.',
                      )
                    : x.t(
                        'badge nuovi.',
                        'new badges.',
                        'insignias nuevas.',
                        'nouveaux badges.',
                      ),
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
                Icon(Icons.workspace_premium_rounded,
                    color: _c.accent, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                      x.hideNames
                          ? x.t('Badge conquistato', 'Badge earned',
                              'Insignia conseguida', 'Badge obtenu')
                          : badgeLabel(context, data, ids[i]),
                      style: WayFonts.ui(
                          size: 15, weight: FontWeight.w700, color: _c.ink)),
                ),
              ]),
            ),
          ),
        if (ids.length > 4)
          Text(
              x.t(
                'e altri ${ids.length - 4}',
                'and ${ids.length - 4} more',
                'y ${ids.length - 4} más',
                'et ${ids.length - 4} autres',
              ),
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
    final p = s.comparable!;
    final l = x.look;
    final prevName = wrappedPeriodName(context, x.period.previous);
    final now = _cap(x.periodName), before = _cap(prevName);
    final duels = s.duels;
    final wins = duels.where((d) => d.outcome > 0).length;
    final losses = duels.where((d) => d.outcome < 0).length;
    final fullBoth = s.present == s.counted && p.present == p.counted;
    final title = wins > losses
        ? x.t(
            '$now batte $prevName $wins a $losses.',
            '$now beats $prevName $wins to $losses.',
            '$now gana a $prevName $wins a $losses.',
            '$now bat $prevName $wins à $losses.')
        : wins < losses
            ? x.t(
                '$before batte ${x.periodName} $losses a $wins. Si rilancia.',
                '$before beats ${x.periodName} $losses to $wins. Rematch.',
                '$before gana a ${x.periodName} $losses a $wins. Revancha.',
                '$before bat ${x.periodName} $losses à $wins. Revanche.')
            : wins == 0
                ? x.t(
                    '$now e $prevName, pari su tutto.',
                    '$now and $prevName, even on everything.',
                    '$now y $prevName, empate en todo.',
                    '$now et $prevName, égalité partout.')
                : x.t(
                    '$now e $prevName, pari $wins a $losses.',
                    '$now and $prevName, tied $wins to $losses.',
                    '$now y $prevName, empate $wins a $losses.',
                    '$now et $prevName, égalité $wins à $losses.');
    String label(WrappedMetric m) => switch (m) {
          WrappedMetric.presence => x.t('Giorni presenti', 'Days present',
              'Días presentes', 'Jours de présence'),
          WrappedMetric.average => x.t('Media del giorno', 'Daily average',
              'Media del día', 'Moyenne du jour'),
          WrappedMetric.pointsPerDay => x.t('Punti al giorno', 'Points per day',
              'Puntos por día', 'Points par jour'),
        };
    String value(WrappedMetric m, WrappedStats of) => switch (m) {
          WrappedMetric.presence => '${of.present}/${of.counted}',
          WrappedMetric.average => '${of.avgPct.round()}%',
          WrappedMetric.pointsPerDay => x.fmt(of.pointsPerDay, decimals: 1),
        };
    return _Layout(
      top: [
        _In(
            x,
            0,
            Text(
                x.t('Tu contro te', 'You vs you', 'Tú contra ti',
                    'Toi contre toi'),
                style: x.kicker)),
        _In(x, 0.08, Text(title, style: x.hero(44).copyWith(color: l.fg))),
      ],
      middle: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < duels.length; i++) ...[
          if (i > 0) const SizedBox(height: 18),
          _Anim(x, 0.2 + i * 0.12, 0.6 + i * 0.12, (_, v) {
            final d = duels[i];
            final m = math.max(1.0, math.max(d.now, d.before));
            Widget line(bool now) => Row(children: [
                  SizedBox(
                    width: 78,
                    child: Text(now ? _cap(x.periodName) : before,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 12, weight: FontWeight.w700, color: l.soft)),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor:
                            math.max(0.03, (now ? d.now : d.before) / m * v),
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
                  SizedBox(
                    width: 78,
                    child: Text(value(d.metric, now ? s : p),
                        maxLines: 1,
                        textAlign: TextAlign.end,
                        style: WayFonts.mono(
                            size: now ? 14 : 12.5,
                            weight: FontWeight.w700,
                            color: now ? l.fg : l.soft)),
                  ),
                ]);
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(label(d.metric),
                            style:
                                x.body.copyWith(fontWeight: FontWeight.w800))),
                    Icon(
                        switch (d.outcome) {
                          1 => Icons.arrow_upward_rounded,
                          -1 => Icons.arrow_downward_rounded,
                          _ => Icons.drag_handle_rounded,
                        },
                        size: 17,
                        color: l.fg),
                  ]),
                  const SizedBox(height: 6),
                  line(true),
                  const SizedBox(height: 4),
                  line(false),
                ]);
          }),
        ],
      ]),
      bottom: [
        _In(
          x,
          0.75,
          Text(
            fullBoth
                ? (x.period.yearly
                    ? x.t(
                        'Presenza piena in entrambi gli anni.',
                        'Full attendance in both years.',
                        'Presencia total en los dos años.',
                        'Présence totale les deux années.')
                    : x.t(
                        'Presenza piena in entrambi i mesi.',
                        'Full attendance in both months.',
                        'Presencia total en los dos meses.',
                        'Présence totale les deux mois.'))
                : x.t(
                    'Si confrontano quote e medie al giorno: chi dura di più non parte avanti.',
                    'Shares and daily averages: a longer stretch gets no head start.',
                    'Se comparan porcentajes y medias diarias: durar más no da ventaja.',
                    'On compare des parts et des moyennes par jour : durer plus ne donne aucun avantage.'),
            style: x.body.copyWith(color: l.soft),
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------- tipo WAY

class _TypeCard extends StatelessWidget {
  const _TypeCard(this.x);
  final _SlideCtx x;

  String _desc(WayType t) {
    return switch (t) {
      WayType.metronome => x.t(
          'Costante più che esplosivo: ci sei quasi sempre e chiudi le task senza strafare.',
          'Steady rather than explosive: you show up and close tasks without overdoing it.',
          'Más constancia que explosión: estás casi siempre y cierras las tareas sin pasarte.',
          'Plus régulier qu’explosif : tu es presque toujours là et tu boucles tes tâches sans en faire trop.',
        ),
      WayType.engine => x.t(
          'Costante e oltre il target: non ti limiti a esserci, alzi l’asticella.',
          'Steady and over target: you don’t just show up, you raise the bar.',
          'Constancia y más allá del objetivo: no solo estás, subes el listón.',
          'Régulier et au-delà de l’objectif : tu ne fais pas que venir, tu montes la barre.',
        ),
      WayType.spark => x.t(
          'Quando ci sei vai forte, ma non ci sei sempre.',
          'When you’re in, you go hard. You’re just not always in.',
          'Cuando estás, vas a tope, pero no siempre estás.',
          'Quand tu es là, tu y vas fort, mais tu n’es pas toujours là.',
        ),
      WayType.explorer => x.t(
          'Stai ancora trovando il tuo ritmo: è il momento di provare e aggiustare.',
          'Still finding your rhythm: the time to try things and adjust.',
          'Aún estás encontrando tu ritmo: es momento de probar y ajustar.',
          'Tu cherches encore ton rythme : c’est le moment d’essayer et d’ajuster.',
        ),
    };
  }

  String _hint(WayType t) {
    final next = x.period.yearly
        ? x.t(
            'il prossimo anno',
            'next year',
            'el próximo año',
            'l’année prochaine',
          )
        : x.t(
            'il prossimo mese',
            'next month',
            'el próximo mes',
            'le mois prochain',
          );
    return switch (t) {
      WayType.metronome => x.t(
          'Per diventare Il Motore $next: supera il target più spesso.',
          'To become The Engine $next: beat your target more often.',
          'Para ser El Motor $next: supera tu objetivo más a menudo.',
          'Pour devenir Le Moteur $next : dépasse ton objectif plus souvent.',
        ),
      WayType.engine => x.t(
          'Resta Il Motore $next: dove sei sempre oltre, prova un level up.',
          'Stay The Engine $next: where you’re always over, try a level up.',
          'Sigue siendo El Motor $next: donde siempre te pasas, prueba a subir de nivel.',
          'Reste Le Moteur $next : là où tu dépasses toujours, tente un niveau de plus.',
        ),
      WayType.spark => x.t(
          'Per diventare Il Motore $next: presentati più spesso, anche con giornate leggere.',
          'To become The Engine $next: show up more often, even on light days.',
          'Para ser El Motor $next: aparece más a menudo, aunque sean días ligeros.',
          'Pour devenir Le Moteur $next : viens plus souvent, même les jours légers.',
        ),
      WayType.explorer => x.t(
          'Per diventare Il Metronomo $next: poche task, chiuse spesso.',
          'To become The Metronome $next: fewer tasks, closed often.',
          'Para ser El Metrónomo $next: pocas tareas, cerradas a menudo.',
          'Pour devenir Le Métronome $next : peu de tâches, bouclées souvent.',
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = x.stats;
    final type = s.type;
    final prev = s.comparable;
    final ink = _c.accentInk;
    Widget stat(String v, String k) => Expanded(
          child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Mai tagliato: un "30/30" senza l'ultima cifra e' un altro numero.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(v,
                          maxLines: 1,
                          style: WayFonts.mono(
                              size: 17, weight: FontWeight.w700, color: ink)),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(k,
                          maxLines: 1,
                          style: WayFonts.ui(
                              size: 11.5, weight: FontWeight.w700, color: ink)),
                    ),
                  ])),
        );
    final peak = s.peakMinute;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _In(
        x,
        0,
        Text(
            x.period.yearly
                ? x.t(
                    'Il tuo tipo del ${x.periodName}',
                    'Your type for ${x.periodName}',
                    'Tu tipo de ${x.periodName}',
                    'Ton type en ${x.periodName}',
                  )
                : x.t(
                    'Il tuo tipo di ${x.periodName}',
                    'Your type for ${x.periodName}',
                    'Tu tipo de ${x.periodName}',
                    'Ton type en ${x.periodName}',
                  ),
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
              child: Container(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                decoration: BoxDecoration(
                  color: _c.accent,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          'WAY · ${x.periodName.toUpperCase()}${x.period.yearly ? '' : ' ${x.period.year}'}',
                          style: WayFonts.label(size: 11, color: ink)),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(wrappedTypeName(context, type),
                            style: WayFonts.display(
                                size: 44,
                                color: ink,
                                letterSpacing: -2,
                                height: 1)),
                      ),
                      const SizedBox(height: 8),
                      Text(_desc(type),
                          style: WayFonts.ui(
                              size: 14.5,
                              weight: FontWeight.w600,
                              color: ink,
                              height: 1.35)),
                      const SizedBox(height: 14),
                      Expanded(
                        child: _Quadrant(
                          x: x,
                          c: s.consistency,
                          p: s.push,
                          prevC: prev?.consistency,
                          prevP: prev?.push,
                          prevName:
                              wrappedPeriodName(context, x.period.previous),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(children: [
                        Expanded(
                            child: Text(
                                x.t(
                                  'costanza →',
                                  'consistency →',
                                  'constancia →',
                                  'régularité →',
                                ),
                                style: WayFonts.ui(
                                    size: 11,
                                    weight: FontWeight.w700,
                                    color: ink.withValues(alpha: 0.7)))),
                        Text(
                            x.t(
                              '↑ oltre il target',
                              '↑ over target',
                              '↑ sobre el objetivo',
                              '↑ au-delà de l’objectif',
                            ),
                            style: WayFonts.ui(
                                size: 11,
                                weight: FontWeight.w700,
                                color: ink.withValues(alpha: 0.7))),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        stat(
                            '${s.present}/${s.counted}',
                            x.t(
                              'giorni',
                              'days',
                              'días',
                              'jours',
                            )),
                        stat(
                            '${s.avgPct.round()}%',
                            x.t(
                              'media',
                              'average',
                              'media',
                              'moyenne',
                            )),
                        stat(
                            '+${s.levelsGained}',
                            x.t(
                              'livelli',
                              'levels',
                              'niveles',
                              'niveaux',
                            )),
                        stat(
                            peak == null ? x.fmt(s.totalDone) : x.clock(peak),
                            peak == null
                                ? x.t(
                                    'task',
                                    'tasks',
                                    'tareas',
                                    'tâches',
                                  )
                                : x.t(
                                    'ora top',
                                    'peak',
                                    'hora top',
                                    'heure top',
                                  )),
                      ]),
                    ]),
              ),
            ),
          ),
        ),
      ),
      if (!x.sharing) ...[
        const SizedBox(height: 14),
        _In(x, 0.5,
            Text(_hint(type), style: x.body.copyWith(color: x.look.soft))),
        const SizedBox(height: 16),
        _In(
          x,
          0.6,
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _c.accent,
                    foregroundColor: _c.accentInk,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: WayFonts.ui(size: 16, weight: FontWeight.w800),
                  ),
                  onPressed: x.onShare,
                  icon: const Icon(Icons.ios_share_rounded, size: 19),
                  label: FittedBox(
                      child: Text(
                          x.t('Condividi', 'Share', 'Compartir', 'Partager'))),
                ),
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
                  child: FittedBox(
                      child: Text(
                          x.t('Riguarda', 'Replay', 'Ver de nuevo', 'Revoir'))),
                ),
              ),
            ),
          ]),
        ),
      ],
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
    double fx(double v) =>
        v < 0.7 ? v / 0.7 * 0.5 : 0.5 + (v - 0.7) / 0.3 * 0.5;
    double fy(double v) =>
        v < 0.35 ? v / 0.35 * 0.5 : 0.5 + (v - 0.35) / 0.65 * 0.5;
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
      final prev = prevC == null || prevP == null ? null : pos(prevC!, prevP!);
      // Il nome del periodo prima va sotto il suo cerchio, o sopra quando
      // sotto finirebbe sui nomi dei tipi o sul punto di adesso.
      final above = prev != null &&
          (prev.dy > h - 50 ||
              ((now.dx - prev.dx).abs() < 45 &&
                  now.dy > prev.dy &&
                  now.dy - prev.dy < 46));
      return Container(
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
              left: w / 2,
              top: 8,
              bottom: 8,
              child: Container(width: 1, color: ink.withValues(alpha: 0.25))),
          Positioned(
              top: h / 2,
              left: 8,
              right: 8,
              child: Container(height: 1, color: ink.withValues(alpha: 0.25))),
          Positioned(
              left: 10,
              top: 8,
              child: Text(wrappedTypeName(context, WayType.spark),
                  style: lab(WayType.spark))),
          Positioned(
              right: 10,
              top: 8,
              child: Text(wrappedTypeName(context, WayType.engine),
                  style: lab(WayType.engine))),
          Positioned(
              left: 10,
              bottom: 8,
              child: Text(wrappedTypeName(context, WayType.explorer),
                  style: lab(WayType.explorer))),
          Positioned(
              right: 10,
              bottom: 8,
              child: Text(wrappedTypeName(context, WayType.metronome),
                  style: lab(WayType.metronome))),
          if (prev != null) ...[
            Positioned(
              left: prev.dx - 7,
              top: prev.dy - 7,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border:
                      Border.all(color: ink.withValues(alpha: 0.5), width: 2),
                ),
              ),
            ),
            Positioned(
              left: (prev.dx - 40).clamp(4, math.max(4, w - 84)),
              top: above ? null : prev.dy + 9,
              bottom: above ? h - prev.dy + 9 : null,
              child: SizedBox(
                width: 80,
                child: Text(prevName,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: WayFonts.ui(
                        size: 11,
                        weight: FontWeight.w700,
                        color: ink.withValues(alpha: 0.65))),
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

// -------------------------------------------------------- condivisione

/// Sito scritto sull'immagine e nel testo condiviso.
const _site = 'way-app.it';

/// Slide che scrivono nomi di task o obiettivi: di base si condividono senza.
const _formatsWithNames = {
  WrappedFormat.topTasks,
  WrappedFormat.taskStreak,
  WrappedFormat.volume,
  WrappedFormat.abstinence,
  WrappedFormat.levelUps,
  WrappedFormat.comeback,
  WrappedFormat.goals,
  WrappedFormat.badges,
};

/// Anteprima dell'immagine e pulsante per condividerla. Si chiude con `true`
/// se la condivisione non e' riuscita.
class _ShareSheet extends StatefulWidget {
  const _ShareSheet({
    required this.period,
    required this.hasNames,
    required this.caption,
    required this.look,
    required this.slide,
  });

  final WrappedPeriod period;
  final bool hasNames;
  final String caption;
  final _Look look;
  final Widget Function(bool hideNames) slide;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _shot = GlobalKey();
  bool _names = false;
  bool _busy = false;

  Future<void> _share(Rect origin) async {
    if (_busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    var failed = false;
    try {
      final b =
          _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: _ShareCard.pixelRatio);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/way_wrapped_${widget.period.key}.png');
      await f.writeAsBytes(png!.buffer.asUint8List());
      await Share.shareXFiles([XFile(f.path)],
          text: widget.caption, sharePositionOrigin: origin);
    } catch (_) {
      failed = true;
    }
    if (mounted) nav.pop(failed);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.s.lang;
    final size = MediaQuery.sizeOf(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: size.height * 0.56,
            child: FittedBox(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: RepaintBoundary(
                  key: _shot,
                  child: _ShareCard(
                    period: widget.period,
                    look: widget.look,
                    child: KeyedSubtree(
                      key: ValueKey(_names),
                      child: widget.slide(widget.hasNames && !_names),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (widget.hasNames)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              thumbColor: WidgetStateProperty.resolveWith((st) =>
                  st.contains(WidgetState.selected)
                      ? _c.accentInk
                      : _c.inkSoft),
              trackColor: WidgetStateProperty.resolveWith((st) =>
                  st.contains(WidgetState.selected) ? _c.accent : _c.surface3),
              title: Text(
                  _pick(lang, 'Mostra nomi e valori', 'Show names and values',
                      'Mostrar nombres y valores', 'Afficher noms et valeurs'),
                  style: WayFonts.ui(
                      size: 15, weight: FontWeight.w700, color: _c.ink)),
              subtitle: Text(
                  _pick(
                      lang,
                      'Di base task e obiettivi restano privati.',
                      'Tasks and goals stay private by default.',
                      'Por defecto, tareas y objetivos son privados.',
                      'Par défaut, tâches et objectifs restent privés.'),
                  style: WayFonts.ui(size: 13, color: _c.inkSoft)),
              value: _names,
              onChanged: _busy ? null : (v) => setState(() => _names = v),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: Builder(
              builder: (btn) => FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _c.accent,
                  foregroundColor: _c.accentInk,
                  shape: const StadiumBorder(),
                  textStyle: WayFonts.ui(size: 16, weight: FontWeight.w800),
                ),
                onPressed: _busy ? null : () => _share(shareOrigin(btn)),
                icon: const Icon(Icons.ios_share_rounded, size: 19),
                label: Text(
                    _pick(lang, 'Condividi', 'Share', 'Compartir', 'Partager')),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// L'immagine condivisa: formato storia (1080 x 1920) a dimensione fissa,
/// uguale su ogni telefono e con ogni grandezza del testo.
class _ShareCard extends StatelessWidget {
  const _ShareCard(
      {required this.period, required this.look, required this.child});
  final WrappedPeriod period;
  final _Look look;
  final Widget child;

  static const size = Size(405, 720);
  static const pixelRatio = 1080 / 405;

  @override
  Widget build(BuildContext context) {
    final name = wrappedPeriodName(context, period).toUpperCase();
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.noScaling, size: size),
      child: SizedBox.fromSize(
        size: size,
        // Material: serve alle risposte del quiz, e da' il fondo pieno.
        child: Material(
          color: look.bg,
          child: IgnorePointer(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('WAY · $name${period.yearly ? '' : ' ${period.year}'}',
                        style: WayFonts.label(size: 12, color: look.fg)),
                    const SizedBox(height: 18),
                    Expanded(child: _MinCanvas(child: child)),
                    const SizedBox(height: 18),
                    Row(children: [
                      Expanded(
                        child: Text('WAY',
                            style: WayFonts.display(
                                size: 22, color: look.fg, height: 1)),
                      ),
                      Text(_site,
                          style: WayFonts.mono(
                              size: 13,
                              weight: FontWeight.w700,
                              color: look.fg)),
                    ]),
                  ]),
            ),
          ),
        ),
      ),
    );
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
    String t(String it, String en, String es, String fr) =>
        _pick(s.lang, it, en, es, fr);
    if (data.tasks.isEmpty) return const SizedBox.shrink();
    final latest = data.latestWrapped;
    final archive = data.wrappedArchive(max: 6);
    final isNew = data.wrappedNew;

    Widget main;
    if (latest != null) {
      final name = wrappedPeriodName(context, latest, capital: true);
      main = Semantics(
        button: true,
        label: t(
              'Il tuo $name, Wrapped',
              'Your $name, Wrapped',
              'Tu $name, Wrapped',
              'Ton $name, Wrapped',
            ) +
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
                        t(
                          'Il tuo\n$name',
                          'Your\n$name',
                          'Tu\n$name',
                          'Ton\n$name',
                        ),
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
                              ? t(
                                  'Il racconto del tuo anno, in slide.',
                                  'Your year, told in slides.',
                                  'Tu año, contado en pantallas.',
                                  'Ton année, racontée en écrans.',
                                )
                              : t(
                                  'Il racconto del tuo mese, in slide.',
                                  'Your month, told in slides.',
                                  'Tu mes, contado en pantallas.',
                                  'Ton mois, raconté en écrans.',
                                ),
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
      // A dicembre, con abbastanza presenza, il primo ad arrivare e' l'anno.
      final yearNext = now.month == 12 &&
          now.day < 31 &&
          data.presentIn(WrappedPeriod.year(now.year)) >= wrappedMinPresentYear;
      final nextName = _monthName(s.lang, yearNext ? 12 : next.month);
      final nextDay = yearNext
          ? t('31 $nextName', '$nextName 31', '31 de $nextName', '31 $nextName')
          : t('1° $nextName', '$nextName 1', '1 de $nextName', '1er $nextName');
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
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  t(
                    'Il prossimo Wrapped arriva il $nextDay',
                    'Your next Wrapped lands on $nextDay',
                    'Tu próximo Wrapped llega el $nextDay',
                    'Ton prochain Wrapped arrive le $nextDay',
                  ),
                  style: WayFonts.ui(
                      size: 14, weight: FontWeight.w700, color: c.ink)),
              const SizedBox(height: 2),
              Text(
                  t(
                    'Il racconto del mese in slide. Serve almeno $wrappedMinPresentMonth giorni di presenza.',
                    'Your month told in slides. It needs at least $wrappedMinPresentMonth days present.',
                    'Tu mes contado en pantallas. Hacen falta al menos $wrappedMinPresentMonth días de presencia.',
                    'Ton mois raconté en écrans. Il faut au moins $wrappedMinPresentMonth jours de présence.',
                  ),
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
                        Text(
                            p.yearly
                                ? t(
                                    'anno',
                                    'year',
                                    'año',
                                    'année',
                                  )
                                : '${p.year}',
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
