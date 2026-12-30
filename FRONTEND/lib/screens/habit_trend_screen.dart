import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../models/share_moment.dart';
import '../models/trend.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/day_chart.dart';
import '../widgets/env_marks.dart';
import '../widgets/run_chart.dart';
import '../widgets/trend_parts.dart';
import 'share_screen.dart';

/// Settimane mostrate nel calendario di un'abitudine da spuntare.
const int _kCalendarWeeks = 6;

/// Dettaglio di un'abitudine, aperto da Andamento. Cambia con il tipo:
/// linea e target per i numeri, calendario per quelle da spuntare e per il
/// mantenimento, campana per le astinenze. In fondo, il peso sul bonus.
class HabitTrendScreen extends ConsumerStatefulWidget {
  const HabitTrendScreen(
      {super.key, required this.taskId, required this.period});

  final String taskId;
  final TrendPeriod period;

  @override
  ConsumerState<HabitTrendScreen> createState() => _HabitTrendScreenState();
}

class _HabitTrendScreenState extends ConsumerState<HabitTrendScreen> {
  late TrendPeriod _period = widget.period;

  /// Punti a schermo nel grafico dei numeri (null = ancora gli ultimi).
  (int, int)? _visible;

  Object? _ptsKey;
  List<DayPoint> _pts = const [];

