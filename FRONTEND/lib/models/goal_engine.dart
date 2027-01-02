import 'dart:math' as math;

import '../data/dates.dart';
import '../data/day_cache.dart';
import 'app_data.dart';
import 'goals.dart';
import 'models.dart';
import 'sabus_scoring.dart';

/// Stato d'animo del commento motivazionale. Mai "sei in ritardo": i segnali
/// sono l'impegno (punti e salute delle task collegate) e i progressi.
enum GoalMood {
  /// Prime settimane: l'app sta imparando il ritmo.
  collecting,

  /// Nessuna task collegata: l'impegno non si puo' leggere.
  noTasks,
  keepGoing,

  /// Ti stai impegnando meno di prima.
  lessEffort,

  /// Procedi piano nonostante gli sforzi: continua o riprogetta le task.
  slowDespiteEffort,

  /// Impegno e progressi in calo: ripartire da una task piccola.
  restart,
  reached,
}

/// Energia di un'abitudine collegata: i punti di TUTTE le sue varianti
/// dall'inizio dell'obiettivo. [task] e' la principale (nome e icona);
/// [archived] = nessuna variante ancora in uso.
typedef TaskEnergy = ({
  Task task,
  double points,
  double share,
  double health,
  bool archived
});

/// Quota del valore giornaliero massimo data dalla task Tracking (domenica).
/// Si aggiunge al punteggio: non entra nei punti previsti del giorno.
const double trackingShare = 0.08;

/// [trackingShare] nei testi, es. "8%".
final String trackingShareLabel = '${(trackingShare * 100).round()}%';

/// Letture derivate degli obiettivi. Niente stato proprio: tutto si ricava
/// dagli obiettivi salvati, dal log e dalle task.
extension GoalEngine on AppData {
  Goal? goalById(String id) {
    for (final g in goals) {
      if (g.id == id) return g;
    }
    return null;
  }

  List<Goal> get activeGoals => [
        for (final g in goals)
          if (g.active) g
      ];

  /// Obiettivi arrivati al traguardo che aspettano la scelta dell'utente:
  /// archiviarli nella collezione o estenderli.
  List<Goal> get goalsAwaitingChoice => [
        for (final g in goals)
          if (g.awaitingChoice) g
      ];

  List<Goal> get reachedGoals => [
        for (final g in goals)
          if (g.status == GoalStatus.reached) g,
      ]..sort((a, b) => (b.reachedOn ?? '').compareTo(a.reachedOn ?? ''));

  /// Le abitudini collegate a [g], una sola volta ciascuna: il gruppo intero
  /// delle varianti, principale per prima, anche se ne e' collegata una sola.
  List<List<Task>> goalHabits(Goal g) {
    final seen = <String>{};
    return [
      for (final id in g.taskIds)
        if (taskById(id) case final t? when seen.add(variantRootId(t)))
          variantGroupOf(t),
    ];
  }

  /// Tutte le task in uso che contribuiscono a [g], varianti comprese.
  List<Task> goalTasks(Goal g) => [
        for (final group in goalHabits(g))
          for (final t in group)
            if (!t.archived) t,
      ];

  /// Gli obiettivi a cui e' collegata [t], o una sua variante.
  List<Goal> goalsOfTask(Task t) => [
        for (final g in goals)
          if (goalHasHabit(g, t)) g
      ];

  /// Gli obiettivi ancora aperti: in corso, o arrivati e in attesa della
  /// scelta (si possono estendere).
  List<Goal> get openGoals => [
        for (final g in goals)
          if (g.active || g.awaitingChoice) g
      ];

  /// [t] e' in uso ma ne' lei ne' una sua variante contribuisce a un
  /// obiettivo aperto. Senza obiettivi aperti e' sempre falso: non c'e'
  /// niente a cui contribuire.
  bool taskWithoutGoal(Task t) {
    if (t.archived) return false;
    final open = openGoals;
    return open.isNotEmpty && !open.any((g) => goalHasHabit(g, t));
  }

  /// Giorno ATTIVO dell'obiettivo: giorni dalla creazione, congelamenti esclusi.
  double goalActiveDay(Goal g, [DateTime? at]) => activeDaysBetween(g.createdOn,
      Dates.addDays(Dates.dayOf(at ?? Dates.today()), 1), pausedOn);

