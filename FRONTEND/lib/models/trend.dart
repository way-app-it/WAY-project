import '../data/dates.dart';
import '../data/day_cache.dart';
import 'app_data.dart';
import 'models.dart';
import 'sabus_scoring.dart';

/// Periodo di confronto delle abitudini, e del grafico nel loro dettaglio.
enum TrendPeriod { twoWeeks, threeMonths, all }

/// Variazione relativa (numeri) o in punti percentuali (riuscite) sotto cui
/// un'abitudine e' stabile.
const double kTrendStable = 0.05;

/// Occorrenze minime per lato perche' un confronto abbia senso.
const int kTrendMinOccurrences = 2;

/// Punti massimi nel grafico e nelle miniature dei periodi lunghi.
const int kTrendMaxPoints = 14;

/// Le due finestre da confrontare: [from]..[to] e' il periodo scelto,
/// [prevFrom]..[prevTo] quello prima (null se lo storico non basta).
class TrendWindow {
  const TrendWindow(this.from, this.to, {this.prevFrom, this.prevTo});
  final DateTime from, to;
  final DateTime? prevFrom, prevTo;

  bool contains(DateTime d) => !d.isBefore(from) && !d.isAfter(to);
}

/// Media del periodo [now] e di quello prima [before] (null = nessun dato).
class TrendCompare {
  const TrendCompare(this.now, this.before);
  final double? now, before;

  double? get delta =>
      now == null || before == null ? null : now! - before!;
}

/// Giorni recenti confrontati quando lo storico sta tutto in una schermata.
const int kTrendRecentDays = 14;

/// Giorni minimi prima della finestra visibile perche' il confronto regga.
const int kTrendMinBefore = 7;

/// Riassunto dei giorni visibili nel grafico scorrevole.
class VisibleTrend {
  const VisibleTrend(this.now, this.compare, {this.beforeDays});

  /// Media dei giorni visibili.
  final double now;

  /// Con [beforeDays]: i giorni visibili contro quelli subito prima. Senza:
  /// le ultime due settimane contro le due prima (o nessun confronto).
  final TrendCompare compare;
  final int? beforeDays;
}

/// Riassume i giorni da [start] a [end] (inclusi) di [values], dal piu'
/// vecchio al piu' recente. Li confronta con altrettanti giorni subito prima,
/// o con quelli che ci sono se bastano. Con lo storico tutto a schermo prima
/// non c'e' niente: allora dice come vanno le ultime due settimane.
/// [lastIsToday]: l'ultimo valore e' oggi, ancora in corso, e resta fuori
/// dalle medie se non e' l'unico.
VisibleTrend visibleTrend(List<double> values, int start, int end,
    {required bool lastIsToday}) {
  final n = values.length;
  final closed = lastIsToday ? n - 1 : n;
  final to = end + 1 > closed && start < closed ? closed : end + 1;
  final now = _mean(values.sublist(start, to))!;
  final len = end - start + 1;
  final before = start < len ? start : len;
  if (before >= kTrendMinBefore) {
    return VisibleTrend(
        now, TrendCompare(now, _mean(values.sublist(start - before, start))),
        beforeDays: before);
  }
  final cut = closed - kTrendRecentDays;
  if (end == n - 1 && cut >= kTrendMinBefore) {
    final from = cut - kTrendRecentDays;
    return VisibleTrend(
        now,
        TrendCompare(_mean(values.sublist(cut, closed)),
            _mean(values.sublist(from < 0 ? 0 : from, cut))));
  }
  return VisibleTrend(now, TrendCompare(now, null));
}

/// Media in un ambiente dentro il periodo.
class EnvAverage {
  const EnvAverage(this.id, this.name, this.value, this.days);

  /// Id dell'ambiente ('' = nessun ambiente).
  final String id;

  /// Null se nessun ambiente o se e' stato eliminato.
  final String? name;
  final double value;
  final int days;
}

/// Stato di un'abitudine: decide il gruppo in cui compare nella lista.
enum HabitStatus { recover, growing, falling, stable, fresh }

