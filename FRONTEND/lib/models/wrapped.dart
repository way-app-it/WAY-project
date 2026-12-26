import 'dart:math' as math;

import '../data/dates.dart';
import 'app_data.dart';
import 'goal_engine.dart';
import 'goals.dart';
import 'models.dart';
import 'sabus_scoring.dart';

// Wrapped: il racconto del mese (e dell'anno) in slide a storie. Solo dati
// gia' salvati, niente di nuovo da tracciare. Ogni mese escono l'intro, la
// presenza e il "tipo WAY" fissi, piu' alcuni format sorteggiati dal pool
// tra quelli che hanno dati: cosi' due mesi di fila non si somigliano.

/// Giorni di presenza minimi perche' il Wrapped di un mese esca.
const int wrappedMinPresentMonth = 10;

/// Giorni di presenza minimi per il Wrapped dell'anno.
const int wrappedMinPresentYear = 40;

/// Quanti format del pool finiscono in un Wrapped (oltre ai fissi).
const int wrappedPoolPicks = 6;

/// Giorni di calendario tra due date. Passa da UTC: con l'ora legale un
/// giorno dura 23 ore e `inDays` ne perderebbe uno.
int wrappedDaysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;

/// Periodo del Wrapped: un mese ('2026-11') o un anno ('2026').
class WrappedPeriod {
  const WrappedPeriod.month(this.year, int m)
      : month = m,
        yearly = false;
  const WrappedPeriod.year(this.year)
      : month = 0,
        yearly = true;

  final int year;

  /// 1-12; 0 per l'anno.
  final int month;
  final bool yearly;

  factory WrappedPeriod.parse(String key) {
    final p = key.split('-');
    final y = int.parse(p[0]);
    return p.length == 1
        ? WrappedPeriod.year(y)
        : WrappedPeriod.month(y, int.parse(p[1]));
  }

  String get key =>
      yearly ? '$year' : '$year-${month.toString().padLeft(2, '0')}';

  DateTime get start => yearly ? DateTime(year, 1, 1) : DateTime(year, month, 1);
  DateTime get end =>
      yearly ? DateTime(year, 12, 31) : DateTime(year, month + 1, 0);

  int get days => wrappedDaysBetween(start, end) + 1;

  /// Periodo precedente dello stesso tipo (per i confronti).
  WrappedPeriod get previous => yearly
      ? WrappedPeriod.year(year - 1)
      : (month == 1
          ? WrappedPeriod.month(year - 1, 12)
          : WrappedPeriod.month(year, month - 1));

  @override
  bool operator ==(Object other) => other is WrappedPeriod && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// Il "tipo WAY": due assi, costanza e spinta oltre il target.
enum WayType { metronome, engine, spark, explorer }

/// I format delle slide. [intro], [presence] e [type] sono fissi, gli altri
/// formano il pool da cui si sorteggia. L'ordine qui e' l'ordine del racconto.
enum WrappedFormat {
  intro,
  presence,
  quiz,
  points,
  perfectDays,
  clock,
  weekday,
  halves,
  topTasks,
  taskStreak,
  volume,
  abstinence,
  levelUps,
  comeback,
  bonus,
  goals,
  badges,
  compare,
  type,
}

const _fixedFormats = {
  WrappedFormat.intro,
  WrappedFormat.presence,
  WrappedFormat.type,
};

/// Statistiche di una task nel periodo.
class WrappedTaskStat {
  const WrappedTaskStat({
    required this.task,
    required this.done,
    required this.scheduled,
    required this.bestRun,
    required this.points,
    required this.volume,
  });

  final Task task;
  final int done;
  final int scheduled;

  /// Occorrenze riuscite di fila, la serie piu' lunga del periodo.
  final int bestRun;
  final double points;

  /// Somma delle quantita' registrate (solo misure).
  final double volume;