  // ---------------------------------------------------------------- valore

  Task? goalSourceTask(Goal g) =>
      g.sourceTaskId == null ? null : taskById(g.sourceTaskId!);

  /// Valore automatico dalla task trascinata nel tracker. null = nessuna
  /// task o nessun dato.
  double? goalAutoValue(Goal g, [DateTime? at]) {
    final t = goalSourceTask(g);
    if (t == null) return null;
    final day = Dates.dayOf(at ?? Dates.today());
    // Le varianti dello stesso tipo valgono come una task sola.
    final group = [
      for (final x in variantGroupOf(t))
        if (x.kind == t.kind) x,
    ];
    if (t.kind == TaskKind.abstinence || g.unit == GoalUnit.abstinence) {
      return (t.kind == TaskKind.abstinence && group.length > 1
              ? _cleanDays(group, day)
              : derivedStreak(t, asOf: day))
          .toDouble();
    }
    if (g.unit == GoalUnit.perWeek || t.kind != TaskKind.measure) {
      var n = 0;
      for (var i = 0; i < 7; i++) {
        if (_habitCounts(group, Dates.addDays(day, -i))) n++;
      }
      return n.toDouble();
    }
    double valueOn(DateTime d) =>
        group.fold(0.0, (s, x) => s + valueOf(x, d));
    // Misura: il meglio degli ultimi 7 giorni, altrimenti l'ultimo valore.
    double? best;
    for (var i = 0; i < 7; i++) {
      final v = valueOn(Dates.addDays(day, -i));
      if (v <= 0) continue;
      best = best == null
          ? v
          : (g.descending ? math.min(best, v) : math.max(best, v));
    }
    if (best != null) return best;
    final until = Dates.key(day);
    String? lastKey;
    for (final e in log.entries) {
      if (e.key.compareTo(until) > 0) continue;
      if (!group.any((x) => (e.value[x.id] ?? 0) > 0)) continue;
      if (lastKey == null || e.key.compareTo(lastKey) > 0) lastKey = e.key;
    }
    return lastKey == null ? null : valueOn(Dates.parse(lastKey));
  }

  /// L'abitudine [group] e' riuscita in [day]. Mantenimento e astinenza
  /// riescono anche senza segnare nulla: contano solo le varianti in uso quel
  /// giorno, e basta infrangerne una.
  bool _habitCounts(List<Task> group, DateTime day) {
    if (group.length == 1) return taskCounts(group.first, day);
    if (_loggedToEarn(group.first)) return group.any((t) => taskCounts(t, day));
    final live = [
      for (final t in group)
        if (existsOn(t, day) && inScopeOn(t, day)) t,
    ];
    return live.isNotEmpty && live.every((t) => taskCounts(t, day));
  }

  /// Giorni puliti di fila di un'astinenza con varianti: la serie passa da una
  /// all'altra, una ricaduta in una qualsiasi la interrompe.
  int _cleanDays(List<Task> group, DateTime day) {
    var n = 0;
    for (var i = 0; i < 400; i++) {
      final d = Dates.addDays(day, -i);
      final alive = [
        for (final t in group)
          if (existsOn(t, d) &&
              (t.streakSince == null ||
                  !d.isBefore(Dates.dayOf(t.streakSince!))))
            t,
      ];
      if (alive.isEmpty) break;
      if (!wasPresent(d)) continue;
      if (alive.any((t) => valueOf(t, d) > 0)) break;
      if (alive.any((t) => inScopeOn(t, d) && scheduledOn(t, d))) n++;
    }
    return n;
  }

  GoalReading? goalLastReading(Goal g, [DateTime? at]) {
    final until = Dates.key(at ?? Dates.today());
    GoalReading? last;
    for (final r in g.readings) {
      if (r.day.compareTo(until) <= 0) last = r;
    }
    return last;
  }

  /// Il valore con cui confrontare una rilevazione del giorno [dayKey]:
  /// quella precedente, o la partenza.
  double goalValueBefore(Goal g, String dayKey) {
    var v = g.start;
    for (final r in g.readings) {
      if (r.day.compareTo(dayKey) < 0) v = r.value;
    }
    return v;
  }

  /// Valore dell'obiettivo a fine giorno [at] (oggi incluso).
  double goalValue(Goal g, [DateTime? at]) =>
      goalAutoValue(g, at) ?? goalLastReading(g, at)?.value ?? g.start;