/// Un'abitudine (con tutte le sue varianti) nel periodo scelto.
class HabitTrend {
  const HabitTrend({
    required this.task,
    required this.compare,
    required this.series,
    required this.status,
    required this.streak,
    required this.health,
  });

  /// La variante attiva nell'ambiente di adesso.
  final Task task;

  /// Numeri: valore medio. Altre: quota di volte riuscite [0,1].
  final TrendCompare compare;

  /// Valori per la miniatura, dal piu' vecchio al piu' recente.
  final List<double> series;
  final HabitStatus status;
  final int streak;
  final double health;

  bool get isNumber => task.kind == TaskKind.measure;
}

/// La parte di una task nel bonus di oggi, in interi che sommano esattamente
/// al totale mostrato: punti di bonus se lo porta, % del bonus guadagnato se
/// lo toglie con la ruggine.
class BonusPart {
  const BonusPart(this.task, this.value);
  final Task task;
  final int value;
}

/// Il bonus di oggi scomposto: guadagnato = attivo + in pausa. La ruggine
/// agisce come percentuale ([rustPct]) del guadagnato.
class BonusBreakdown {
  const BonusBreakdown({
    required this.active,
    required this.paused,
    required this.rustLoss,
    required this.carriers,
    required this.brakes,
  });

  final int active, paused;
  int get earned => active + paused;

  /// Quota del guadagnato tolta dalla ruggine ([SabusScoring.dayRustLoss]).
  final double rustLoss;
  int get rustPct => (rustLoss * 100).round();
  final List<BonusPart> carriers, brakes;
}

/// Divide [total] tra le quote [shares] in interi che sommano a [total]
/// (metodo dei resti piu' alti).
List<int> apportion(int total, List<double> shares) {
  final sum = shares.fold(0.0, (a, b) => a + b);
  if (total <= 0 || sum <= 0) return List.filled(shares.length, 0);
  final exact = [for (final s in shares) s / sum * total];
  final out = [for (final e in exact) e.floor()];
  final order = [for (var i = 0; i < shares.length; i++) i]
    ..sort((a, b) {
      final c = (exact[b] - out[b]).compareTo(exact[a] - out[a]);
      return c != 0 ? c : a.compareTo(b);
    });
  var left = total - out.fold(0, (a, b) => a + b);
  for (final i in order) {
    if (left-- <= 0) break;
    out[i]++;
  }
  return out;
}

double? _mean(List<double> v) =>
    v.isEmpty ? null : v.fold(0.0, (a, b) => a + b) / v.length;

/// Riduce [v] a [max] medie di blocchi consecutivi (invariata se gia' corta).
List<double> condense(List<double> v, [int max = kTrendMaxPoints]) {
  if (v.length <= max) return v;
  return [
    for (var i = 0; i < max; i++)
      _mean(v.sublist(i * v.length ~/ max, (i + 1) * v.length ~/ max))!,
  ];
}

extension TrendStats on AppData {
  /// Finestre del periodo [p] che finisce in [today]. "Tutto" si confronta
  /// col primo mese, se lo storico e' lungo almeno due.
  TrendWindow trendWindow(TrendPeriod p, DateTime today) {
    final first = firstLoggedDay;
    TrendWindow last(int days) {
      final from = Dates.addDays(today, 1 - days);
      final prevTo = Dates.addDays(from, -1);
      return prevTo.isBefore(first)
          ? TrendWindow(from, today)
          : TrendWindow(from, today,
              prevFrom: Dates.addDays(from, -days), prevTo: prevTo);
    }

    return switch (p) {
      TrendPeriod.twoWeeks => last(14),
      TrendPeriod.threeMonths => last(91),
      TrendPeriod.all => first.isAfter(Dates.addDays(today, -60))
          ? TrendWindow(first, today)
          : TrendWindow(first, today,
              prevFrom: first, prevTo: Dates.addDays(first, 29)),
    };
  }