  double get rate => scheduled == 0 ? 0 : done / scheduled;
}

class WrappedLevelUp {
  const WrappedLevelUp(this.task, this.from, this.to);
  final Task task;
  final int from;
  final int to;
}

class WrappedRust {
  const WrappedRust(this.task, this.before, this.after, this.done, this.scheduled);
  final Task task;
  final double before;
  final double after;
  final int done;
  final int scheduled;
}

class WrappedGoal {
  const WrappedGoal(this.goal, this.from, this.to, this.progress);
  final Goal goal;
  final double from;
  final double to;
  final double progress;
}

enum WrappedMetric { presence, average, pointsPerDay }

/// Una riga di "Tu contro te": il valore di adesso e quello del periodo prima.
class WrappedDuel {
  const WrappedDuel(this.metric, this.now, this.before);
  final WrappedMetric metric;
  final double now;
  final double before;

  /// 1 vinta, 0 pari, -1 persa.
  int get outcome => now.compareTo(before);
}

/// Tutto quello che il Wrapped racconta di un periodo.
class WrappedStats {
  WrappedStats({
    required this.period,
    required this.present,
    required this.counted,
    required this.presentRun,
    required this.presence,
    required this.pcts,
    required this.points,
    required this.bonusPoints,
    required this.minutes,
    required this.weekdayAvg,
    required this.tasks,
    required this.levelUps,
    required this.rust,
    required this.goals,
    required this.badges,
    required this.abstinence,
    required this.consistency,
    required this.push,
    this.trackedFrom,
    this.prev,
  });

  final WrappedPeriod period;

  /// Giorni di presenza, su quelli che contano: dal primo giorno registrato
  /// (o dall'inizio del periodo, se usavi gia' WAY) fino a ieri. I giorni
  /// prima dell'installazione non sono assenze.
  final int present;
  final int counted;
  final int presentRun;

  /// Primo giorno contato quando hai iniziato a periodo gia' aperto; null se
  /// il periodo conta dal suo inizio.
  final DateTime? trackedFrom;

  /// Presenza giorno per giorno (null = fuori dal conto: prima di iniziare a
  /// usare WAY, o non ancora arrivato).
  final List<bool?> presence;

  /// % sigillata per giorno (null = nessun dato).
  final List<int?> pcts;
  final double points;
  final double bonusPoints;

  /// Minuti del giorno in cui hai chiuso le task.
  final List<int> minutes;

  /// Media % per giorno della settimana (0 = lunedi'), null senza dati.
  final List<double?> weekdayAvg;
  final List<WrappedTaskStat> tasks;
  final List<WrappedLevelUp> levelUps;
  final List<WrappedRust> rust;
  final List<WrappedGoal> goals;
  final List<String> badges;

  /// Astinenze: task e giorni puliti a fine periodo.
  final List<({Task task, int days})> abstinence;

  /// Assi del tipo WAY, entrambi in [0,1].
  final double consistency;
  final double push;

  /// Lo stesso periodo un passo indietro (solo i numeri di confronto).
  final WrappedStats? prev;

  // ---- derivati --------------------------------------------------------

  List<int> get _validPcts => [for (final p in pcts) if (p != null) p];

  double get avgPct {
    final v = _validPcts;
    return v.isEmpty ? 0 : v.reduce((a, b) => a + b) / v.length;
  }

  /// Indice (in [presence] e [pcts]) del primo giorno contato.
  int get firstIndex => trackedFrom == null
      ? 0
      : wrappedDaysBetween(period.start, trackedFrom!);

  /// Quota di giorni in cui c'eri, in [0,1].
  double get presenceShare => counted == 0 ? 0 : present / counted;

  /// Punti per giorno contato: l'unico modo di confrontare periodi di durata
  /// diversa (31 giorni contro 30, o contro un mese iniziato a meta').
  double get pointsPerDay => counted == 0 ? 0 : points / counted;

