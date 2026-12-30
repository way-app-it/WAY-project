import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/day_rating.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../widgets/trend_parts.dart' show trendNum;
import 'fx_controller.dart';

/// Che effetto deve fare un avviso: decide la vibrazione.
enum AlertTone { up, down, record }

class ProgressAlert {
  const ProgressAlert(this.notification, this.tone, {this.card});
  final FxNotification notification;
  final AlertTone tone;

  /// Se c'e', l'avviso merita il centro dello schermo: la capsula resta il
  /// ripiego per quando il centro e' occupato.
  final FxCard? card;
}

/// Ultimo stato di ruggine e bonus di cui l'utente e' stato avvisato. Si
/// salva, cosi' la ruggine cresciuta durante la notte si annuncia alla
/// prossima apertura invece di passare in silenzio.
class _Baseline {
  const _Baseline(this.scope, this.rust, this.bonus);

  /// Firma dello scope (task in scope + livelli): se cambia (altro
  /// ambiente, task nuove, level up) ruggine e bonus cambiano per ragioni
  /// che non sono progressi, quindi si riparte in silenzio.
  final String scope;
  final double rust;
  final double bonus;

  Map<String, dynamic> toJson() => {'s': scope, 'r': rust, 'b': bonus};

  static _Baseline? fromJson(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return _Baseline(j['s'] as String, (j['r'] as num).toDouble(),
          (j['b'] as num).toDouble());
    } catch (_) {
      return null;
    }
  }
}

/// Avvisi attivi sui progressi (issue 47): ruggine e bonus che salgono o
/// scendono, record storici superati. Non disegna niente: restituisce le
/// capsule da mettere in coda, chi chiama le mostra e vibra.
class ProgressAlerts {
  ProgressAlerts(this._prefs) : _base = _Baseline.fromJson(_prefs.getString(_key));

  static const _key = 'way.progressBaseline';

  /// Ultimo giorno in cui si e' annunciato il sorpasso della media.
  static const _averageKey = 'way.averageBeaten';

  /// Variazione minima della ruggine d'ambiente (quota di bonus in pausa)
  /// per meritare un avviso: sotto e' rumore del giorno.
  static const double rustStep = 0.05;

  /// Variazione minima del bonus effettivo (frazione): 2 punti.
  static const double bonusStep = 0.02;

  /// Giorni di storico prima che un "record" voglia dire qualcosa.
  static const int minHistoryDays = 7;

  /// Una serie precedente deve essere almeno cosi' lunga per essere un
  /// record da battere.
  static const int minStreakRecord = 3;

  final SharedPreferences _prefs;
  _Baseline? _base;

  static String scopeOf(AppData d) {
    final ids = [
      for (final t in d.tasksInScope())
        if (!t.archived) '${t.id}@${t.level}',
    ]..sort();
    return ids.join(',');
  }

  void _save(_Baseline b) {
    _base = b;
    _prefs.setString(_key, jsonEncode(b.toJson()));
  }

  /// Riparte da [data] senza avvisare (tutorial, avvisi spenti).
  void rebase(AppData data) => _save(_Baseline(scopeOf(data),
      data.environmentRust(), data.dayBonusEffective(Dates.today())));