  /// Media di [value] nelle due finestre. Oggi resta fuori: e' ancora in
  /// corso e abbasserebbe la media (vale solo se non c'e' altro).
  TrendCompare trendCompare(
      TrendWindow w, DateTime today, double? Function(DateTime) value) {
    final now = _collect(w.from, Dates.addDays(today, -1), value);
    final v = now.isEmpty ? _collect(today, today, value) : now;
    final pf = w.prevFrom, pt = w.prevTo;
    final prev = pf == null ? const <double>[] : _collect(pf, pt!, value);
    return TrendCompare(
        _mean(v), prev.length < kTrendMinOccurrences ? null : _mean(prev));
  }

  List<double> _collect(
      DateTime from, DateTime to, double? Function(DateTime) value) {
    final out = <double>[];
    for (var d = from; !d.isAfter(to); d = Dates.addDays(d, 1)) {
      final v = value(d);
      if (v != null) out.add(v);
    }
    return out;
  }

  /// Media di [value] per ambiente nel periodo, dal piu' frequentato. Vuota
  /// se nel periodo c'e' stato un solo ambiente. Oggi escluso.
  List<EnvAverage> envAverages(
      TrendWindow w, DateTime today, double? Function(DateTime) value) {
    final sums = <String, List<double>>{};
    final names = <String, String?>{};
    for (var d = w.from; d.isBefore(today); d = Dates.addDays(d, 1)) {
      final m = placeMarkOn(d);
      final v = m == null ? null : value(d);
      if (v == null) continue;
      (sums[m!.id] ??= []).add(v);
      names[m.id] = m.name;
    }
    if (sums.length < 2) return const [];
    return [
      for (final e in sums.entries)
        EnvAverage(e.key, names[e.key], _mean(e.value)!, e.value.length),
    ]..sort((a, b) => b.days.compareTo(a.days));
  }

  // ---- abitudini ----

  /// Valore di un numero in [day], varianti unite: null se non era previsto
  /// li' o se non c'eri. Settimanale: contano i giorni in cui l'hai fatta e
  /// la settimana mancata (0 la domenica), non gli altri giorni possibili.
  double? habitValueOn(List<Task> group, DateTime day) {
    if (!wasPresent(day) && !Dates.sameDay(day, Dates.today())) return null;
    final v = variantGroupValueOn(group, day);
    if (v == null || v > 0) return v;
    if (group.every(isWeekly)) {
      return group.any((t) => outcomeOn(t, day) == false) ? 0 : null;
    }
    // Zero in un ambiente dove l'abitudine non c'e': non e' una mancanza.
    return group.any((t) =>
            t.configOn(day).activeOn(day) && inScopeOn(t, day))
        ? 0
        : null;
  }

  /// Esito di un'abitudine in [day], varianti unite: riuscita se lo e' almeno
  /// una variante, null se nessuna era prevista (o se non c'eri).
  bool? habitOutcomeOn(List<Task> group, DateTime day) {
    bool? out;
    for (final t in group) {
      final o = outcomeOn(t, day);
      if (o == true) return true;
      if (o == false) out = false;
    }
    return out;
  }

  /// Le varianti da unire per [t]: quelle dello stesso tipo, archiviate
  /// comprese.
  List<Task> habitGroup(Task t) => t.kind == TaskKind.measure
      ? measureVariantsOf(t)
      : [
          for (final x in variantGroupOf(t))
            if (x.kind == t.kind) x,
        ];

  /// Le abitudini dell'ambiente attivo nel periodo [p], una per gruppo di
  /// varianti, dalla variazione piu' forte. Rilevazioni ed eventi stanno
  /// negli Obiettivi.
  List<HabitTrend> habitTrends(TrendPeriod p, DateTime today) {
    final w = trendWindow(p, today);
    final seen = <String>{};
    final out = <HabitTrend>[];
    for (final t in tasksInScope()) {
      if (t.archived || t.isRecord || t.boost == TaskBoost.occasionSignal) {
        continue;
      }
      if (!seen.add(variantRootId(t))) continue;
      final group = habitGroup(t);
      double? value(DateTime d) {
        if (t.kind == TaskKind.measure) return habitValueOn(group, d);
        final o = habitOutcomeOn(group, d);
        return o == null ? null : (o ? 1 : 0);
      }

      final cmp = trendCompare(w, today, value);
      final series = _collect(w.from, Dates.addDays(today, -1), value);
      final health = taskHealth(t);
      out.add(HabitTrend(
        task: t,
        compare: cmp,
        series: condense(series),
        status: _statusOf(t, cmp, series.length, health),
        streak: derivedStreak(t),
        health: health,
      ));
    }
    out.sort((a, b) => _change(b).abs().compareTo(_change(a).abs()));
    return out;
  }