  /// Il periodo prima, se ha abbastanza presenza per un confronto onesto.
  WrappedStats? get comparable {
    final p = prev;
    if (p == null) return null;
    return p.present >= (period.yearly ? wrappedMinPresentYear : 5) ? p : null;
  }

  /// "Tu contro te" su valori che non dipendono dalla durata del periodo.
  /// Si confrontano i numeri arrotondati come a schermo: due valori che si
  /// leggono uguali sono un pareggio.
  List<WrappedDuel> get duels {
    final p = comparable;
    if (p == null) return const [];
    return [
      WrappedDuel(WrappedMetric.presence, (presenceShare * 100).roundToDouble(),
          (p.presenceShare * 100).roundToDouble()),
      WrappedDuel(WrappedMetric.average, avgPct.roundToDouble(),
          p.avgPct.roundToDouble()),
      WrappedDuel(
          WrappedMetric.pointsPerDay,
          (pointsPerDay * 10).round() / 10,
          (p.pointsPerDay * 10).round() / 10),
    ];
  }

  int get perfectDays => _validPcts.where((p) => p >= 100).length;

  ({DateTime day, int pct})? get bestDay {
    int? bi;
    for (var i = 0; i < pcts.length; i++) {
      final p = pcts[i];
      if (p != null && (bi == null || p > pcts[bi]!)) bi = i;
    }
    if (bi == null) return null;
    return (day: Dates.addDays(period.start, bi), pct: pcts[bi]!);
  }

  int get totalDone => tasks.fold(0, (a, t) => a + t.done);

  int? get bestWeekday => _extremeWeekday(true);
  int? get worstWeekday => _extremeWeekday(false);

  int? _extremeWeekday(bool best) {
    int? bi;
    for (var i = 0; i < 7; i++) {
      final v = weekdayAvg[i];
      if (v == null) continue;
      if (bi == null ||
          (best ? v > weekdayAvg[bi]! : v < weekdayAvg[bi]!)) {
        bi = i;
      }
    }
    return bi;
  }

  /// Quota delle task chiuse prima delle 10.
  double get morningShare => minutes.isEmpty
      ? 0
      : minutes.where((m) => m < 10 * 60).length / minutes.length;

  double get eveningShare => minutes.isEmpty
      ? 0
      : minutes.where((m) => m >= 19 * 60).length / minutes.length;

  double get dayShare =>
      minutes.isEmpty ? 0 : math.max(0, 1 - morningShare - eveningShare);

  /// Allodola, gufo o diurno. Il tipo scelto e' sempre una fascia in cui
  /// chiudi davvero tanto: "diurno" non e' il ripiego quando le altre due non
  /// arrivano alla soglia.
  String get chronotype {
    final m = morningShare, e = eveningShare, d = dayShare;
    if (m >= 0.5) return 'lark';
    if (e >= 0.4 && e >= m) return 'owl';
    if (d >= m && d >= e) return 'day';
    return m >= e ? 'lark' : 'owl';
  }

  /// Minuto di punta: centro della fascia di 30' con piu' chiusure.
  int? get peakMinute {
    if (minutes.isEmpty) return null;
    final bins = List.filled(48, 0);
    for (final m in minutes) {
      bins[(m ~/ 30).clamp(0, 47)]++;
    }
    var bi = 0;
    for (var i = 1; i < 48; i++) {
      if (bins[i] > bins[bi]) bi = i;
    }
    // Media dei minuti dentro la fascia, arrotondata a 5'.
    final inBin = minutes.where((m) => m ~/ 30 == bi).toList();
    final avg = inBin.reduce((a, b) => a + b) / inBin.length;
    return (avg / 5).round() * 5;
  }

