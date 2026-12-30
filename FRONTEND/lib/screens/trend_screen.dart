import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../data/day_cache.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/day_rating.dart';
import '../models/goal_priority.dart';
import '../models/goals.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../models/trend.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/day_chart.dart';
import '../widgets/env_marks.dart';
import '../widgets/rust_bonus_card.dart';
import '../widgets/trend_parts.dart';
import 'goals_screen.dart';
import 'habit_trend_screen.dart';

/// I grafici: punti con il colore del bonus, solo il bonus, o come si dividono
/// i punti fra gli obiettivi.
enum _Metric { points, bonus, priority }

/// Quante volte si e' usciti da Trend: quando cambia, il suo grafico riparte
/// da oggi.
final trendVisitProvider = StateProvider<int>((_) => 0);

/// Andamento: risponde a "sto andando bene?" (il giorno a destra nel grafico
/// contro la sua media recente) e a "cosa mi frena?" (bonus di oggi e lista delle abitudini). In
/// alto si sceglie quanto vale un punto del grafico, che scorre nel passato;
/// le abitudini guardano sempre le ultime due settimane.
class TrendScreen extends ConsumerStatefulWidget {
  const TrendScreen({super.key});

  @override
  ConsumerState<TrendScreen> createState() => _TrendScreenState();
}

class _TrendScreenState extends ConsumerState<TrendScreen> {
  static const _habitPeriod = TrendPeriod.twoWeeks;

  TrendGrain _grain = TrendGrain.day;
  _Metric _metric = _Metric.points;

  /// Primo e ultimo giorno a schermo (indici nei punti del grafico).
  (int, int)? _visible;

  /// Il selettore non chiude la nuvola del grafico.
  final _tapGroup = Object();
  Object? _ptsKey;
  List<DayPoint> _pts = const [];
  Object? _prioKey;
  late GoalPriorities _prio;
  List<DayPoint> _prioPts = const [];