  /// Ruggine e bonus rispetto all'ultimo avviso. La base si sposta solo
  /// quando un avviso parte: le derive lente si sommano finche' non contano.
  List<ProgressAlert> trend(AppData data, S s) {
    final scope = scopeOf(data);
    final rust = data.environmentRust();
    final bonus = data.dayBonusEffective(Dates.today());
    final b = _base;
    if (b == null || b.scope != scope) {
      _save(_Baseline(scope, rust, bonus));
      return const [];
    }
    final out = <ProgressAlert>[];
    final dr = rust - b.rust;
    final db = bonus - b.bonus;
    final rustMoved = dr.abs() >= rustStep;
    final bonusMoved = db.abs() >= bonusStep;
    int pct(double v) => (v * 100).round();

    if (rustMoved) {
      final up = dr > 0;
      // Se il bonus si e' mosso per colpa della ruggine lo dice la stessa
      // capsula: due avvisi per un fatto solo sarebbero rumore.
      final sameCause = bonusMoved && (db > 0) != up;
      final String sub;
      if (sameCause) {
        sub = s.alertBonusWas(pct(bonus), pct(b.bonus));
      } else if (!up && rust <= 0.001) {
        sub = s.alertRustClean;
      } else {
        // Quota del bonus persa davvero: il margine oltre il tetto puo'
        // assorbire la ruggine. Senza bonus resta la ruggine dell'ambiente.
        final full = data.dayBonusFraction(Dates.today());
        final lost = full > 0
            ? pct(data.dayBonusPaused(Dates.today()) / full)
            : pct(rust);
        sub = lost > 0 ? s.alertBonusPaused(lost) : s.alertRustAbsorbed;
      }
      String? worst;
      if (up) {
        final rusty = data.rustyInScope();
        if (rusty.isNotEmpty) worst = rusty.first.name;
      }
      out.add(ProgressAlert(
        FxNotification(
          title: up ? s.alertRustUp(worst) : s.alertRustDown,
          sub: sub,
        ),
        up ? AlertTone.down : AlertTone.up,
      ));
      if (sameCause) {
        _save(_Baseline(scope, rust, bonus));
        return out;
      }
    }
    if (bonusMoved) {
      final up = db > 0;
      out.add(ProgressAlert(
        FxNotification(
          title: up ? s.alertBonusUp(pct(bonus)) : s.alertBonusDown(pct(bonus)),
          sub: s.alertBonusDelta(pct(db)),
        ),
        up ? AlertTone.up : AlertTone.down,
      ));
    }
    if (rustMoved || bonusMoved) {
      _save(_Baseline(
          scope, rustMoved ? rust : b.rust, bonusMoved ? bonus : b.bonus));
    }
    return out;
  }

  /// Il sorpasso della media recente, una volta al giorno: togliere e
  /// rimettere una spunta non lo ripete.
  List<ProgressAlert> average(AppData prev, AppData next, S s) {
    final tk = Dates.key(Dates.today());
    if (_prefs.getString(_averageKey) == tk) return const [];
    // Solo dopo un gesto: cambiare ambiente sposta i punti da solo.
    if (mapEquals(prev.log[tk], next.log[tk])) return const [];
    final b = next.averageGoal();
    if (b == null || !b.beaten) return const [];
    final before = prev.dayTotalPoints(Dates.today());
    if (before == null || before > b.average) return const [];
    _prefs.setString(_averageKey, tk);
    final sub =
        s.alertAverageBeatenSub(trendNum(b.points), trendNum(b.average));
    return [
      ProgressAlert(
        FxNotification(title: s.alertAverageBeaten, sub: sub),
        AlertTone.up,
        card: FxCard(
          kind: FxCardKind.average,
          eyebrow: '',
          title: s.alertAverageBeaten,
          stats: [sub],
          points: b.points,
          average: b.average,
        ),
      ),
    ];
  }