  /// Media % della prima e della seconda meta' dei giorni contati.
  ({double first, double second})? get halves {
    final window = pcts.skip(firstIndex).take(counted).toList();
    final mid = window.length ~/ 2;
    double? avg(Iterable<int?> xs) {
      final v = [for (final x in xs) if (x != null) x];
      return v.length < 3 ? null : v.reduce((a, b) => a + b) / v.length;
    }

    final a = avg(window.take(mid));
    final b = avg(window.skip(mid));
    if (a == null || b == null) return null;
    return (first: a, second: b);
  }

  List<WrappedTaskStat> get topTasks {
    final l = tasks.where((t) => t.done > 0).toList()
      ..sort((a, b) {
        final c = b.done.compareTo(a.done);
        return c != 0 ? c : b.rate.compareTo(a.rate);
      });
    return l.take(5).toList();
  }

  WrappedTaskStat? get longestRun {
    WrappedTaskStat? best;
    for (final t in tasks) {
      if (best == null || t.bestRun > best.bestRun) best = t;
    }
    return best;
  }

  /// La misura con piu' volume, rispetto al proprio target.
  WrappedTaskStat? get topVolume {
    WrappedTaskStat? best;
    for (final t in tasks) {
      if (t.task.kind != TaskKind.measure || t.volume <= 0) continue;
      if (best == null ||
          t.volume / math.max(t.task.target, 1) >
              best.volume / math.max(best.task.target, 1)) {
        best = t;
      }
    }
    return best;
  }

  /// Quante volte il target (di oggi) sta nel volume di [topVolume].
  int get topVolumeTimes {
    final t = topVolume;
    return t == null || t.task.target <= 0
        ? 0
        : (t.volume / t.task.target).round();
  }

  WrappedRust? get comeback {
    WrappedRust? best;
    for (final r in rust) {
      final drop = r.before - r.after;
      if (r.before < 0.3 || drop < 0.2) continue;
      if (best == null || drop > best.before - best.after) best = r;
    }
    return best;
  }

  WrappedRust? get toResume {
    WrappedRust? worst;
    for (final r in rust) {
      if (r.after < 0.3 || r.task.id == comeback?.task.id) continue;
      if (worst == null || r.after > worst.after) worst = r;
    }
    return worst;
  }

  int get levelsGained => levelUps.fold(0, (a, l) => a + (l.to - l.from));

  WayType get type => typeOf(consistency, push);

  static WayType typeOf(double consistency, double push) {
    final c = consistency >= 0.7;
    final p = push >= 0.35;
    if (c && p) return WayType.engine;
    if (c) return WayType.metronome;
    if (p) return WayType.spark;
    return WayType.explorer;
  }

  /// Formats con abbastanza dati per raccontare qualcosa.
  bool eligible(WrappedFormat f) {
    switch (f) {
      case WrappedFormat.intro:
      case WrappedFormat.presence:
      case WrappedFormat.type:
        return true;
      case WrappedFormat.quiz:
        return totalDone >= 10;
      case WrappedFormat.points:
        return _validPcts.length >= 5 && points > 0;
      case WrappedFormat.perfectDays:
        return perfectDays >= 2;
      case WrappedFormat.clock:
        return minutes.length >= 15;
      case WrappedFormat.weekday:
        final v = weekdayAvg.whereType<double>().length;
        final b = bestWeekday, w = worstWeekday;
        return v >= 5 &&
            b != null &&
            w != null &&
            weekdayAvg[b]! - weekdayAvg[w]! >= 8;
      case WrappedFormat.halves:
        final h = halves;
        return h != null && (h.second - h.first).abs() >= 6;
      case WrappedFormat.topTasks:
        return topTasks.length >= 3;
      case WrappedFormat.taskStreak:
        return (longestRun?.bestRun ?? 0) >= 5;
      case WrappedFormat.volume:
        return topVolumeTimes >= 2;
      case WrappedFormat.abstinence:
        return abstinence.any((a) => a.days >= 7);
      case WrappedFormat.levelUps:
        return levelUps.isNotEmpty;
      case WrappedFormat.comeback:
        return comeback != null;
      case WrappedFormat.bonus:
        return bonusPoints >= 20;
      case WrappedFormat.goals:
        return goals.isNotEmpty;
      case WrappedFormat.badges:
        return badges.isNotEmpty;
      case WrappedFormat.compare:
        return comparable != null;
    }
  }