  /// Avanzamento [0,1] da partenza ad arrivo.
  double goalProgress(Goal g, [DateTime? at]) {
    if (g.target == g.start) return 1;
    return ((goalValue(g, at) - g.start) / (g.target - g.start))
        .clamp(0.0, 1.0);
  }

  /// Osservazioni per la calibrazione: (giorno attivo, valore). Le
  /// rilevazioni, piu' un campione a settimana per i valori automatici.
  List<({double t, double v})> goalObservations(Goal g) {
    final from = Dates.key(g.createdOn);
    final out = <({double t, double v})>[
      for (final r in g.readings)
        if (r.day.compareTo(from) >= 0)
          (t: goalActiveDay(g, Dates.parse(r.day)), v: r.value),
    ];
    if (goalSourceTask(g) != null) {
      var d = Dates.addDays(Dates.dayOf(g.createdOn), 6);
      while (!d.isAfter(Dates.today())) {
        final v = goalAutoValue(g, d);
        if (v != null) out.add((t: goalActiveDay(g, d), v: v));
        d = Dates.addDays(d, 7);
      }
    }
    out.sort((a, b) => a.t.compareTo(b.t));
    return out;
  }

  // ------------------------------------------------------------- milestone

  List<GoalStep> goalRoadmap(Goal g) => roadmap(g);

  GoalStep? goalNextStep(Goal g) {
    for (final s in roadmap(g)) {
      if (!s.reached) return s;
    }
    return null;
  }

  /// Data stimata di una milestone (i congelamenti futuri non si conoscono).
  DateTime goalStepDate(Goal g, GoalStep s) {
    final left = (s.atDay - goalActiveDay(g)).ceil();
    return Dates.addDays(Dates.today(), math.max(0, left));
  }

  /// Giorni attivi che mancano alla fine della raccolta dati.
  int goalCollectingDaysLeft(Goal g) =>
      math.max(0, (fitMinActiveDays - goalActiveDay(g)).ceil());

  // --------------------------------------------------------------- tracker

  bool goalTrackedInWeek(Goal g, DateTime monday, {DateTime? until}) {
    final a = Dates.key(monday);
    final b = Dates.key(until ?? Dates.addDays(monday, 6));
    return g.readings
        .any((r) => r.day.compareTo(a) >= 0 && r.day.compareTo(b) <= 0);
  }

  /// Obiettivi attivi senza rilevazioni nella settimana in corso.
  List<Goal> get goalsToTrack {
    final m = Dates.mondayOf(Dates.today());
    return [
      for (final g in activeGoals)
        if (!goalTrackedInWeek(g, m)) g
    ];
  }

  /// La task Tracking esiste nel giorno [d]: domenica, con obiettivi attivi.
  bool trackingDueOn(DateTime d) =>
      d.weekday == DateTime.sunday && _goalsLiveOn(d).isNotEmpty;

  List<Goal> _goalsLiveOn(DateTime d) {
    final k = Dates.key(d);
    return [
      for (final g in goals)
        if (Dates.key(g.createdOn).compareTo(k) <= 0 &&
            (g.status == GoalStatus.active ||
                ((g.status == GoalStatus.reached ||
                        g.status == GoalStatus.completed) &&
                    (g.reachedOn ?? '').compareTo(k) >= 0)))
          g,
    ];
  }

  /// Tracking fatto nella domenica [d]: ogni obiettivo vivo ha almeno una
  /// rilevazione nella settimana, entro quella domenica.
  bool trackingDoneOn(DateTime d) {
    if (!trackingDueOn(d)) return false;
    final m = Dates.mondayOf(d);
    return _goalsLiveOn(d).every((g) => goalTrackedInWeek(g, m, until: d));
  }

  /// Punti della task Tracking: [trackingShare] del valore giornaliero massimo
  /// (punti previsti del giorno), nella base e non nel bonus.
  double trackingPoints(DateTime d) =>
      trackingDoneOn(d) ? trackingShare * expectedPointsFor(d) : 0;

  // ----------------------------------------------------- energia e commento

  /// Check e number danno punti solo se segnate; mantenimento e astinenza
  /// anche senza far nulla.
  static bool _loggedToEarn(Task t) =>
      t.kind == TaskKind.complete || t.kind == TaskKind.measure;

