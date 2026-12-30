import 'dart:math' as math;

import '../data/dates.dart';
import 'app_data.dart';
import 'goal_engine.dart';
import 'goals.dart';
import 'sabus_scoring.dart';

/// Giorni di calendario su cui si misura la priorita': una settimana intera,
/// cosi' una task prevista solo il lunedi' non fa saltare la curva.
const int kPriorityDays = 7;

/// Curve al massimo: oltre, i colori non si distinguono piu' e gli obiettivi
/// con meno punti si sommano in un'unica voce.
const int kPriorityMaxLines = 8;

/// Come si dividono fra gli obiettivi i punti dati agli obiettivi. La
/// priorita' di un obiettivo e' la sua quota sul totale, non i punti: una
/// giornata scarsa per tutti non cambia le priorita'.
class GoalPriorities {
  GoalPriorities._(this.goals, this._points);

  /// Una voce per curva, nell'ordine in cui gli obiettivi sono stati creati:
  /// non dipende da chi e' primo, quindi i colori restano fermi. L'ultima e'
  /// null se raccoglie gli obiettivi oltre [kPriorityMaxLines].
  final List<Goal?> goals;

  /// Punti di ogni voce, solo per i giorni con dato.
  final Map<DateTime, List<double>> _points;

  bool get isEmpty => goals.isEmpty;

  /// Primo giorno con dato (null = nessuno).
  DateTime? get firstDay => _points.isEmpty ? null : _points.keys.first;

  /// Quote [0,1] di ogni voce fra [from] e [to] inclusi: 0 = nessun punto in
  /// quei giorni. Null se nessun obiettivo ne ha.
  List<double>? sharesBetween(DateTime from, DateTime to) {
    final sum = List.filled(goals.length, 0.0);
    for (var d = Dates.dayOf(from); !d.isAfter(to); d = Dates.addDays(d, 1)) {
      final p = _points[d];
      if (p == null) continue;
      for (var i = 0; i < sum.length; i++) {
        sum[i] += p[i];
      }
    }
    final total = sum.fold(0.0, (a, b) => a + b);
    return total <= 0 ? null : [for (final v in sum) v / total];
  }

  /// Priorita' in [day]: le quote degli ultimi [kPriorityDays] giorni. Null
  /// se quel giorno non ha dati o se non c'e' nessun punto da dividere.
  List<double>? sharesOn(DateTime day) => _points.containsKey(Dates.dayOf(day))
      ? sharesBetween(Dates.addDays(day, 1 - kPriorityDays), day)
      : null;
}

extension GoalPriorityData on AppData {
  /// Priorita' degli obiettivi fino a [today], al massimo sugli ultimi
  /// [maxDays] giorni. Gli archiviati (tolti dall'utente) non contano; quelli
  /// raggiunti contano fino al giorno del traguardo.
  GoalPriorities goalPriorities(DateTime today, {int maxDays = 400}) {
    final end = Dates.dayOf(today);
    final floor = Dates.addDays(end, -maxDays);
    final all = [
      for (final g in goals)
        if (g.status != GoalStatus.archived)
          (goal: g, from: goalPointsFrom(g), to: goalPointsTo(g)),
    ];
    if (all.isEmpty) return GoalPriorities._(const [], const {});
    var d = all.map((e) => e.from).reduce((a, b) => a.isBefore(b) ? a : b);
    if (d.isBefore(floor)) d = floor;
    final raw = <DateTime, List<double>>{};
    final totals = List.filled(all.length, 0.0);
    for (; !d.isAfter(end); d = Dates.addDays(d, 1)) {
      if (!wasPresent(d) && !Dates.sameDay(d, end)) continue;
      final row = [
        for (final e in all)
          d.isBefore(e.from) || d.isAfter(e.to)
              ? 0.0
              : goalPointsOn(e.goal, d) ?? 0.0,
      ];
      raw[d] = row;
      for (var i = 0; i < row.length; i++) {
        totals[i] += row[i];
      }
    }
    var kept = [
      for (var i = 0; i < all.length; i++)
        if (totals[i] > 0) i,
    ];
    var rest = const <int>[];
    if (kept.length > kPriorityMaxLines) {
      final rank = [...kept]..sort((a, b) => totals[b].compareTo(totals[a]));
      final top = rank.take(kPriorityMaxLines - 1).toSet();
      rest = [for (final i in kept) if (!top.contains(i)) i];
      kept = [for (final i in kept) if (top.contains(i)) i];
    }
    if (kept.isEmpty) return GoalPriorities._(const [], const {});
    return GoalPriorities._(
      [for (final i in kept) all[i].goal, if (rest.isNotEmpty) null],
      {
        for (final e in raw.entries)
          e.key: [
            for (final i in kept) math.max(0.0, e.value[i]),
            if (rest.isNotEmpty) rest.fold(0.0, (s, i) => s + e.value[i]),
          ],
      },
    );
  }
}