  /// Le slide di questo Wrapped: i fissi piu' [wrappedPoolPicks] format
  /// sorteggiati tra quelli con dati. Il sorteggio dipende dal periodo, cosi'
  /// riaprire lo stesso Wrapped mostra sempre le stesse slide.
  List<WrappedFormat> formats() {
    final pool = [
      for (final f in WrappedFormat.values)
        if (!_fixedFormats.contains(f) && eligible(f)) f,
    ];
    pool.shuffle(math.Random(wrappedSeed(period)));
    final picked = pool.take(wrappedPoolPicks).toSet();
    return [
      for (final f in WrappedFormat.values)
        if (_fixedFormats.contains(f) || picked.contains(f)) f,
    ];
  }
}

/// Seme stabile del sorteggio per un periodo (non dipende dall'hash di Dart).
int wrappedSeed(WrappedPeriod p) {
  var h = 17;
  for (final c in p.key.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return h;
}

extension WrappedData on AppData {
  /// Giorni di presenza nel periodo (fino a ieri).
  int presentIn(WrappedPeriod p) {
    final yesterday = Dates.addDays(Dates.today(), -1);
    var n = 0;
    for (var d = p.start; !d.isAfter(p.end) && !d.isAfter(yesterday);
        d = Dates.addDays(d, 1)) {
      if (wasPresent(d)) n++;
    }
    return n;
  }

  bool _hasEnough(WrappedPeriod p) =>
      presentIn(p) >=
      (p.yearly ? wrappedMinPresentYear : wrappedMinPresentMonth);

  /// Il Wrapped piu' recente disponibile: l'anno appena chiuso nel mese di
  /// gennaio (e dal 31 dicembre), altrimenti il mese appena chiuso.
  WrappedPeriod? get latestWrapped {
    final today = Dates.today();
    if (tasks.isEmpty) return null;
    final yearP = today.month == 12 && today.day == 31
        ? WrappedPeriod.year(today.year)
        : (today.month == 1 ? WrappedPeriod.year(today.year - 1) : null);
    if (yearP != null && _hasEnough(yearP)) return yearP;
    final last = today.month == 1
        ? WrappedPeriod.month(today.year - 1, 12)
        : WrappedPeriod.month(today.year, today.month - 1);
    return _hasEnough(last) ? last : null;
  }

  /// Pallino del profilo: c'e' un Wrapped che non hai ancora aperto.
  bool get wrappedNew {
    final l = latestWrapped;
    return l != null && !wrappedSeen.contains(l.key);
  }

  /// Wrapped passati (dal piu' recente), escluso [latestWrapped].
  List<WrappedPeriod> wrappedArchive({int max = 12}) {
    final latest = latestWrapped;
    final first = _firstDataDay();
    if (first == null) return const [];
    final today = Dates.today();
    final out = <WrappedPeriod>[];
    var p = today.month == 1
        ? WrappedPeriod.month(today.year - 1, 12)
        : WrappedPeriod.month(today.year, today.month - 1);
    while (out.length < max && !p.end.isBefore(first)) {
      if (p != latest && _hasEnough(p)) out.add(p);
      if (p.month == 12 && p.year < today.year) {
        final y = WrappedPeriod.year(p.year);
        if (y != latest && _hasEnough(y) && out.length < max) out.add(y);
      }
      p = p.previous;
    }
    return out;
  }

  /// Il primo giorno in cui WAY e' stato usato davvero (stessi segnali di
  /// [wasPresent]).
  DateTime? _firstDataDay() {
    String? min;
    for (final k in [
      for (final e in log.entries)
        if (e.value.isNotEmpty) e.key,
      ...presentDays,
      ...reviewed,
    ]) {
      if (min == null || k.compareTo(min) < 0) min = k;
    }
    return min == null ? null : Dates.parse(min);
  }

  /// Calcola le statistiche del periodo. [withPrev] aggiunge il periodo
  /// precedente (presenza, media, tipo) per i confronti.
  WrappedStats wrappedStats(WrappedPeriod p, {bool withPrev = true}) {
    final yesterday = Dates.addDays(Dates.today(), -1);
    // Prima di questo giorno WAY non c'era: ne' presenze ne' assenze.
    final first = _firstDataDay();
    final startedLate = first != null &&
        first.isAfter(p.start) &&
        !first.isAfter(p.end) &&
        !first.isAfter(yesterday);
    final presence = <bool?>[];
    final pcts = <int?>[];
    final wdSum = List.filled(7, 0.0), wdN = List.filled(7, 0);
    var present = 0, counted = 0, run = 0, bestPresentRun = 0;
    var points = 0.0, bonus = 0.0;
    final minutes = <int>[];

    final live = [
      for (final t in tasks)
        if (!t.isRecord && t.boost != TaskBoost.occasionSignal) t,
    ];
    final done = {for (final t in live) t.id: 0};
    final sched = {for (final t in live) t.id: 0};
    final runNow = {for (final t in live) t.id: 0};
    final runBest = {for (final t in live) t.id: 0};
    final pts = {for (final t in live) t.id: 0.0};
    final vol = {for (final t in live) t.id: 0.0};
    var measureOcc = 0, measureOver = 0;

    for (var d = p.start; !d.isAfter(p.end); d = Dates.addDays(d, 1)) {
      if (d.isAfter(yesterday) || first == null || d.isBefore(first)) {
        presence.add(null);
        pcts.add(null);
        continue;
      }
      counted++;
      final here = wasPresent(d);
      presence.add(here);
      if (here) {
        present++;
        run++;
        bestPresentRun = math.max(bestPresentRun, run);
      } else {
        run = 0;
      }
      final pct = here ? dayPercentSabus(d) : null;
      pcts.add(pct);
      if (pct != null) {
        final w = Dates.weekdayIndex(d);
        wdSum[w] += pct;
        wdN[w]++;
      }
      if (!here) continue;
      final tot = dayTotalPoints(d);
      if (tot != null) {
        points += tot;
        bonus += tot - tot / (1 + dayBonusEffective(d));
      }
      final k = Dates.key(d);
      minutes.addAll(doneAt[k]?.values ?? const <int>[]);
      for (final t in live) {
        if (!existsOn(t, d) || !inScopeOn(t, d) || !scheduledOn(t, d)) {
          continue;
        }
        sched[t.id] = sched[t.id]! + 1;
        final ok = taskCounts(t, d);
        if (ok) {
          done[t.id] = done[t.id]! + 1;
          runNow[t.id] = runNow[t.id]! + 1;
          runBest[t.id] = math.max(runBest[t.id]!, runNow[t.id]!);
        } else {
          runNow[t.id] = 0;
        }
        pts[t.id] = pts[t.id]! + taskDayEarned(t, d);
        if (t.kind == TaskKind.measure) {
          final v = valueOf(t, d);
          vol[t.id] = vol[t.id]! + v;
          measureOcc++;
          final tg = t.configOn(d).target;
          if (tg > 0 && v >= tg * 1.15) measureOver++;
        }
      }
    }

    final taskStats = [
      for (final t in live)
        if (sched[t.id]! > 0)
          WrappedTaskStat(
            task: t,
            done: done[t.id]!,
            scheduled: sched[t.id]!,
            bestRun: runBest[t.id]!,
            points: pts[t.id]!,
            volume: vol[t.id]!,
          ),
    ];

    // Level up: snapshot con 'until' dentro il periodo.
    final startK = Dates.key(p.start), endK = Dates.key(p.end);
    final ups = <WrappedLevelUp>[];
    for (final t in tasks) {
      if (t.archived) continue;
      final inP = t.levelHistory.where((s) {
        final u = s['until'];
        return u is String && u.compareTo(startK) >= 0 && u.compareTo(endK) <= 0;
      }).length;
      if (inP == 0) continue;
      final after = t.levelHistory.where((s) {
        final u = s['until'];
        return u is String && u.compareTo(endK) > 0;
      }).length;
      final to = t.level - after;
      ups.add(WrappedLevelUp(t, math.max(0, to - inP), to));
    }
    ups.sort((a, b) => b.to.compareTo(a.to));

    // Ruggine a inizio e fine periodo.
    final rustEnd = p.end.isAfter(yesterday) ? yesterday : p.end;
    final rust = <WrappedRust>[
      for (final s in taskStats)
        if (!s.task.archived &&
            s.task.kind != TaskKind.abstinence &&
            s.scheduled >= 4)
          WrappedRust(
            s.task,
            foldRustUpTo(s.task, Dates.addDays(p.start, -1)),
            foldRustUpTo(s.task, rustEnd),
            s.done,
            s.scheduled,
          ),
    ];

    // Obiettivi mossi nel periodo.
    final goalsMoved = <WrappedGoal>[];
    for (final g in goals) {
      if (g.status == GoalStatus.archived) continue;
      if (g.createdOn.isAfter(rustEnd)) continue;
      final from = goalValue(g, Dates.addDays(p.start, -1));
      final to = goalValue(g, rustEnd);
      if ((to - from).abs() < 1e-9) continue;
      final better = g.descending ? to < from : to > from;
      if (!better) continue;
      goalsMoved.add(WrappedGoal(g, from, to, goalProgress(g, rustEnd)));
    }
    goalsMoved.sort((a, b) => b.progress.compareTo(a.progress));

    final badgeIds = [
      for (final e in badges.entries)
        if (e.value.compareTo(startK) >= 0 && e.value.compareTo(endK) <= 0)
          e.key,
    ];

    final abst = [
      for (final s in taskStats)
        if (s.task.kind == TaskKind.abstinence && !s.task.archived)
          (task: s.task, days: derivedStreak(s.task, asOf: rustEnd)),
    ]..sort((a, b) => b.days.compareTo(a.days));

    final allSched = taskStats.fold(0, (a, s) => a + s.scheduled);
    final allDone = taskStats.fold(0, (a, s) => a + s.done);
    // Costanza: quanto chiudi quello che hai in programma, e quanto ci sei.
    final consistency = allSched == 0 || counted == 0
        ? 0.0
        : 0.75 * (allDone / allSched) + 0.25 * (present / counted);
    final validP = pcts.whereType<int>().toList();
    final perfectShare = validP.isEmpty
        ? 0.0
        : validP.where((x) => x >= 100).length / validP.length;
    final push = measureOcc == 0
        ? perfectShare
        : (measureOver / measureOcc + perfectShare) / 2;

    return WrappedStats(
      period: p,
      present: present,
      counted: counted,
      presentRun: bestPresentRun,
      presence: presence,
      pcts: pcts,
      points: points,
      bonusPoints: bonus,
      minutes: minutes,
      weekdayAvg: [
        for (var i = 0; i < 7; i++) wdN[i] == 0 ? null : wdSum[i] / wdN[i],
      ],
      tasks: taskStats,
      levelUps: ups,
      rust: rust,
      goals: goalsMoved,
      badges: badgeIds,
      abstinence: abst,
      consistency: consistency.clamp(0.0, 1.0),
      push: push.clamp(0.0, 1.0),
      trackedFrom: startedLate ? first : null,
      prev: withPrev ? wrappedStats(p.previous, withPrev: false) : null,
    );
  }
}