  bool _hadDay(DateTime d) => wasPresent(d) || Dates.sameDay(d, Dates.today());

  /// Punti di [t] in [day] come valevano allora: requisiti e livello di quel
  /// giorno, cosi' un level up non riscrive il passato. L'allineamento c'e'
  /// sempre: i punti di un obiettivo non calano quando lo raggiungi.
  double _taskPointsOn(Task t, DateTime day) =>
      DayStatCache.taskPoints(this, t.id, day, () {
        final ups = t.levelHistory.length - t.configIndexOn(day);
        final then =
            t.configOn(day).copyWith(level: math.max(0, t.level - ups));
        // Una task archiviata non ha piu' ruggine: per i suoi giorni passati
        // si legge quella che aveva da attiva.
        final live = t.archived ? t.copyWith(archived: false) : t;
        return taskDayBase(t, day, as: then) *
            rustWeightOn(live, day) *
            SabusScoring.alignmentK;
      });

  /// Punti di un'abitudine in [day], varianti unite. Le varianti di
  /// mantenimento e astinenza non si sommano: ne vale una, in uso quel giorno,
  /// altrimenti averne tre varrebbe il triplo senza far nulla.
  double habitPointsOn(List<Task> group, DateTime day) {
    if (!_hadDay(day)) return 0;
    var earned = 0.0, kept = 0.0;
    for (final t in group) {
      if (_loggedToEarn(t)) {
        if (valueOf(t, day) > 0) earned += _taskPointsOn(t, day);
      } else if (existsOn(t, day) && inScopeOn(t, day)) {
        kept = math.max(kept, _taskPointsOn(t, day));
      }
    }
    return earned + kept;
  }

  double _habitPointsBetween(List<Task> group, DateTime from, DateTime to) {
    var s = 0.0;
    for (var d = Dates.dayOf(from); !d.isAfter(to); d = Dates.addDays(d, 1)) {
      s += habitPointsOn(group, d);
    }
    return s;
  }

  /// Da quando [g] raccoglie punti: la creazione (il primo tratto, se esteso).
  DateTime goalPointsFrom(Goal g) => Dates.parse(g.originDay);

  /// Fino a quando: oggi, o il giorno del traguardo se e' concluso.
  DateTime goalPointsTo(Goal g) => g.active || g.reachedOn == null
      ? Dates.today()
      : Dates.parse(g.reachedOn!);

  /// Punti dedicati a [g] finora: la somma delle righe di [goalEnergy].
  double goalPoints(Goal g) => goalHabits(g).fold(
      0.0,
      (s, group) =>
          s + _habitPointsBetween(group, goalPointsFrom(g), goalPointsTo(g)));

  /// Punti dedicati a [g] in [day]. null = nessun dato: giorno assente, oppure
  /// nessuna delle sue abitudini era prevista ne' e' stata fatta.
  double? goalPointsOn(Goal g, DateTime day) {
    if (!_hadDay(day)) return null;
    final habits = goalHabits(g);
    final pts = habits.fold(0.0, (s, h) => s + habitPointsOn(h, day));
    return pts > 0 || goalExpectedOn(g, day) ? pts : null;
  }

  /// Una delle abitudini di [g] era prevista in [day]. Una settimanale lo e'
  /// solo la domenica della settimana saltata.
  bool goalExpectedOn(Goal g, DateTime day) => goalHabits(g).any((h) => h.any(
      (t) =>
          existsOn(t, day) &&
          inScopeOn(t, day) &&
          scheduledOn(t, day) &&
          (!isWeekly(t) ||
              (day.weekday == DateTime.sunday &&
                  !weekCounted(t, Dates.mondayOf(day))))));

  /// Salute di un'abitudine: la media delle varianti in uso.
  double _habitHealth(List<Task> live) =>
      live.fold(0.0, (s, t) => s + taskHealth(t)) / live.length;

