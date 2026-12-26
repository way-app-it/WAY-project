import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../models/app_data.dart';
import '../models/goal_engine.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../models/share_moment.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../l10n/strings.dart';
import 'goals_screen.dart';
import 'share_screen.dart';

/// Riepilogo settimanale (docs/obiettivi.md, 15): solo dati osservati,
/// nessuna domanda all'utente. Si riferisce all'ultima settimana chiusa.
class WeeklyRecapScreen extends ConsumerStatefulWidget {
  const WeeklyRecapScreen({super.key});

  @override
  ConsumerState<WeeklyRecapScreen> createState() => _WeeklyRecapScreenState();
}

class _WeeklyRecapScreenState extends ConsumerState<WeeklyRecapScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(appProvider.notifier).markRecapSeen();
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final m = data.lastClosedMonday;
    final prev = Dates.addDays(m, -7);
    final end = Dates.addDays(m, 6);
    final share = data.shareWeek(context.s);

    // 1. Obiettivi
    final goals = data.activeGoals;

    // 2. Volume delle number, con record
    final numbers = [
      for (final t in data.tasks)
        if (!t.archived && t.kind == TaskKind.measure && !t.isRecord) t,
    ];
    final volumes = [
      for (final t in numbers)
        (
          task: t,
          now: data.weekVolume(t, m),
          before: data.weekVolume(t, prev),
          rec: data.weekRecords(t, m),
        ),
    ].where((x) => x.now > 0 || x.before > 0).toList();

    // 3. Task: level up, ruggine
    final levelUps = data.weekLevelUps(m);
    final rustChanges = [
      for (final t in data.tasks)
        if (!t.archived) (task: t, r: data.weekRust(t, m)),
    ];
    final rusted = rustChanges
        .where((x) => x.r.after - x.r.before >= 0.1)
        .toList()
      ..sort(
          (a, b) => (b.r.after - b.r.before).compareTo(a.r.after - a.r.before));
    final cleaned =
        rustChanges.where((x) => x.r.before - x.r.after >= 0.1).toList();

    // 4. Streak
    final streaks = [
      for (final t in data.tasksInScope())
        if (!t.archived && !t.isRecord)
          (task: t, s: data.derivedStreak(t, asOf: end)),
    ].where((x) => x.s >= 3).toList()
      ..sort((a, b) => b.s.compareTo(a.s));

    // 5. Punti
    final pts = data.weekPoints(m), ptsPrev = data.weekPoints(prev);

    // 6. Badge
    final badges = data.badgesInWeek(m);

    // 7. Un suggerimento solo
    String? tip;
    Task? weakest;
    for (final w in goals.expand(data.goalTasks)) {
      if (data.derivedRust(w) >= 0.1 &&
          (weakest == null ||
              data.derivedRust(w) > data.derivedRust(weakest))) {
        weakest = w;
      }
    }
    if (weakest != null) {
      tip = tr(
          context,
          '“${weakest.name}” è la task più arrugginita dei tuoi obiettivi: ripartire da lì sblocca il resto.',
          '“${weakest.name}” is the rustiest task of your goals: restarting there unlocks the rest.');
    } else if (rusted.isNotEmpty) {
      tip = tr(
          context,
          '“${rusted.first.task.name}” si è arrugginita questa settimana: due completamenti di fila iniziano a ripararla.',
          '“${rusted.first.task.name}” got rusty this week: two completions in a row start repairing it.');
    }

    int nextStreak(int s) =>
        [7, 14, 30, 60, 100].firstWhere((x) => x > s, orElse: () => s);

    Widget block(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionLabel(title),
            ...children,
          ]),
        );
    Widget line(String a, String b, {Color? color}) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Expanded(
                child: Text(a, style: WayFonts.ui(size: 13.5, color: c.ink))),
            Text(b, style: WayFonts.mono(size: 12, color: color ?? c.inkSoft)),
          ]),
        );
    String delta(double now, double before) {
      final d = now - before;
      if (before == 0) return fmtNum(now);
      return '${fmtNum(now)} (${d >= 0 ? '+' : ''}${fmtNum(d)})';
    }

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        title: Text(tr(context, 'Riepilogo della settimana', 'Weekly recap'),
            style: WayFonts.display(size: 18, color: c.ink)),
        actions: [
          if (share != null) ShareIconButton(moment: share, color: c.ink),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
        children: [
          Text('${Dates.key(m)} → ${Dates.key(end)}',
              style: WayFonts.mono(size: 12, color: c.inkFaint)),
          const SizedBox(height: 16),
          if (goals.isNotEmpty)
            block(tr(context, 'Obiettivi', 'Goals'), [
              for (final g in goals)
                () {
                  final it = context.s.lang == AppLang.it;
                  final v = data.goalValue(g, end);
                  final d = (v - data.goalValue(g, prev.add(const Duration(days: 6)))) *
                      (g.descending ? -1 : 1);
                  final moved = d > 0;
                  return line(
                    g.name,
                    '${fmtNum(v)} ${g.symbol(it)} · ${moved ? tr(context, 'avanti', 'moving') : tr(context, 'fermo', 'still')}',
                    color: moved ? c.easy : c.inkSoft,
                  );
                }(),
            ]),
          if (volumes.isNotEmpty)
            block(tr(context, 'Volume della settimana', 'Volume of the week'), [
              for (final x in volumes) ...[
                line(x.task.name, delta(x.now, x.before)),
                if (x.rec.bestWeek || x.rec.bestDay)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                        [
                          if (x.rec.bestWeek)
                            tr(context, 'Record: miglior settimana di sempre',
                                'Record: best week ever'),
                          if (x.rec.bestDay)
                            tr(context, 'Record: miglior singola sessione',
                                'Record: best single session'),
                        ].join(' · '),
                        style: WayFonts.mono(size: 11.5, color: c.accent)),
                  ),
              ],
            ]),
          block(tr(context, 'Task', 'Tasks'), [
            if (levelUps.isEmpty && rusted.isEmpty && cleaned.isEmpty)
              Text(
                  tr(
                      context,
                      'Settimana tranquilla: nessun level up, nessuna ruggine nuova.',
                      'A quiet week: no level ups, no new rust.'),
                  style: WayFonts.ui(size: 13, color: c.inkFaint)),
            for (final t in levelUps)
              line(t.name, 'LV${t.level}', color: c.easy),
            for (final x in rusted.take(3))
              line(x.task.name, tr(context, 'più ruggine', 'more rust'),
                  color: c.hard),
            for (final x in cleaned.take(3))
              line(x.task.name, tr(context, 'ruggine pulita', 'rust cleaned'),
                  color: c.easy),
          ]),
          if (streaks.isNotEmpty)
            block(tr(context, 'Streak', 'Streaks'), [
              for (final x in streaks.take(5))
                line(x.task.name, '${x.s} → ${nextStreak(x.s)}'),
            ]),
          block(tr(context, 'Punti', 'Points'), [
            line(tr(context, 'Questa settimana', 'This week'),
                delta(pts, ptsPrev)),
          ]),
          if (badges.isNotEmpty)
            block(tr(context, 'Badge', 'Badges'), [
              for (final b in badges) line(badgeLabel(context, data, b), ''),
            ]),
          if (tip != null)
            block(tr(context, 'Un suggerimento', 'One suggestion'), [
              Text(tip, style: WayFonts.ui(size: 13.5, color: c.inkSoft)),
            ]),
        ],
      ),
    );
  }
}