  void _open(Task task) => Navigator.of(context).push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'task_trend'),
      builder: (_) => HabitTrendScreen(taskId: task.id, period: _habitPeriod)));

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final data = ref.watch(appProvider);
    ref.watch(clockProvider); // la stima di oggi dipende dall'ora
    final today = Dates.today();
    ref.listen(trendVisitProvider, (_, __) => _visible = null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(title: s.navTrend),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
            children: [
              GrainPicker(
                value: _grain,
                tapGroup: _tapGroup,
                onChanged: (g) => setState(() => _grain = g),
              ),
              const SizedBox(height: 16),
              _hero(context, data, today),
              const SizedBox(height: 16),
              _BonusCard(breakdown: data.bonusBreakdown(today), onOpen: _open),
              const SizedBox(height: 16),
              _HabitList(
                  habits: data.habitTrends(_habitPeriod, today), onOpen: _open),
            ],
          ),
        ),
      ],
    );
  }

  /// Punti del grafico, ricalcolati solo se cambia cio' da cui dipendono:
  /// scorrendo, la card si ridisegna a ogni giorno.
  List<DayPoint> _pointsOf(BuildContext context, AppData data, DateTime today,
      double? Function(DateTime) value) {
    final key = (data, _metric, today, context.s.lang);
    if (key != _ptsKey) {
      _ptsKey = key;
      final raw = buildDayPoints(
        first: data.firstLoggedDay,
        last: today,
        value: value,
        env: envOfDay(context, data),
        tone: (d) => DayStatCache.of(data, d)?.bonus ?? 0,
      );
      final values = [for (final p in raw) p.value];
      _pts = [
        for (final (i, p) in raw.indexed)
          p.withGuide(DayReference.of(
              values.sublist(math.max(0, i - kReferenceDays), i))?.mean),
      ];
    }
    return _pts;
  }

  /// Punti del grafico delle priorita', con la stessa cache di [_pointsOf].
  List<DayPoint> _priorityPoints(
      BuildContext context, AppData data, DateTime today) {
    final key = (data, today, context.s.lang);
    if (key != _prioKey) {
      _prioKey = key;
      final prio = _prio = data.goalPriorities(today);
      final first = prio.firstDay;
      final shares = <DateTime, List<double>>{};
      _prioPts = first == null
          ? const []
          : [
              for (final p in buildDayPoints(
                first: first,
                last: today,
                // La scala segue la quota piu' alta.
                value: (d) {
                  final q = prio.sharesOn(d);
                  if (q == null) return null;
                  shares[d] = q;
                  return q.reduce(math.max);
                },
                env: envOfDay(context, data),
              ))
                p.withParts(shares[p.day]!),
            ];
    }
    return _prioPts;
  }

  Widget _metricPicker(S s) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final m in _Metric.values)
          OutlinePill(
            label: switch (m) {
              _Metric.points => s.chartPointsBonus,
              _Metric.bonus => s.chartBonus,
              _Metric.priority => s.chartPriority,
            },
            selected: _metric == m,
            onTap: () => setState(() => _metric = m),
          ),
      ]);

  /// Le priorita': una curva per ogni obiettivo che ha fatto punti nei giorni
  /// a schermo. Scorrendo, gli obiettivi mostrati cambiano con i giorni.
  Widget _priority(BuildContext context, AppData data, DateTime today) {
    final c = context.c;
    final s = context.s;
    final pts = _priorityPoints(context, data, today);
    if (pts.isEmpty) {
      return TrendCard(children: [
        EmptyStateBox(
          icon: Icons.flag_outlined,
          title: s.priorityEmptyTitle,
          body: s.priorityEmptyBody,
        ),
        _metricPicker(s),
      ]);
    }
    final (start, end) = _window(pts);
    final shares = _prio.sharesBetween(pts[start].day, pts[end].day) ??
        List.filled(_prio.goals.length, 0.0);
    final pct = apportion(100, shares);
    final shown = [
      for (var i = 0; i < shares.length; i++)
        if (shares[i] > 0) i,
    ]..sort((a, b) => shares[b].compareTo(shares[a]));
    String name(int i) => _prio.goals[i]?.name ?? s.priorityOthers;
    Color color(int i) =>
        _prio.goals[i] == null ? c.inkFaint : kSeriesColors[i];
    // Meno dell'1% non e' zero.
    String label(int i) => pct[i] == 0 ? '<1%' : '${pct[i]}%';
    return TrendCard(children: [
      if (shown.isNotEmpty)
        BigNumber(
          value: label(shown.first),
          unit: name(shown.first),
          below: Text(s.priorityTop,
              style: WayFonts.ui(size: 14.5, color: c.inkSoft)),
        ),
      _chart(
        context,
        points: pts,
        today: today,
        format: (v) => v > 0 && v < 0.005 ? '<1%' : '${(v * 100).round()}%',
        layers: [
          for (var i = 0; i < shares.length; i++)
            ChartLayer(label: name(i), color: color(i), visible: shares[i] > 0),
        ],
        info: s.priorityInfo,
        guide: const ChartGuide(bonusColors: false, priority: true),
      ),
      Column(children: [
        for (final i in shown)
          _priorityRow(_prio.goals[i],
              BarRow(
                label: name(i),
                labelWidth: 140,
                value: label(i),
                share: shares[i],
                color: color(i),
                track: c.surface3,
              )),
      ]),
      _metricPicker(s),
    ]);
  }

  /// Toccare un obiettivo apre la sua pagina.
  Widget _priorityRow(Goal? goal, Widget bar) {
    final row =
        Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: bar);
    if (goal == null) return row;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            settings: const RouteSettings(name: 'goal'),
            builder: (_) => GoalPage(goalId: goal.id))),
        child: row,
      ),
    );
  }

  /// Giorni a schermo: li comunica il grafico; al primo giro sono gli ultimi.
  (int, int) _window(List<DayPoint> pts) {
    final last = pts.length - 1;
    final end = (_visible?.$2 ?? last).clamp(0, last);
    final start = (_visible?.$1 ?? pts.length - kChartWindow * _grain.days)
        .clamp(0, end);
    return (start, end);
  }

  /// Il grafico con sotto la legenda e quanto vale un punto.
  Widget _chart(
    BuildContext context, {
    required List<DayPoint> points,
    required DateTime today,
    required String Function(double) format,
    required String info,
    required Widget guide,
    Color? color,
    Color Function(double)? toneColor,
    List<ChartLayer>? layers,
  }) {
    final c = context.c;
    final s = context.s;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ScrollDayChart(
        // Ogni visita riparte da oggi.
        key: ValueKey(ref.watch(trendVisitProvider)),
        points: points,
        level: _grain.days,
        steady: true,
        tapGroup: _tapGroup,
        color: color,
        toneColor: toneColor,
        layers: layers,
        // Piu' curve si incrociano: serve piu' spazio per seguirle.
        height: layers == null ? 140 : 180,
        dots: false,
        openLast: Dates.sameDay(points.last.day, today),
        format: format,
        onWindowChanged: (a, b) => setState(() => _visible = (a, b)),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        // L'icona sta al centro di un'area di tocco da 40: cosi' si allinea
        // al bordo sinistro del grafico.
        Transform.translate(
          offset: const Offset(-11, 0),
          child: InfoButton(title: s.chartHowTo, body: info, extra: guide),
        ),
        Text(s.perPoint(_grain.days),
            style: WayFonts.mono(size: 11, color: c.inkFaint)),
      ]),
    ]);
  }

  Widget _hero(BuildContext context, AppData data, DateTime today) {
    if (_metric == _Metric.priority) return _priority(context, data, today);
    final c = context.c;
    final s = context.s;
    final points = _metric == _Metric.points;
    final value = points ? data.pointsOn : data.bonusPctOn;
    final pace = data.todayPace();
    final pts = _pointsOf(context, data, today, value);
    if (pts.isEmpty) {
      return EmptyStateBox(
        icon: Icons.show_chart_rounded,
        title: s.trendEmptyTitle,
        body: s.trendEmptyBody,
      );
    }
    String fmt(double v) => points ? '${trendNum(v)} pt' : '+${v.round()}%';
    final (start, end) = _window(pts);
    // Il giorno valutato e' sempre l'ultimo a schermo: oggi, se non si scorre.
    final day = pts[end];
    final isToday = Dates.sameDay(day.day, today);
    final envs = data.envAverages(
        TrendWindow(pts[start].day, day.day), today, value);
    final mean = day.guide;
    final change = mean == null
        ? null
        : !points
            ? day.value - mean // gia' una percentuale
            : isToday
                ? pace?.change
                : mean > 0
                    ? (day.value - mean) / mean * 100
                    : null;
    return TrendCard(children: [
      BigNumber(
        value: points ? trendNum(day.value) : '+${day.value.round()}%',
        unit: isToday
            ? (points ? s.pointsToday : s.bonusOfToday)
            : (points
                ? s.pointsOnDay(trendDay(s, day.day))
                : s.bonusOnDay(trendDay(s, day.day))),
        below: AverageLine(
          change: change,
          running: isToday && points && (pace?.rest ?? 0) > 0,
        ),
      ),
      _chart(
        context,
        points: pts,
        today: today,
        color: points ? null : c.media,
        toneColor: points ? (b) => chartColor(c, b) : null,
        format: fmt,
        info: s.trendInfo,
        guide: ChartGuide(bonusColors: points),
      ),
      if (envs.length > 1) ...[
        Divider(height: 1, color: c.line),
        EnvAverageBars(averages: envs, format: fmt, color: c.advice),
      ],
      _metricPicker(s),
    ]);
  }
}