  /// Record storici superati da [prev] a [next]: punteggio del giorno, task
  /// completate in un giorno, giorni pieni di fila, streak di una task.
  /// Scatta solo nel passaggio (prima sotto o pari al record, ora sopra),
  /// quindi una volta per record e non a ogni check-in successivo.
  static List<ProgressAlert> records(AppData prev, AppData next, S s) {
    final today = Dates.today();
    final tk = Dates.key(today);
    final pl = prev.log[tk] ?? const <String, double>{};
    final nl = next.log[tk] ?? const <String, double>{};
    final changed = <String>{
      for (final e in nl.entries)
        if ((pl[e.key] ?? 0) != e.value) e.key,
      for (final e in pl.entries)
        if (!nl.containsKey(e.key) && e.value != 0) e.key,
    };
    if (changed.isEmpty) return const [];

    final out = <ProgressAlert>[];
    ProgressAlert rec(String title, String sub, [String? iconKey]) =>
        ProgressAlert(
          FxNotification(title: title, sub: sub, iconKey: iconKey, hype: true),
          AlertTone.record,
        );

    final past = [
      for (final e in next.ledgerPct.entries)
        if (e.key.compareTo(tk) < 0) e,
    ]..sort((a, b) => a.key.compareTo(b.key));
    final enoughHistory = past.length >= minHistoryDays;

    // 1) Giorni pieni (>= 100%) di fila.
    final w0 = prev.dayWinStreak(), w1 = next.dayWinStreak();
    if (w1 > w0) {
      final best = bestPastRun([for (final e in past) e.value >= 100]);
      if (best >= minStreakRecord && w0 <= best && w1 > best) {
        out.add(rec(s.alertRecordDayStreak(w1), s.alertRecordWas(best)));
      }
    }

    // 2) Streak delle task appena registrate.
    for (final t in next.tasks) {
      if (!changed.contains(t.id) || next.isWeekly(t)) continue;
      Task? o;
      for (final x in prev.tasks) {
        if (x.id == t.id) o = x;
      }
      if (o == null) continue;
      final s0 = prev.derivedStreak(o), s1 = next.derivedStreak(t);
      if (s1 <= s0) continue;
      final best = bestPastTaskRun(next, t);
      if (best >= minStreakRecord && s0 <= best && s1 > best) {
        out.add(rec(s.alertRecordTaskStreak(t.name, s1),
            s.alertRecordWas(best), t.iconKey));
      }
    }

    if (enoughHistory) {
      // 3) Punteggio del giorno.
      final p0 = prev.dayPercentSabus(today), p1 = next.dayPercentSabus(today);
      if (p0 != null && p1 != null && p1 > p0) {
        final best = past.map((e) => e.value).reduce(math.max);
        if (best > 0 && p0 <= best && p1 > best) {
          out.add(rec(s.alertRecordScore(p1), s.alertRecordScoreWas(best)));
        }
      }

      // 4) Task completate in un giorno.
      final c0 = doneCount(prev, today), c1 = doneCount(next, today);
      if (c1 > c0) {
        var best = 0;
        for (final k in next.log.keys) {
          if (k.compareTo(tk) >= 0) continue;
          final d = DateTime.tryParse(k);
          if (d == null) continue;
          best = math.max(best, doneCount(next, d));
        }
        if (best >= minStreakRecord && c0 <= best && c1 > best) {
          out.add(rec(s.alertRecordCount(c1), s.alertRecordCountWas(best)));
        }
      }
    }
    // Al massimo due capsule di fila: un buon check-in non deve diventare
    // una sfilata.
    return out.length > 2 ? out.sublist(0, 2) : out;
  }

  /// Serie piu' lunga di `true` in [wins], ESCLUSA quella finale (e' la
  /// serie in corso, che si confronta col record e non con se stessa).
  static int bestPastRun(List<bool> wins) {
    var best = 0, cur = 0;
    for (final w in wins) {
      if (w) {
        cur++;
      } else {
        best = math.max(best, cur);
        cur = 0;
      }
    }
    return best;
  }

  /// Serie piu' lunga di occorrenze riuscite di [t] prima di quella in
  /// corso, con le stesse regole di [SabusScoring.derivedStreak]: i giorni
  /// assenti o fuori programma non contano e non spezzano.
  static int bestPastTaskRun(AppData d, Task t) {
    final today = Dates.today();
    var day = Dates.addDays(today, -400);
    final floor = t.streakSince;
    if (floor != null && day.isBefore(Dates.dayOf(floor))) {
      day = Dates.dayOf(floor);
    }
    final wins = <bool>[];
    while (day.isBefore(today)) {
      if (d.wasPresent(day) && d.inScopeOn(t, day) && d.scheduledOn(t, day)) {
        wins.add(d.taskCounts(t, day));
      }
      day = Dates.addDays(day, 1);
    }
    return bestPastRun(wins);
  }

  /// Task "attive" chiuse in [day]: quelle da fare (spunta, misura,
  /// rilevazione). Mantenimento e astinenza sono intatte per difetto e
  /// gonfierebbero il conto senza un gesto.
  static int doneCount(AppData d, DateTime day) {
    final l = d.log[Dates.key(day)];
    if (l == null || l.isEmpty) return 0;
    var n = 0;
    for (final t in d.tasks) {
      if (!l.containsKey(t.id)) continue;
      if (t.kind != TaskKind.complete && t.kind != TaskKind.measure) continue;
      if (d.taskCounts(t, day)) n++;
    }
    return n;
  }
}
