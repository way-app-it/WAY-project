import 'dart:math' as math;

import '../data/dates.dart';
import '../data/day_cache.dart';
import 'app_data.dart';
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

extension DayGoals on AppData {
  /// Null con poco storico, in un giorno senza task, o se nemmeno facendo
  /// tutto si arriva alla media (es. un giorno con poche task previste).
  DayGoal? averageGoal() {
    final today = Dates.today();
    final now = DayStatCache.of(this, today);
    final expected = expectedPointsFor(today);
    if (now == null || expected <= 0) return null;
    final past = <double>[];
    final first = Dates.dayOf(firstLoggedDay);
    for (var d = Dates.addDays(today, -1);
        !d.isBefore(first) && past.length < kReferenceDays;
        d = Dates.addDays(d, -1)) {
      final v = DayStatCache.of(this, d)?.points;
      if (v != null) past.add(v);
    }
    final average = DayReference.of(past.reversed.toList())?.mean;
    if (average == null || average <= 0) return null;
    if (now.points <= average && average >= expected * (1 + now.bonus)) {
      return null;
    }
    final pct = average / expected * 100;
    return DayGoal(now.points, average, pct > 100 ? null : pct);
  }
}