  /// Le abitudini collegate coi punti dati all'obiettivo, dalla piu' alta. Le
  /// archiviate restano finche' hanno punti nel totale.
  List<TaskEnergy> goalEnergy(Goal g) {
    final from = goalPointsFrom(g), to = goalPointsTo(g);
    final rows = [
      for (final h in goalHabits(g))
        (
          group: h,
          live: [
            for (final t in h)
              if (!t.archived) t
          ],
          points: _habitPointsBetween(h, from, to)
        ),
    ];
    final total = rows.fold<double>(0, (s, r) => s + r.points);
    return [
      for (final r in rows)
        if (r.live.isNotEmpty || r.points > 0)
          (
            task: r.group.first,
            points: r.points,
            share: total <= 0 ? 0.0 : r.points / total,
            health: r.live.isEmpty ? 1.0 : _habitHealth(r.live),
            archived: r.live.isEmpty,
          ),
    ]..sort((a, b) => b.points.compareTo(a.points));
  }

  /// Impegno recente rispetto a prima: punti delle ultime 2 settimane sulle 2
  /// precedenti (null se prima non c'era nulla da confrontare) e salute media.
  ({double? ratio, double health}) goalEffort(Goal g) {
    final today = Dates.today();
    var recent = 0.0, prev = 0.0, h = 0.0;
    var n = 0;
    for (final group in goalHabits(g)) {
      final live = [
        for (final t in group)
          if (!t.archived) t
      ];
      if (live.isEmpty) continue;
      n++;
      recent += _habitPointsBetween(group, Dates.addDays(today, -13), today);
      prev += _habitPointsBetween(
          group, Dates.addDays(today, -27), Dates.addDays(today, -14));
      h += _habitHealth(live);
    }
    if (n == 0) return (ratio: null, health: 1);
    return (ratio: prev <= 0 ? null : recent / prev, health: h / n);
  }

  /// Progressi lenti: nelle ultime 3 settimane meno della meta' di quanto la
  /// curva calibrata prevedeva per lo stesso tratto.
  bool goalProgressSlow(Goal g) {
    if (g.collecting) return false;
    final now = goalActiveDay(g);
    if (now < 21) return false;
    final ago = Dates.addDays(Dates.today(), -21);
    final gained = goalProgress(g) - goalProgress(g, ago);
    final span = g.target - g.start;
    final expected =
        (expectedValue(g, now) - expectedValue(g, now - 21)) / span;
    if (expected <= 0.001) return false;
    return gained < expected * 0.5;
  }

  GoalMood goalMood(Goal g) {
    if (g.status == GoalStatus.reached || g.awaitingChoice) {
      return GoalMood.reached;
    }
    if (goalTasks(g).isEmpty) return GoalMood.noTasks;
    final e = goalEffort(g);
    final lessEffort = e.health < 0.6 || (e.ratio != null && e.ratio! < 0.8);
    final slow = goalProgressSlow(g);
    if (lessEffort && slow) return GoalMood.restart;
    if (lessEffort) return GoalMood.lessEffort;
    if (slow) return GoalMood.slowDespiteEffort;
    if (g.collecting) return GoalMood.collecting;
    return GoalMood.keepGoing;
  }

  // ------------------------------------------------------------ estensione

  /// Giorni attivi spesi sul tratto in corso, fino all'arrivo se raggiunto.
  double goalLegDays(Goal g) =>
      goalActiveDay(g, g.reachedOn == null ? null : Dates.parse(g.reachedOn!));

  /// Prossimo traguardo suggerito per estendere [g] (vedi [suggestExtension]).
  double? goalExtensionSuggestion(Goal g) =>
      suggestExtension(g, goalValue(g), goalLegDays(g));

  /// Il valore da cui parte un'estensione: quello di oggi se ha superato
  /// l'arrivo, altrimenti l'arrivo stesso.
  double goalExtensionBase(Goal g) {
    final v = goalValue(g);
    return (v - g.target) * (g.descending ? -1 : 1) > 0 ? v : g.target;
  }

  // ---------------------------------------------------------- congelamento

  AppPause? get pauseToAcknowledge {
    for (final p in pauses.reversed) {
      if (!p.acknowledged && p.to != null) return p;
    }
    return null;
  }

  bool _rawPresent(String k) {
    if (presentDays.contains(k) || reviewed.contains(k)) return true;
    final l = log[k];
    return l != null && l.isNotEmpty;
  }

