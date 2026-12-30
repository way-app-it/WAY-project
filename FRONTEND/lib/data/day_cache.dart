import 'dart:convert';

import '../models/app_data.dart';
import '../models/sabus_scoring.dart';
import 'dates.dart';

/// Punti e bonus di un giorno passato, pronti per i grafici.
class DayStat {
  const DayStat(this.points, this.bonus);

  /// Punti del giorno, bonus incluso.
  final double points;

  /// Bonus effettivo (frazione).
  final double bonus;
}

/// Cache dei giorni passati per i grafici.
///
/// Calcolare punti e bonus di un giorno passato costa molto (streak e
/// ruggine ricostruiti a ritroso per ogni task): sullo storico intero erano
/// centinaia di millisecondi a ogni ridisegno della Home, quindi anche a
/// ogni cambio di scheda. I giorni passati pero' dipendono solo dallo
/// storico, non da cosa fai oggi: li calcoliamo una volta e li teniamo
/// finche' lo storico (tutto tranne il giorno di oggi) non cambia. Oggi si
/// calcola sempre dal vivo.
class DayStatCache {
  DayStatCache._();

  static int? _sig;
  static String? _todayKey;
  static final Map<String, DayStat?> _past = {};
  static final Map<(String, String), double> _taskPast = {};

  /// Firma dello storico: tutto lo stato tranne cio' che riguarda oggi o
  /// la sola interfaccia.
  static int _signature(AppData d, String today) {
    final j = d.toJson();
    // Copie: toJson puo' restituire le mappe dello stato stesso.
    for (final k in ['log', 'doneAt', 'scopeDays', 'scopeLast', 'placeLast']) {
      j[k] = Map<String, dynamic>.of(j[k] as Map<String, dynamic>)
        ..remove(today);
    }
    for (final k in ['range', 'onboarding', 'hidden', 'hiddenDay']) {
      j.remove(k);
    }
    return jsonEncode(j).hashCode;
  }

  static DayStat? _compute(AppData d, DateTime day) {
    final pts = d.dayTotalPoints(day);
    if (pts == null) return null;
    return DayStat(pts, d.dayBonusEffective(day));
  }

  /// Statistica del giorno [day] (null = nessun dato).
  static DayStat? of(AppData d, DateTime day) {
    final today = Dates.key(Dates.today());
    final k = Dates.key(day);
    if (k == today) return _compute(d, day);
    _validate(d, today);
    return _past.putIfAbsent(k, () => _compute(d, day));
  }

  /// Punti della task [id] in [day], per gli obiettivi: i giorni passati si
  /// calcolano con [compute] una volta sola, oggi sempre dal vivo.
  static double taskPoints(
      AppData d, String id, DateTime day, double Function() compute) {
    final today = Dates.key(Dates.today());
    final k = Dates.key(day);
    if (k == today) return compute();
    _validate(d, today);
    return _taskPast.putIfAbsent((id, k), compute);
  }

  static AppData? _lastData;

  static void _validate(AppData d, String today) {
    if (identical(d, _lastData) && _todayKey == today) return;
    final sig = _signature(d, today);
    if (sig != _sig || _todayKey != today) {
      _past.clear();
      _taskPast.clear();
      _sig = sig;
      _todayKey = today;
    }
    _lastData = d;
  }

  /// Per i test.
  static void clear() {
    _past.clear();
    _taskPast.clear();
    _sig = null;
    _todayKey = null;
    _lastData = null;
  }
}