  /// Tutto lo storico del numero, ricalcolato solo se cambia cio' da cui
  /// dipende: scorrendo, la card si ridisegna a ogni giorno.
  List<DayPoint> _pointsOf(BuildContext context, AppData data,
      List<Task> group, DateTime today, double? Function(DateTime) value) {
    final key = (data, today, context.s.lang);
    if (key != _ptsKey) {
      _ptsKey = key;
      _pts = buildDayPoints(
        first: data.variantGroupFirstDay(group),
        last: today,
        value: value,
        // Un giorno in cui non era prevista non e' un buco.
        expected: (d) => group
            .any((t) => t.configOn(d).activeOn(d) && data.inScopeOn(t, d)),
        env: envOfDay(context, data),
      );
    }
    return _pts;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final task = data.taskById(widget.taskId);
    // Eliminata dal foglio della task mentre il dettaglio era aperto.
    if (task == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
          Navigator.of(context).pop();
        }
      });
      return Scaffold(backgroundColor: c.canvas);
    }
    final today = Dates.today();
    final cards = switch (task.kind) {
      TaskKind.measure => _number(context, data, task, today),
      TaskKind.abstinence => _abstinence(context, data, task, today),
      _ => _calendar(context, data, task, today),
    };
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(children: [
          _header(context, data, task),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
              children: [
                for (final w in [...cards, _bonusFacts(context, data, task, today)])
                  Padding(padding: const EdgeInsets.only(bottom: 16), child: w),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _header(BuildContext context, AppData data, Task task) {
    final c = context.c;
    final s = context.s;
    final share = data.shareStreak(s, task);
    final kind = switch (task.kind) {
      TaskKind.measure => s.kindMeasure,
      TaskKind.maintenance => s.kindMaintain,
      TaskKind.abstinence => s.kindAbstinence,
      _ => s.kindComplete,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
      child: Row(children: [
        IconButton(
          tooltip: s.backLabel,
          iconSize: 28,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(Icons.chevron_left_rounded, color: c.ink),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(task.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WayFonts.display(size: 23, color: c.ink, height: 1.2)),
            Text(
                task.shownLevel == null
                    ? kind
                    : '$kind · LV${task.shownLevel}',
                style: WayFonts.mono(size: 11.5, color: c.inkFaint)),
          ]),
        ),
        if (share != null) ShareIconButton(moment: share),
        IconButton(
          tooltip: s.taskSheetLabel,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: () => showTaskDetailSheet(context, ref, task),
          icon: Icon(Icons.tune_rounded, size: 21, color: c.inkSoft),
        ),
      ]),
    );
  }

  // ---- numeri ----

  List<Widget> _number(
      BuildContext context, AppData data, Task task, DateTime today) {
    final c = context.c;
    final s = context.s;
    final group = data.habitGroup(task);
    double? value(DateTime d) => data.habitValueOn(group, d);
    final pts = _pointsOf(context, data, group, today, value);
    // Scorrendo, media, confronto e ambienti seguono il periodo a schermo:
    // finisce nell'ultimo giorno visibile, che e' chiuso e quindi conta.
    final end = _visible?.$2;
    final past = end != null && end < pts.length - 1;
    final last = past ? pts[end].day : today;
    final open = past ? Dates.addDays(last, 1) : today;
    final w = data.trendWindow(_period, last);
    final cmp = data.trendCompare(w, open, value);
    final envs = data.envAverages(w, open, value);
    return [
      PeriodPicker(
          value: _period,
          onChanged: (p) => setState(() {
                _period = p;
                _visible = null;
              })),
      TrendCard(children: [
        BigNumber(
          value: cmp.now == null ? '—' : trendNum(cmp.now!),
          unit: s.onAverage,
          below: DeltaLine(
              compare: cmp,
              versus: PeriodPicker.versus(s, _period),
              format: trendNum),
        ),
        PeriodChart(
          key: ValueKey(_period),
          points: pts,
          from: data.trendWindow(_period, today).from,
          onWindowChanged: (a, b) {
            if (_visible != (a, b)) setState(() => _visible = (a, b));
          },
          color: c.media,
          guide: task.target,
          guideLabel: s.chartTarget(trendNum(task.target)),
          format: trendNum,
        ),
        if (group.length > 1)
          Text(s.variantsMergedNote(group.length),
              style: WayFonts.ui(size: 12.5, color: c.inkFaint)),
      ]),
      if (envs.length > 1)
        TrendCard(gap: 8, children: [
          CardTitle(s.whereBest),
          EnvAverageBars(
              averages: envs,
              format: trendNum,
              color: c.media,
              target: task.target),
        ]),
    ];
  }

  // ---- da spuntare e mantenimento ----

  List<Widget> _calendar(
      BuildContext context, AppData data, Task task, DateTime today) {
    final c = context.c;
    final s = context.s;
    final group = data.habitGroup(task);
    final weekly = data.isWeekly(task);
    final keep = task.kind == TaskKind.maintenance;
    final start =
        Dates.addDays(Dates.mondayOf(today), -7 * (_kCalendarWeeks - 1));
    final created = data.variantGroupFirstDay(group);
    final from = created.isAfter(start) ? created : start;

    // Oggi vale solo se e' gia' riuscito: finche' e' aperto non e' saltato.
    bool? outcome(DateTime d) {
      if (d.isAfter(today)) return null;
      final o = data.habitOutcomeOn(group, d);
      return o == false && Dates.sameDay(d, today) && !keep ? null : o;
    }

    // Settimanale: il giorno in cui l'hai fatta si vede, la settimana
    // mancata sta sulla domenica.
    bool? cell(DateTime d) {
      if (!weekly) return outcome(d);
      if (d.isAfter(today)) return null;
      final done = !keep &&
          data.wasPresent(d) &&
          group.any((t) => t.configOn(d).activeOn(d) && data.taskCounts(t, d));
      if (done) return true;
      return outcome(d) == false ? false : (keep ? outcome(d) : null);
    }

    var done = 0, total = 0;
    final perDay = List.generate(7, (_) => [0, 0]);
    for (var i = 0; i < _kCalendarWeeks * 7; i++) {
      final d = Dates.addDays(start, i);
      final o = outcome(d);
      if (o == null) continue;
      total++;
      perDay[i % 7][1]++;
      if (o) {
        done++;
        perDay[i % 7][0]++;
      }
    }
    // Settimana in corso gia' riuscita: conta prima della domenica.
    if (weekly && today.weekday != DateTime.sunday && !keep) {
      final m = Dates.mondayOf(today);
      if (group.any((t) => data.weekCounted(t, m, upTo: today))) {
        done++;
        total++;
      }
    }

    final days = [
      for (var i = 0; i < 7; i++)
        if (perDay[i][1] > 0) (i, perDay[i][0], perDay[i][1]),
    ];
    return [
      TrendCard(children: [
        BigNumber(
          value: '$done',
          unit: weekly ? s.weeksOf(total) : s.timesOf(total),
          below: Text(s.sinceDay(trendDay(s, from)),
              style: WayFonts.ui(size: 14.5, color: c.inkSoft)),
        ),
        _Calendar(start: start, today: today, outcome: cell),
        Wrap(spacing: 16, runSpacing: 6, children: [
          _key(context, keep ? s.dayKept : s.dayDone, fill: c.easy),
          _key(context, keep ? s.dayBroken : s.dayMissed, border: c.hard),
          _key(context, s.dayNotPlanned, fill: c.surface3),
        ]),
      ]),
      if (!weekly && days.length > 1)
        TrendCard(gap: 10, children: [
          CardTitle(_weekdayTitle(s, days)),
          Column(children: [
            for (final (i, ok, n) in days)
              BarRow(
                label: s.daysLong[i],
                value: s.ofCount(ok, n),
                share: ok / n,
                color: c.easy,
                track: c.surface3,
              ),
          ]),
        ]),
    ];
  }

  /// Nomina il giorno piu' difficile solo se si stacca davvero: almeno due
  /// mancate e una quota piu' bassa di tutti gli altri.
  String _weekdayTitle(S s, List<(int, int, int)> days) {
    final sorted = [...days]
      ..sort((a, b) => (a.$2 / a.$3).compareTo(b.$2 / b.$3));
    final w = sorted[0], next = sorted[1];
    final clear = w.$3 - w.$2 >= 2 && w.$2 / w.$3 < next.$2 / next.$3;
    return clear
        ? s.worstWeekday(s.daysLong[w.$1].toLowerCase())
        : s.byWeekday;
  }

  Widget _key(BuildContext context, String label, {Color? fill, Color? border}) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: fill,
            border: border == null ? null : Border.all(color: border, width: 2),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: WayFonts.ui(size: 12.5, color: context.c.inkSoft)),
      ]);

  // ---- astinenze ----

  List<Widget> _abstinence(
      BuildContext context, AppData data, Task task, DateTime today) {
    final c = context.c;
    final s = context.s;
    final streak = data.derivedStreak(task);
    final toPeak = task.tau - streak;
    final past = data.pastRuns(task, today);
    final last = past.isEmpty ? null : past.first.days;
    final end = (SabusScoring.absEndK * task.tau).round();
    final top = [streak, for (final r in past.take(4)) r.days]
        .fold(1, (a, b) => a > b ? a : b);
    final milestones = [
      if (toPeak > 0) (s.milestonePeak, s.inDays(toPeak)),
      if (last != null && last >= streak)
        (s.milestoneBeatLast, s.inDays(last + 1 - streak)),
      if (end > streak) (s.milestoneEnd, s.inDays(end - streak)),
    ];
    // Data con l'anno solo se non e' quello corrente.
    String day(DateTime d) =>
        '${trendDay(s, d)}${d.year == today.year ? '' : ' ${d.year}'}';
    return [
      TrendCard(children: [
        BigNumber(
          value: '$streak',
          unit: s.cleanDays(streak).replaceFirst('$streak ', ''),
          below: Text(
              toPeak > 0
                  ? s.peakIn(toPeak)
                  : (toPeak == 0 ? s.peakNow : s.peakPassed),
              style: WayFonts.ui(size: 14.5, color: c.inkSoft)),
        ),
        RunChart(
          days: data.abstinenceDays(task, today),
          streak: streak,
          tau: task.tau,
          end: end,
        ),
      ]),
      TrendCard(gap: 10, children: [
        CardTitle(s.yourRuns),
        Column(children: [
          BarRow(
              label: s.runCurrent,
              value: '$streak',
              share: streak / top,
              color: c.accent,
              labelWidth: 128),
          for (final r in past.take(4))
            BarRow(
                label: s.runUntil(day(r.end)),
                value: '${r.days}',
                share: r.days / top,
                color: c.inkFaint,
                labelWidth: 128),
        ]),
      ]),
      if (milestones.isNotEmpty)
        TrendCard(
            gap: 10,
            children: [CardTitle(s.nextMilestones), FactRows(milestones)]),
    ];
  }

  // ---- peso sul bonus ----

  Widget _bonusFacts(
      BuildContext context, AppData data, Task task, DateTime today) {
    final s = context.s;
    final b = data.bonusBreakdown(today);
    int of(List<BonusPart> l) => l
        .where((e) => e.task.id == task.id)
        .fold(0, (a, e) => a + e.value);
    final up = of(b.carriers), down = of(b.brakes);
    final health = (data.taskHealth(task) * 100).round();
    return TrendCard(gap: 10, children: [
      CardTitle(s.onTodayBonus),
      FactRows([
        (s.factBrings, up > 0 ? '+$up' : '0'),
        if (down > 0) (s.factTakes, s.bonusLost(down)),
        (s.factStreak, s.inARow(data.derivedStreak(task))),
        (s.factHealth, '$health%'),
        if (health < 100)
          (s.factClean, s.inARow(data.rustRepairsLeft(task))),
      ]),
    ]);
  }
}