  /// Rileva l'inattivita' e apre un congelamento retroattivo:
  /// - assenza: nessun giorno presente per [pauseAbsenceDays] giorni;
  /// - presenza vuota: negli ultimi [pauseEmptyWindow] giorni chiusi, meno
  ///   del [pauseEmptyShare] delle occorrenze di check e number registrato.
  AppData withInactivityDetected() {
    if (tasks.isEmpty) return this;
    final today = Dates.today();
    final yesterday = Dates.addDays(today, -1);
    DateTime? lastPresent;
    for (var i = 1; i <= 120; i++) {
      final d = Dates.addDays(today, -i);
      if (_rawPresent(Dates.key(d))) {
        lastPresent = d;
        break;
      }
    }
    if (lastPresent != null) {
      final gapFrom = Dates.addDays(lastPresent, 1);
      final gap = yesterday.difference(gapFrom).inDays + 1;
      if (gap >= pauseAbsenceDays && !pausedOn(Dates.key(gapFrom))) {
        return _addPause(Dates.key(gapFrom), Dates.key(yesterday));
      }
    }
    final from = Dates.addDays(today, -pauseEmptyWindow);
    if (pausedOn(Dates.key(from)) || pausedOn(Dates.key(yesterday))) {
      return this;
    }
    var due = 0, done = 0, present = 0;
    for (var i = 0; i < pauseEmptyWindow; i++) {
      final d = Dates.addDays(from, i);
      final k = Dates.key(d);
      if (!_rawPresent(k)) continue;
      present++;
      for (final t in tasks) {
        if (t.archived || t.isBoosted) continue;
        if (t.kind != TaskKind.complete && t.kind != TaskKind.measure) continue;
        if (!existsOn(t, d) || !inScopeOn(t, d) || !scheduledOn(t, d)) continue;
        due++;
        if ((log[k]?[t.id] ?? 0) > 0) done++;
      }
    }
    if (present >= 2 && due >= 5 && done / due < pauseEmptyShare) {
      return _addPause(Dates.key(from), Dates.key(yesterday));
    }
    return this;
  }

  AppData _addPause(String from, String to) =>
      copyWith(pauses: [...pauses, AppPause(from: from, to: to)]);

  // ------------------------------------------------- riepilogo settimanale

  DateTime get lastClosedMonday =>
      Dates.addDays(Dates.mondayOf(Dates.today()), -7);

  bool weekPaused(DateTime monday) {
    for (var i = 0; i < 7; i++) {
      if (!pausedOn(Dates.key(Dates.addDays(monday, i)))) return false;
    }
    return true;
  }

  /// Riepilogo dell'ultima settimana chiusa gia' aperto: resta riapribile, ma
  /// senza l'annuncio.
  bool get recapSeen => recapSeenWeek == Dates.key(lastClosedMonday);

  bool get recapAvailable {
    if (tasks.isEmpty) return false;
    final m = lastClosedMonday;
    if (weekPaused(m)) return false;
    for (var i = 0; i < 7; i++) {
      if (wasPresent(Dates.addDays(m, i))) return true;
    }
    return false;
  }

  double weekVolume(Task t, DateTime monday) {
    var s = 0.0;
    for (var i = 0; i < 7; i++) {
      s += log[Dates.key(Dates.addDays(monday, i))]?[t.id] ?? 0;
    }
    return s;
  }

  ({bool bestWeek, bool bestDay}) weekRecords(Task t, DateTime monday) {
    final vol = weekVolume(t, monday);
    if (vol <= 0) return (bestWeek: false, bestDay: false);
    final start = Dates.key(monday);
    final end = Dates.key(Dates.addDays(monday, 6));
    var bestBefore = 0.0;
    final weekly = <String, double>{};
    var dayBefore = 0.0;
    var dayIn = 0.0;
    for (final e in log.entries) {
      final v = e.value[t.id];
      if (v == null || v <= 0) continue;
      if (e.key.compareTo(start) < 0) {
        final m = Dates.key(Dates.mondayOf(Dates.parse(e.key)));
        weekly[m] = (weekly[m] ?? 0) + v;
        dayBefore = math.max(dayBefore, v);
      } else if (e.key.compareTo(end) <= 0) {
        dayIn = math.max(dayIn, v);
      }
    }
    for (final v in weekly.values) {
      bestBefore = math.max(bestBefore, v);
    }
    final hadHistory = weekly.isNotEmpty;
    return (
      bestWeek: hadHistory && vol > bestBefore,
      bestDay: hadHistory && dayIn > dayBefore,
    );
  }