/// Righe mostrate prima di "Mostra tutte".
const int _kPartsShown = 4;

/// Quanto toglie una task arrugginita, in % del bonus guadagnato. Meno
/// dell'1% non e' zero; 0% = il margine oltre il tetto la assorbe tutta.
String rustPartLabel(BonusBreakdown b, BonusPart e) => e.value > 0
    ? '−${e.value}%'
    : b.rustLoss > 1e-9
        ? '<1%'
        : '0%';

/// Il bonus di oggi: quanto e' attivo, che percentuale ne toglie la ruggine,
/// e quali task lo portano (in punti) o lo riducono (in % del guadagnato).
class _BonusCard extends ConsumerStatefulWidget {
  const _BonusCard({required this.breakdown, required this.onOpen});

  final BonusBreakdown breakdown;
  final ValueChanged<Task> onOpen;

  @override
  ConsumerState<_BonusCard> createState() => _BonusCardState();
}

class _BonusCardState extends ConsumerState<_BonusCard> {
  bool _allUp = false, _allDown = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final data = ref.watch(appProvider);
    final b = widget.breakdown;
    final top = b.carriers.fold(1, (m, e) => math.max(m, e.value));
    return TrendCard(children: [
      CardTitle(
        s.bonusToday,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          InfoButton(title: s.bonusToday, body: s.bonusRustInfo),
          Text('+${b.active}%',
              style: WayFonts.display(size: 25, color: c.ink)),
        ]),
      ),
      if (b.earned > 0) _split(context, b),
      _section(
        context,
        title: s.bonusCarriers,
        total: b.earned > 0 ? s.bonusEarned(b.earned) : null,
        empty: s.bonusNoCarriers,
        parts: b.carriers,
        all: _allUp,
        onToggle: () => setState(() => _allUp = !_allUp),
        row: (e) => _part(context, e,
            sub: s.inARow(data.derivedStreak(e.task)),
            value: '+${e.value}',
            share: e.value / top,
            color: c.media),
      ),
      _section(
        context,
        title: s.bonusBrakes,
        total: b.rustPct > 0 ? s.bonusLost(b.rustPct) : null,
        empty: s.bonusNoBrakes,
        parts: b.brakes,
        all: _allDown,
        onToggle: () => setState(() => _allDown = !_allDown),
        row: (e) => _part(context, e,
            sub: s.cleanAfter(data.rustRepairsLeft(e.task)),
            value: rustPartLabel(b, e),
            // Barra piena = tutto il bonus.
            share: e.value / 100,
            color: c.hard),
      ),
    ]);
  }

  /// Una barra sola: tutto il guadagnato, col pezzo tolto dalla ruggine.
  Widget _split(BuildContext context, BonusBreakdown b) {
    final c = context.c;
    final s = context.s;
    Widget block(int n, Color color, String label, {double min = 0.25}) => Expanded(
          flex: n,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(5)),
            // Troppo stretto per il testo intero: resta il colore, il numero
            // e' gia' nei titoli delle due liste.
            child: n / b.earned < min
                ? null
                : Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: WayFonts.ui(
                        size: 13,
                        weight: FontWeight.w700,
                        color: c.accentInk)),
          ),
        );
    return Semantics(
      label: s.bonusState(b.active, b.paused > 0 ? b.rustPct : 0),
      excludeSemantics: true,
      child: Row(children: [
        if (b.active > 0) block(b.active, c.media, s.bonusActivePart(b.active)),
        if (b.active > 0 && b.paused > 0) const SizedBox(width: 2),
        if (b.paused > 0) 
          block(b.paused, c.hard, '−${b.rustPct}%', min: 0.2),
      ]),
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required String? total,
    required String empty,
    required List<BonusPart> parts,
    required bool all,
    required VoidCallback onToggle,
    required Widget Function(BonusPart) row,
  }) {
    final c = context.c;
    final s = context.s;
    final shown = all ? parts : parts.take(_kPartsShown);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(
          child: Text(title,
              style: WayFonts.ui(
                  size: 14, weight: FontWeight.w700, color: c.ink)),
        ),
        if (total != null) ...[
          const SizedBox(width: 10),
          Flexible(
            child: Text(total,
                textAlign: TextAlign.right,
                style: WayFonts.mono(size: 11.5, color: c.inkFaint)),
          ),
        ],
      ]),
      const SizedBox(height: 4),
      if (parts.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(empty, style: WayFonts.ui(size: 13, color: c.inkFaint)),
        )
      else
        for (final e in shown) row(e),
      if (parts.length > _kPartsShown)
        Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: SizedBox(
              height: 44,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(all ? s.showLess : s.showAllCount(parts.length),
                    style: WayFonts.ui(
                        size: 13,
                        weight: FontWeight.w700,
                        color: c.inkSoft)),
              ),
            ),
          ),
        ),
    ]);
  }

  Widget _part(BuildContext context, BonusPart e,
      {required String sub,
      required String value,
      required double share,
      required Color color}) {
    final c = context.c;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onOpen(e.task),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Row(children: [
              Expanded(
                flex: 5,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.task.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 14.5,
                            weight: FontWeight.w600,
                            color: c.ink,
                            height: 1.3)),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 12, color: c.inkFaint, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(flex: 3, child: ShareBar(share: share, color: color)),
              SizedBox(
                width: 48,
                child: Text(value,
                    textAlign: TextAlign.right,
                    style: WayFonts.ui(
                        size: 14.5, weight: FontWeight.w700, color: c.ink)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// La lista unica delle abitudini dell'ambiente, divisa per come stanno
/// andando. Toccarne una apre il suo dettaglio.
class _HabitList extends StatelessWidget {
  const _HabitList({required this.habits, required this.onOpen});

  final List<HabitTrend> habits;
  final ValueChanged<Task> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    if (habits.isEmpty) {
      return EmptyStateBox(
        icon: Icons.checklist_rounded,
        title: s.noHabitsTitle,
        body: s.noHabitsBody,
      );
    }
    const amber = Color(0xFFF2C46B);
    final groups = [
      (HabitStatus.recover, s.habitsRecover, c.hard),
      (HabitStatus.falling, s.habitsFalling, amber),
      (HabitStatus.growing, s.habitsGrowing, c.easy),
      (HabitStatus.stable, s.habitsStable, c.inkFaint),
      (HabitStatus.fresh, s.habitsFresh, c.inkFaint),
    ];
    return TrendCard(gap: 18, children: [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle(s.yourHabits),
        Text(s.habitsPeriodNote,
            style: WayFonts.ui(size: 12.5, color: c.inkFaint)),
      ]),
      for (final (status, title, color) in groups)
        if (habits.any((h) => h.status == status))
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                  width: 8,
                  height: 8,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: WayFonts.ui(
                        size: 14, weight: FontWeight.w700, color: c.ink)),
              ),
            ]),
            const SizedBox(height: 8),
            for (final h in habits)
              if (h.status == status)
                _HabitRow(habit: h, onTap: () => onOpen(h.task)),
          ]),
    ]);
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.habit, required this.onTap});

  final HabitTrend habit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final h = habit;
    final now = h.compare.now;
    final d = h.compare.delta;
    final abstinence = h.task.kind == TaskKind.abstinence;
    final sub = abstinence
        ? s.cleanDays(h.streak)
        : now == null
            ? s.nothingYet
            : h.isNumber
                ? s.avgOnTarget(trendNum(now), trendNum(h.task.target))
                : s.timesPct((now * 100).round());
    String signed(String v, double x) => '${x > 0 ? '+' : '−'}$v';
    String change() {
      if (d == null) return '';
      final v = h.isNumber
          ? trendNum(d.abs())
          : '${(d.abs() * 100).round()}%';
      return v == '0' || v == '0%' ? '=' : signed(v, d);
    }

    return MergeSemantics(
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            decoration:
                BoxDecoration(border: Border(top: BorderSide(color: c.line))),
            child: Row(children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(h.task.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 14.5,
                            weight: FontWeight.w600,
                            color: c.ink,
                            height: 1.3)),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 12, color: c.inkFaint, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              CustomPaint(
                size: const Size(66, 26),
                painter: _SparkPainter(
                    values: h.series, line: h.isNumber, color: c.inkSoft),
              ),
              SizedBox(
                width: 54,
                child: Text(change(),
                    textAlign: TextAlign.right,
                    style: WayFonts.ui(
                        size: 13.5, weight: FontWeight.w700, color: c.ink)),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: c.inkFaint),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Miniatura: linea per i numeri, barre (quota di riuscite) per il resto.
class _SparkPainter extends CustomPainter {
  _SparkPainter(
      {required this.values, required this.line, required this.color});

  final List<double> values;
  final bool line;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final p = Paint()..color = color;
    if (!line) {
      final step = size.width / math.max(values.length, 7);
      // Allineate a destra: l'ultima occorrenza sta sempre sul bordo.
      final x0 = size.width - step * values.length;
      for (var i = 0; i < values.length; i++) {
        final h = math.max(3.0, values[i].clamp(0.0, 1.0) * size.height);
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(
                    x0 + i * step + 1, size.height - h, step - 2, h),
                const Radius.circular(1.5)),
            p);
      }
      return;
    }
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    double y(double v) => hi - lo < 1e-9
        ? size.height / 2
        : size.height - 3 - (v - lo) / (hi - lo) * (size.height - 6);
    if (values.length == 1) {
      canvas.drawCircle(Offset(size.width - 3, y(values.first)), 2.5, p);
      return;
    }
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = i * size.width / (values.length - 1);
      i == 0 ? path.moveTo(x, y(values[i])) : path.lineTo(x, y(values[i]));
    }
    canvas.drawPath(
        path,
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.values != values || old.line != line || old.color != color;
}
