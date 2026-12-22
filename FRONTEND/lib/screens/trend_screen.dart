import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../data/day_cache.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/day_chart.dart';
import '../widgets/bonus_distribution_card.dart';
import '../widgets/env_marks.dart';
import '../widgets/rust_distribution_card.dart';

/// Trend: il monitoraggio lungo. Percentuale Sabus nel tempo, streak reali,
/// e analisi separata di ogni task "number" con filtri (task + periodo).
enum _AnalysisMode { number, abstinence, bonus }

class TrendScreen extends ConsumerStatefulWidget {
  const TrendScreen({super.key});

  @override
  ConsumerState<TrendScreen> createState() => _TrendScreenState();
}

class _TrendScreenState extends ConsumerState<TrendScreen> {
  String? _numberTaskId;
  String? _absTaskId;
  _AnalysisMode _mode = _AnalysisMode.number;

  /// Punti visibili nel grafico dell'analisi (per media e massimo).
  (int, int)? _win;

  void _onWindow(int s, int e) {
    if (_win == (s, e)) return;
    setState(() => _win = (s, e));
  }

  /// Indici [start, end] della finestra visibile (gli ultimi punti se non
  /// ancora nota).
  (int, int) _visibleRange(List<DayPoint> pts) {
    final w = _win;
    if (w == null || w.$2 >= pts.length) {
      return (pts.length > kChartWindow ? pts.length - kChartWindow : 0,
          pts.length - 1);
    }
    return w;
  }

  /// I valori nella finestra visibile (tutti se non ancora nota).
  List<double> _visibleValues(List<DayPoint> pts) {
    if (pts.isEmpty) return const [];
    final (a, b) = _visibleRange(pts);
    return [for (var i = a; i <= b; i++) pts[i].value];
  }

  /// I cambi d'ambiente nella finestra visibile, per la legenda.
  Widget _envLegend(List<DayPoint> pts) {
    if (pts.isEmpty) return const SizedBox.shrink();
    final (a, b) = _visibleRange(pts);
    return EnvChangeLegend(changes: envChangesIn(pts, a, b));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final today = Dates.today();

    final pts = data.dayPoints(today);
    final bonusPct = (data.dayBonusEffective(today) * 100).round();
    final percentToday = data.dayPercentSabus(today);

    // ---- streak in corso ----
    final streaks = <({Task task, int streak})>[];
    for (final t in data.tasksInScope()) {
      if (t.archived) continue;
      final s = data.derivedStreak(t);
      if (s > 0) streaks.add((task: t, streak: s));
    }
    streaks.sort((a, b) => b.streak.compareTo(a.streak));
    final maxStreak = streaks.isEmpty ? 1 : (streaks.first.streak == 0 ? 1 : streaks.first.streak);

    // ---- analisi number ----
    // Un chip per abitudine (issue #63): le varianti di un numero sono la
    // stessa abitudine, quindi si mostra solo quella attiva qui e il grafico
    // unisce lo storico di tutte.
    final numberTasks = <Task>[];
    final numberRoots = <String>{};
    for (final t in data.tasksInScope()) {
      if (t.kind != TaskKind.measure || t.archived) continue;
      if (numberRoots.add(data.variantRootId(t))) numberTasks.add(t);
    }
    final selPicked =
        _numberTaskId != null ? data.taskById(_numberTaskId!) : null;
    final sel = selPicked != null &&
            numberRoots.contains(data.variantRootId(selPicked))
        ? numberTasks.firstWhere(
            (t) => data.variantRootId(t) == data.variantRootId(selPicked))
        : (numberTasks.isNotEmpty ? numberTasks.first : null);
    final abstinenceTasks = data.tasksInScope()
        .where((t) => t.kind == TaskKind.abstinence && !t.archived)
        .toList();
    final selAbs = _absTaskId != null
        ? data.taskById(_absTaskId!)
        : (abstinenceTasks.isNotEmpty ? abstinenceTasks.first : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(eyebrow: context.s.monitoring, title: context.s.trendTitle),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
            children: [
              // riepilogo di oggi
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.accentTint,
                  border: Border.all(color: c.accentSoft),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    _metric(context, context.s.metricPointsToday, pts.toStringAsFixed(1)),
                    _sep(context),
                    _metric(context, context.s.metricScore,
                        percentToday == null ? '—' : '$percentToday%'),
                    _sep(context),
                    _metric(context, context.s.metricBonus, '+$bonusPct%'),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // streak in corso
              SectionLabel(context.s.streakInProgress),
              const SizedBox(height: 8),
              if (streaks.isEmpty)
                EmptyStateBox(
                  icon: Icons.local_fire_department_outlined,
                  title: context.s.noActiveStreak,
                  body: context.s.noStreakBody,
                )
              else
                _panel(context, [
                  for (final e in streaks)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            child: Text(e.task.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: WayFonts.ui(size: 13, color: c.ink)),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: e.streak / maxStreak,
                                minHeight: 7,
                                backgroundColor: c.surface3,
                                valueColor: AlwaysStoppedAnimation(c.accent),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('${e.streak}', style: WayFonts.mono(size: 11, color: c.inkSoft)),
                        ],
                      ),
                    ),
                ]),
              const SizedBox(height: 22),