  double weekPoints(DateTime monday) {
    var s = 0.0;
    for (var i = 0; i < 7; i++) {
      final d = Dates.addDays(monday, i);
      if (d.isAfter(Dates.today())) break;
      s += dayTotalPoints(d) ?? 0;
    }
    return s;
  }

  List<Task> weekLevelUps(DateTime monday) {
    final start = Dates.key(monday);
    final end = Dates.key(Dates.addDays(monday, 6));
    return [
      for (final t in tasks)
        if (t.levelHistory.any((s) {
          final u = s['until'];
          return u is String &&
              u.compareTo(start) >= 0 &&
              u.compareTo(end) <= 0;
        }))
          t,
    ];
  }

  ({double before, double after}) weekRust(Task t, DateTime monday) => (
        before: foldRustUpTo(t, Dates.addDays(monday, -1)),
        after: foldRustUpTo(t, Dates.addDays(monday, 6)),
      );

  List<String> badgesInWeek(DateTime monday) {
    final start = Dates.key(monday);
    final end = Dates.key(Dates.addDays(monday, 6));
    return [
      for (final e in badges.entries)
        if (e.value.compareTo(start) >= 0 && e.value.compareTo(end) <= 0) e.key,
    ];
  }

  // -------------------------------------------------------- rilevazioni

  /// Scrive ([next]), corregge o toglie (null) la rilevazione di [dayKey].
  /// Se quella di prima aveva fatto scattare tappe o traguardo e nessun'altra
  /// li conferma, tornano indietro insieme ai badge: un errore di battitura
  /// non deve lasciare tracce.
  AppData withReading(String goalId, String dayKey, GoalReading? next) {
    final g = goalById(goalId);
    if (g == null) return this;
    GoalReading? old;
    for (final r in g.readings) {
      if (r.day == dayKey) old = r;
    }
    final readings = [
      for (final r in g.readings)
        if (r.day != dayKey) r,
      if (next != null) next,
    ]..sort((a, b) => a.day.compareTo(b.day));

    var out = g.copyWith(readings: readings);
    final outBadges = Map<String, String>.from(badges);
    // Con una task nel tracker il valore non viene dalle rilevazioni.
    if (old != null && goalAutoValue(g) == null) {
      final wrong = old.value;
      final legStart = g.legs.isEmpty ? '' : Dates.key(g.createdOn);
      // Vale solo cio' che [old] ha fatto scattare: dal suo giorno in poi, e
      // senza un'altra rilevazione del tratto che lo confermi.
      bool undone(double step, String day) =>
          passes(g, wrong, step) &&
          day.compareTo(dayKey) >= 0 &&
          !readings.any((r) =>
              r.day.compareTo(legStart) >= 0 && passes(g, r.value, step));

      final kept = g.reached
          .sublist(0, g.reached.lastIndexWhere((s) => !undone(s.value, s.day)) + 1);
      final before = g.totalSteps - g.reached.length;
      for (var i = kept.length; i < g.reached.length; i++) {
        outBadges.remove(_stepBadge(g, before + i + 1));
        final day = g.reached[i].day;
        if (outBadges['comeback:${g.id}'] == day &&
            !kept.any((s) => s.day == day)) {
          outBadges.remove('comeback:${g.id}');
        }
      }
      out = out.copyWith(reached: kept);
      final closed =
          g.awaitingChoice || g.status == GoalStatus.reached;
      if (closed && undone(g.target, g.reachedOn ?? dayKey)) {
        outBadges.remove(_targetBadge(g));
        out = out.copyWith(status: GoalStatus.active, clearReachedOn: true);
      }
    }
    return copyWith(
      goals: [for (final x in goals) x.id == goalId ? out : x],
      badges: outBadges,
    );
  }

  String _stepBadge(Goal g, int n) =>
      n == 1 ? 'first_step:${g.id}' : 'step:${g.id}:$n';

  /// Badge del traguardo di un obiettivo gia' concluso.
  String _targetBadge(Goal g) {
    if (g.legs.isEmpty) return 'goal:${g.id}';
    return g.mastery
        ? 'mastery:${g.id}:${g.masteryStars}'
        : 'goal:${g.id}:${g.level}';
  }

  // ---------------------------------------------------------- aggiornamento

