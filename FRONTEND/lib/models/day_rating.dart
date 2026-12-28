import 'dart:math' as math;

import '../data/dates.dart';
import '../data/day_cache.dart';
import 'app_data.dart';
import 'models.dart';
import 'sabus_scoring.dart';

/// Giorni con dato, subito prima di quello valutato, che fanno la media di
/// riferimento. Due settimane: dopo un cambio di passo il voto si riallinea
/// in una dozzina di giorni (con 40 ne servivano piu' di 30).
const int kReferenceDays = 14;

/// Sotto questi giorni di storico non c'e' ne' media ne' voto.
const int kReferenceMinDays = 7;

/// Oscillazione minima, come quota della media: chi e' molto regolare non
/// prende un brutto voto per un calo minimo.
const double kMinSwing = 0.08;

/// Com'e' andata una giornata rispetto a quelle subito prima.
enum DayRating { farBelow, below, usual, above, farAbove }

/// Il metro di una giornata: media e oscillazione tipica dei giorni PRIMA di
/// lei. Il giorno valutato resta fuori, cosi' il traguardo di oggi non si
/// sposta mentre lo raggiungi.
class DayReference {
  const DayReference(this.mean, this.swing);

  final double mean;

  /// Quanto cambiano di solito i punti da un giorno all'altro, sulla scala
  /// di una deviazione standard. Usare le differenze fra giorni vicini e non
  /// la distanza dalla media evita che una salita o una discesa costante
  /// allarghi la fascia e si nasconda da sola.
  final double swing;

  /// Distanza dalla media, in oscillazioni.
  double score(double value) => swing > 0 ? (value - mean) / swing : 0;

  /// Riferimento per il giorno dopo [before] (dal piu' vecchio al piu'
  /// recente). Null con troppo poco storico.
  static DayReference? of(List<double> before) {
    final from = math.max(0, before.length - kReferenceDays);
    final n = before.length - from;
    if (n < kReferenceMinDays) return null;
    var sum = 0.0, moves = 0.0;
    for (var i = from; i < before.length; i++) {
      sum += before[i];
      if (i > from) moves += (before[i] - before[i - 1]).abs();
    }
    final mean = sum / n;
    // 1.128: rapporto fra differenza media e deviazione standard per giorni
    // indipendenti.
    return DayReference(
        mean, math.max(moves / (n - 1) / 1.128, mean * kMinSwing));
  }
}

DayRating ratingOf(double score) {
  if (score < -1.5) return DayRating.farBelow;
  if (score < -0.5) return DayRating.below;
  if (score < 0.5) return DayRating.usual;
  if (score < 1.5) return DayRating.above;
  return DayRating.farAbove;
}

/// La media da superare oggi.
class DayGoal {
  const DayGoal(this.points, this.average, this.percent);

  /// Punti fatti oggi e media delle ultime due settimane.
  final double points, average;

  /// Dove cade la media sull'anello della giornata (0-100). Null se e'
  /// oltre il 100%: la tacca finirebbe nel punto sbagliato.
  final double? percent;

  bool get beaten => points > average;
}

/// Come sta andando oggi, a giornata in corso.
///
/// I punti fatti finora contro la media darebbero un voto basso ogni mattina.
/// Qui si aggiunge quello che di solito arriva ancora: per ogni task che manca,
/// la quota delle ultime due settimane in cui a quest'ora mancava e poi e'
/// stata fatta. A task finite resta il voto vero della giornata.
class DayPace {
  const DayPace(this.points, this.rest, this.doubt, this.reference);

  /// Punti gia' fatti, e quelli che di solito arrivano ancora.
  final double points, rest;

  /// Incertezza di [rest], sulla scala di una deviazione standard.
  final double doubt;
  final DayReference reference;

  /// Quanto conta il dubbio: con mezza deviazione si parla un po' piu' tardi,
  /// ma il voto torna indietro nella meta' dei giorni.
  static const double _caution = 0.5;

  double get projected => points + rest;

  /// Scarto dalla media in %, a questo ritmo. Null se la media e' zero.
  double? get change => reference.mean > 0
      ? (projected - reference.mean) / reference.mean * 100
      : null;

  /// Voto prudente: finche' il resto della giornata e' incerto resta verso la
  /// norma. I punti gia' fatti invece contano per intero.
  double get score {
    if (reference.swing <= 0) return 0;
    final gap = projected - reference.mean;
    final sure = math.max(0.0, gap.abs() - _caution * doubt) * gap.sign;
    return math.max(sure, points - reference.mean) / reference.swing;
  }
}