              // distribuzione: quali task portano piu' (e meno) bonus oggi
              SectionLabel(context.s.bonusDistTitle),
              const SizedBox(height: 8),
              const BonusDistributionCard(),
              const SizedBox(height: 22),

              // distribuzione: quali task pesano di piu' (e di meno) sulla ruggine
              SectionLabel(context.s.rustDistTitle),
              const SizedBox(height: 8),
              const RustDistributionCard(),
              const SizedBox(height: 22),

              // analisi
              SectionLabel(context.s.analysis),
              const SizedBox(height: 8),
              Segmented<_AnalysisMode>(
                values: _AnalysisMode.values,
                labels: [
                  context.s.modeNumber,
                  context.s.modeAbstinence,
                  context.s.modeBonus,
                ],
                selected: _mode,
                onChanged: (m) => setState(() {
                  _mode = m;
                  _win = null;
                }),
              ),
              const SizedBox(height: 10),
              if (_mode == _AnalysisMode.number) ...[
                if (numberTasks.isEmpty)
                  EmptyStateBox(
                    icon: Icons.query_stats_outlined,
                    title: context.s.noMeasureTask,
                    body: context.s.noMeasureBody,
                  )
                else ...[
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in numberTasks)
                      _chip(context, t.name, identical(t, sel),
                          () => setState(() {
                            _numberTaskId = t.id;
                            _win = null;
                          })),
                  ]),
                  const SizedBox(height: 10),
                  if (sel != null) _numberPanel(context, data, sel),
                ],
              ] else if (_mode == _AnalysisMode.abstinence) ...[
                if (abstinenceTasks.isEmpty)
                  EmptyStateBox(
                    icon: Icons.shield_outlined,
                    title: context.s.noAbstinence,
                    body: context.s.noAbstinenceBody,
                  )
                else ...[
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in abstinenceTasks)
                      _chip(context, t.name, identical(t, selAbs),
                          () => setState(() {
                            _absTaskId = t.id;
                            _win = null;
                          })),
                  ]),
                  const SizedBox(height: 10),
                  if (selAbs != null) _absPanel(context, data, selAbs),
                ],
              ] else ...[
                _bonusPanel(context, data),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _numberPanel(BuildContext context, AppData data, Task task) {
    final c = context.c;
    final group = data.measureVariantsOf(task);
    final pts = _groupPoints(data, group);
    final present = _visibleValues(pts);
    final avg = present.isEmpty ? 0.0 : present.reduce((a, b) => a + b) / present.length;
    final peak = present.isEmpty ? 0.0 : present.reduce((a, b) => a > b ? a : b);
    // Il numero nell'ambiente attuale: dall'ultimo cambio d'ambiente in poi.
    final envAvg = avgSinceLastEnvChange(pts);
    return _panel(context, [
      ScrollDayChart(
        key: ValueKey('n${data.variantRootId(task)}'),
        points: pts,
        guide: task.target,
        color: c.media,
        format: (v) => _num(v),
        onWindowChanged: _onWindow,
      ),
      _envLegend(pts),
      const SizedBox(height: 10),
      _footRow(context, context.s.avg, _num(avg), context.s.max, _num(peak)),
      if (envAvg != null) ...[
        const SizedBox(height: 6),
        Row(children: [
          Container(width: 2, height: 12, color: c.advice),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
                context.s.avgInEnv(
                    envAvg.env, '${envAvg.since.day}/${envAvg.since.month}'),
                style: WayFonts.mono(size: 9.5, color: c.inkSoft)),
          ),
          Text(_num(envAvg.avg),
              style: WayFonts.display(size: 14, color: c.ink)),
        ]),
      ],
      const SizedBox(height: 4),
      Text('-- target ${_num(task.target)}',
          style: WayFonts.mono(size: 9, color: c.inkFaint)),
      if (group.length > 1) ...[
        const SizedBox(height: 2),
        Text(context.s.variantsMergedNote(group.length),
            style: WayFonts.mono(size: 9, color: c.inkFaint)),
      ],
    ]);
  }

  Widget _absPanel(BuildContext context, AppData data, Task task) {
    final c = context.c;
    final today = Dates.today();
    final pts =
        _domainPoints(data, task, (d) => data.abstinenceRewardOn(task, d));
    final present = _visibleValues(pts);
    final cur = data.abstinenceRewardOn(task, today);
    final peak = present.isEmpty ? 0.0 : present.reduce((a, b) => a > b ? a : b);
    return _panel(context, [
      ScrollDayChart(
          key: ValueKey('a${task.id}'),
          points: pts,
          color: c.easy,
          format: (v) => '+${v.round()}%',
          onWindowChanged: _onWindow),
      _envLegend(pts),
      const SizedBox(height: 10),
      _footRow(context, context.s.today, _num(cur), context.s.peak, _num(peak)),
      const SizedBox(height: 4),
      Text(context.s.bellNote(task.tau),
          style: WayFonts.mono(size: 9, color: c.inkFaint)),
    ]);
  }

  Widget _bonusPanel(BuildContext context, AppData data) {
    final c = context.c;
    final today = Dates.today();
    // Bonus solo nei giorni con dato: i giorni assenti/liberi sono esclusi.
    final pts = buildDayPoints(
      first: data.firstLoggedDay,
      last: today,
      value: (d) {
        final st = DayStatCache.of(data, d);
        return st == null ? null : st.bonus * 100;
      },
      env: envOfDay(context, data),
    );
    final present = _visibleValues(pts);
    final avg =
        present.isEmpty ? 0.0 : present.reduce((a, b) => a + b) / present.length;
    final peak = present.isEmpty ? 0.0 : present.reduce((a, b) => a > b ? a : b);
    return _panel(context, [
      ScrollDayChart(
          key: const ValueKey('bonus'),
          points: pts,
          color: c.media,
          format: (v) => '+${v.round()}%',
          onWindowChanged: _onWindow),
      _envLegend(pts),
      const SizedBox(height: 10),
      _footRow(context, context.s.avg, '+${avg.round()}%', context.s.max, '+${peak.round()}%'),
      const SizedBox(height: 4),
      Text(context.s.bonusTimeNote,
          style: WayFonts.mono(size: 9, color: c.inkFaint)),
    ]);
  }

  // ---------- helpers serie ----------

  /// Serie di una task: solo i giorni in cui era prevista E l'utente c'era.
  /// I giorni non previsti non sono un buco; quelli previsti ma senza
  /// presenza sono esclusi e segnati come taglio.
  List<DayPoint> _domainPoints(
      AppData data, Task task, double Function(DateTime) f) {
    final context = this.context;
    final first = task.createdOn != null
        ? Dates.dayOf(task.createdOn!)
        : data.firstLoggedDay;
    final today = Dates.today();
    return buildDayPoints(
      first: first,
      last: today,
      expected: task.activeOn,
      env: envOfDay(context, data),
      value: (d) => task.activeOn(d) &&
              (data.wasPresent(d) || Dates.key(d) == Dates.key(today))
          ? f(d)
          : null,
    );
  }

  /// Serie unita di un gruppo di varianti "number" (issue #63): un giorno
  /// conta se almeno una variante era prevista e l'utente c'era; il valore
  /// e' la somma di quanto registrato dalle varianti previste.
  List<DayPoint> _groupPoints(AppData data, List<Task> group) {
    final today = Dates.today();
    return buildDayPoints(
      first: data.variantGroupFirstDay(group),
      last: today,
      expected: (d) => data.variantGroupExpectedOn(group, d),
      value: (d) => data.wasPresent(d) || Dates.key(d) == Dates.key(today)
          ? data.variantGroupValueOn(group, d)
          : null,
    );
  }

  // ---------- widget di supporto ----------
  Widget _panel(BuildContext context, List<Widget> children) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  Widget _metric(BuildContext context, String label, String value) {
    final c = context.c;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: WayFonts.label(color: c.inkFaint, size: 9)),
          const SizedBox(height: 3),
          Text(value, style: WayFonts.display(size: 18, color: c.ink)),
        ],
      ),
    );
  }

  Widget _sep(BuildContext context) => Container(
      width: 1, height: 30, margin: const EdgeInsets.symmetric(horizontal: 12),
      color: context.c.accentSoft);

  Widget _footRow(BuildContext context, String l1, String v1, String l2, String v2) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.only(top: 9),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l1, style: WayFonts.label(color: c.inkFaint, size: 9)),
            Text(v1, style: WayFonts.display(size: 16, color: c.ink)),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(l2, style: WayFonts.label(color: c.inkFaint, size: 9)),
            Text(v2, style: WayFonts.display(size: 16, color: c.ink)),
          ]),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String label, bool on, VoidCallback onTap) {
    final c = context.c;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: on ? c.accentTint : c.surface2,
          border: Border.all(color: on ? c.accent : c.line),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label,
            style: WayFonts.ui(size: 12.5, weight: FontWeight.w600, color: on ? c.accent : c.inkSoft)),
      ),
    );
  }

  String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}