  /// Calibrazione (fine raccolta dati e ricalcolo settimanale silenzioso),
  /// milestone raggiunte, traguardo e badge. Idempotente.
  AppData withGoalsRefreshed() {
    if (goals.isEmpty) return this;
    return _withArchivedSourcesFrozen()._goalsRefreshed();
  }

  /// Un'astinenza archiviata non si puo' piu' smentire (nessun posto dove
  /// segnare una ricaduta), quindi smette di alimentare gli obiettivi: resta
  /// il valore di oggi come rilevazione e da li' si continua a mano.
  AppData _withArchivedSourcesFrozen() {
    bool stale(Goal g) {
      final t = goalSourceTask(g);
      return t != null &&
          t.kind == TaskKind.abstinence &&
          variantGroupOf(t).every((x) => x.archived);
    }

    if (!goals.any(stale)) return this;
    final today = Dates.key(Dates.today());
    return copyWith(goals: [
      for (final g in goals)
        if (stale(g))
          g.copyWith(clearSource: true, readings: [
            for (final r in g.readings)
              if (r.day != today) r,
            GoalReading(day: today, value: goalValue(g)),
          ])
        else
          g,
    ]);
  }

  AppData _goalsRefreshed() {
    final today = Dates.key(Dates.today());
    final monday = Dates.key(Dates.mondayOf(Dates.today()));
    final newBadges = Map<String, String>.from(badges);
    var changed = false;
    final next = <Goal>[];
    for (var g in goals) {
      if (!g.active) {
        next.add(g);
        continue;
      }
      final v = goalValue(g);
      if (g.unit == GoalUnit.abstinence) {
        // Segue il calendario: mancano (arrivo - valore) giorni.
        final h = goalActiveDay(g) + (g.target - v).abs();
        if (g.horizonDays != h) {
          g = g.copyWith(horizonDays: h, curve: GoalCurve.linear);
          changed = true;
        }
      } else if (g.fitWeek != monday || g.collecting) {
        final ready = goalActiveDay(g) >= fitMinActiveDays;
        final fit = ready ? fitCurve(g, goalObservations(g)) : null;
        if (fit != null) {
          g = g.copyWith(
            curve: fit.curve,
            horizonDays: g.horizonDays == null
                ? fit.horizon
                : adaptHorizon(g.horizonDays!, fit.horizon),
            fitWeek: monday,
          );
          changed = true;
        } else if (!g.collecting && g.fitWeek != monday) {
          g = g.copyWith(fitWeek: monday);
          changed = true;
        }
      }
      final reached = [...g.reached];
      for (final s in roadmap(g)) {
        if (s.reached) continue;
        if (!passes(g, v, s.value)) break;
        reached.add(ReachedStep(value: s.value, day: today));
        // Le tappe di un obiettivo esteso continuano la numerazione.
        final n = reached.length + g.totalSteps - g.reached.length;
        newBadges.putIfAbsent(_stepBadge(g, n), () => today);
        if (_recentlyPaused()) {
          newBadges.putIfAbsent('comeback:${g.id}', () => today);
        }
      }
      if (reached.length != g.reached.length) {
        g = g.copyWith(reached: reached);
        changed = true;
      }
      if (passes(g, v, g.target)) {
        // Traguardo: l'utente sceglie se archiviarlo o estenderlo.
        g = g.copyWith(status: GoalStatus.completed, reachedOn: today);
        newBadges.putIfAbsent(_targetBadge(g), () => today);
        changed = true;
      }
      next.add(g);
    }
    if (!changed && newBadges.length == badges.length) return this;
    return copyWith(goals: next, badges: newBadges);
  }

  bool _recentlyPaused() {
    final limit = Dates.key(Dates.addDays(Dates.today(), -30));
    return pauses.any((p) => p.to != null && p.to!.compareTo(limit) >= 0);
  }

  AppData withWeekRecordBadges() {
    final m = lastClosedMonday;
    final id = 'record:${Dates.key(m)}';
    if (badges.containsKey(id)) return this;
    for (final t in tasks) {
      if (t.archived || t.kind != TaskKind.measure || t.isRecord) continue;
      final r = weekRecords(t, m);
      if (r.bestWeek) {
        return copyWith(badges: {
          ...badges,
          id: Dates.key(Dates.addDays(m, 6)),
        });
      }
    }
    return this;
  }
}