extension DayGoals on AppData {
  /// I giorni con dato prima di oggi che fanno la media, dal piu' vecchio.
  ({List<DateTime> days, DayReference reference})? _recentDays() {
    final days = <DateTime>[];
    final points = <double>[];
    final first = Dates.dayOf(firstLoggedDay);
    for (var d = Dates.addDays(Dates.today(), -1);
        !d.isBefore(first) && days.length < kReferenceDays;
        d = Dates.addDays(d, -1)) {
      final v = DayStatCache.of(this, d)?.points;
      if (v == null) continue;
      days.add(d);
      points.add(v);
    }
    final r = DayReference.of(points.reversed.toList());
    return r == null ? null : (days: days.reversed.toList(), reference: r);
  }

  /// Null con poco storico, in un giorno senza task, o se nemmeno facendo
  /// tutto si arriva alla media (es. un giorno con poche task previste).
  DayGoal? averageGoal() {
    final today = Dates.today();
    final now = DayStatCache.of(this, today);
    final expected = expectedPointsFor(today);
    if (now == null || expected <= 0) return null;
    final average = _recentDays()?.reference.mean;
    if (average == null || average <= 0) return null;
    if (now.points <= average && average >= expected * (1 + now.bonus)) {
      return null;
    }
    final pct = average / expected * 100;
    return DayGoal(now.points, average, pct > 100 ? null : pct);
  }

  /// Null con poco storico o se oggi non ha dati. [now] serve ai test.
  DayPace? todayPace({DateTime? now}) {
    final today = Dates.today();
    final stat = DayStatCache.of(this, today);
    final recent = stat == null ? null : _recentDays();
    if (stat == null || recent == null) return null;
    final clock = now ?? DateTime.now();
    final minute = clock.hour * 60 + clock.minute;

    // Per ogni task che manca: punti in palio e, nei giorni in cui a
    // quest'ora mancava, quanti sono andati e quanto ha reso.
    final open = <({double left, double value, int days, double done})>[];
    final scopes = [
      for (final d in recent.days) {for (final t in tasksInScopeOn(d)) t.id},
    ];
    for (final t in tasksInScopeOn(today)) {
      // Mantenimento e astinenza: gia' contate, o rotte e non recuperabili.
      if (t.isRecord ||
          (t.kind != TaskKind.complete && t.kind != TaskKind.measure) ||
          !scheduledOn(t, today) ||
          taskCounts(t, today) ||
          (isWeekly(t) &&
              weekCounted(t, Dates.mondayOf(today), upTo: today))) {
        continue;
      }
      final value =
          expectedAtTarget(t) * rustWeightOn(t, today) * alignmentOn(t);
      var days = 0;
      var done = 0.0;
      for (final (i, d) in recent.days.indexed) {
        if (!scopes[i].contains(t.id) ||
            !existsOn(t, d) ||
            !scheduledOn(t, d)) {
          continue;
        }
        final counted = taskCounts(t, d);
        // Senza orario, o corretta il giorno dopo (minuto 0): a quest'ora
        // non era segnata, quindi e' arrivata dopo.
        final at = doneMinute(t.id, d) ?? 0;
        if (counted && at > 0 && at <= minute) continue;
        days++;
        done += counted
            ? 1
            : isWeekly(t)
                ? 0
                : (taskPoints(t, d) / expectedAtTarget(t)).clamp(0.0, 1.0);
      }
      open.add((
        left: value - taskDayEarned(t, today),
        value: value,
        days: days,
        done: done,
      ));
    }

    // Con pochi giorni alle spalle una task prende in prestito il ritmo delle
    // altre, come se fosse un giorno in piu'.
    final n = open.fold(0, (s, o) => s + o.days);
    final common = n == 0 ? 0.0 : open.fold(0.0, (s, o) => s + o.done) / n;
    var rest = 0.0, spread = 0.0;
    for (final o in open) {
      final p = (o.done + common) / (o.days + 1);
      // Quello gia' fatto a meta' e' gia' nei punti.
      rest += math.max(0.0, p * o.value - (o.value - o.left));
      spread += o.left * o.left * p * (1 - p);
    }
    final k = 1 + stat.bonus;
    return DayPace(
        stat.points, rest * k, math.sqrt(spread) * k, recent.reference);
  }
}