  static double _change(HabitTrend h) => _relative(h.task, h.compare) ?? 0;

  /// Variazione confrontabile tra tipi: relativa per i numeri, differenza di
  /// quote per le altre.
  static double? _relative(Task t, TrendCompare c) {
    final d = c.delta;
    if (d == null) return null;
    if (t.kind != TaskKind.measure) return d;
    return c.before == 0 ? (d > 0 ? 1 : 0) : d / c.before!;
  }

  static HabitStatus _statusOf(
      Task t, TrendCompare c, int occurrences, double health) {
    if (health < SabusScoring.rustFreeHealth) return HabitStatus.recover;
    final r = _relative(t, c);
    if (r == null || occurrences < kTrendMinOccurrences) {
      return HabitStatus.fresh;
    }
    if (r > kTrendStable) return HabitStatus.growing;
    if (r < -kTrendStable) return HabitStatus.falling;
    return HabitStatus.stable;
  }

  /// Serie pulite di un'astinenza chiuse da una ricaduta, dalla piu' recente:
  /// ultimo giorno pulito e durata. La serie in corso e' [derivedStreak].
  List<({DateTime end, int days})> pastRuns(Task t, DateTime today) {
    final out = <({DateTime end, int days})>[];
    final created = t.createdOn;
    var d = created == null ? firstLoggedDay : Dates.dayOf(created);
    var run = 0;
    DateTime? lastClean;
    for (; !d.isAfter(today); d = Dates.addDays(d, 1)) {
      final o = outcomeOn(t, d);
      if (o == true) {
        run++;
        lastClean = d;
      } else if (o == false) {
        if (run > 0) out.add((end: lastClean!, days: run));
        run = 0;
      }
    }
    return out.reversed.toList(growable: false);
  }

  // ---- bonus di oggi ----

  /// Il bonus di [day] scomposto per task. La curva e la ruggine agiscono sul
  /// totale, quindi il guadagnato si divide secondo [bonusDistribution] e la
  /// percentuale tolta dalla ruggine secondo [rustDistribution].
  BonusBreakdown bonusBreakdown(DateTime day) {
    final active = (dayBonusEffective(day) * 100).round();
    final paused = (dayBonusPaused(day) * 100).round();
    final rustLoss = dayRustLoss(day);
    final plus = bonusDistribution(day);
    final minus = [
      for (final e in rustDistribution())
        if (e.impact > 0) e,
    ];
    final up = apportion(active + paused, [for (final e in plus) e.share]);
    final down = apportion((rustLoss * 100).round(), [for (final e in minus) e.share]);
    return BonusBreakdown(
      active: active,
      paused: paused,
      rustLoss: rustLoss,
      carriers: [
        for (var i = 0; i < plus.length; i++)
          if (up[i] > 0) BonusPart(plus[i].task, up[i]),
      ],
      // Le task arrugginite restano anche a 0: dicono cosa ripulire.
      brakes: [
        for (var i = 0; i < minus.length; i++)
          BonusPart(minus[i].task, down[i]),
      ],
    );
  }

  /// Punti (bonus incluso) e bonus in % di [day], null senza dati.
  double? pointsOn(DateTime day) => DayStatCache.of(this, day)?.points;
  double? bonusPctOn(DateTime day) {
    final st = DayStatCache.of(this, day);
    return st == null ? null : st.bonus * 100;
  }
}