/// Sei settimane, da lunedi' a domenica: piena = riuscita, solo contorno =
/// mancata, solo numero = non prevista o futura.
class _Calendar extends StatelessWidget {
  const _Calendar(
      {required this.start, required this.today, required this.outcome});

  final DateTime start, today;
  final bool? Function(DateTime) outcome;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    Widget cell(DateTime d) {
      final o = outcome(d);
      final isToday = Dates.sameDay(d, today);
      return Semantics(
        label: '${trendDay(s, d)}'
            '${o == null ? '' : ', ${o ? s.dayDone : s.dayMissed}'}',
        excludeSemantics: true,
        child: Container(
          height: 38,
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: o == true ? c.easy : null,
            border: o == false
                ? Border.all(color: c.hard, width: 2)
                : (isToday ? Border.all(color: c.inkFaint) : null),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text('${d.day}',
              style: WayFonts.ui(
                  size: 13,
                  weight: o == null ? FontWeight.w400 : FontWeight.w700,
                  color: o == true
                      ? c.accentInk
                      : (o == false || isToday ? c.ink : c.inkFaint))),
        ),
      );
    }

    return Column(children: [
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: ExcludeSemantics(
              child: Text(s.daysLong[i].substring(0, 1),
                  textAlign: TextAlign.center,
                  style: WayFonts.mono(size: 11, color: c.inkFaint)),
            ),
          ),
      ]),
      const SizedBox(height: 4),
      for (var w = 0; w < _kCalendarWeeks; w++)
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(child: cell(Dates.addDays(start, w * 7 + i))),
        ]),
    ]);
  }
}
