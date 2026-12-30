import 'dart:math' as math;

import '../data/dates.dart';
import '../data/packs.dart';
import 'app_data.dart';
import 'goal_engine.dart';
import 'goals.dart';
import 'models.dart';

/// Logica di punteggio di Sabus, iniettata sul modello di WAY (additiva):
/// punti con moltiplicatore di livello, number nerfato (al target = 0.5*target;
/// l'esponenziale premia le unità e accelera oltre il target), bonus da streak,
/// e streak DERIVATO dal log. Non tocca percentOf/dayScore esistenti.
// ---- Costanti number (tarabili) ----
const double _numBase = 2.0;       // un number a target vale 2x una checklist
const double _expK = 2.0;          // esponente della curva esponenziale al valore base (livello 0)

/// Esponente effettivo dell'esponenziale per un moltiplicatore [mult].
/// Quando il valore della singola occorrenza raddoppia, la parte di
/// accelerazione si dimezza: la task vale di piu' ma cresce in modo simile
/// (l'extra di pendenza al target resta costante, non si moltiplica).
double _expExponent(double mult) => 1 + (_expK - 1) / (mult <= 0 ? 1 : mult);
const double _levelK = 0.7;        // pendenza del moltiplicatore di livello (m = 1 + _levelK*livello)
// ---- Costanti astinenza ----
const double _absFloor = 0.3;   // reward minimo di mantenimento
const double _absPeak = 3.0;    // reward massimo al picco della campana

/// Punti di un number: curva su p = v/target (normalizzata sul PROPRIO target).
/// - a target (p>=1) vale `mult` (comparabile a una checklist, qualunque target);
/// - sotto target: lineare (m*p) oppure polarizzata (m*p^k, k=1+alpha*level)
///   per l'esponenziale -> salendo di livello i valori bassi rendono sempre meno
///   e il grosso del reward si concentra vicino al target;
/// - sopra target: la curva continua libera; l'eccedenza pero' non va nella
///   base del giorno ma nel bonus (vedi [daySurplusFraction]), dove la
///   ruggine se la mangia e il tetto del bonus la limita.
/// Punti di un number al progresso [p] (0..1) a un dato [level]. Usata per
/// disegnare la curva di crescita nel dettaglio (si ferma a target, p<=1).
double numberCurvePoint(Task t, double p, int level) {
  final mult = 1 + _levelK * level;
  final k = t.reward == RewardCurve.exponential ? _expExponent(mult) : 1.0;
  final pc = p < 0 ? 0.0 : (p > 1 ? 1.0 : p);
  return _numBase * mult * math.pow(pc, k).toDouble();
}

double _numberPoints(double v, double target, double mult, RewardCurve curve) {
  if (target <= 0) return 0.0;
  final p = v / target;
  // L'esponenziale premia le ultime unita': per le task che pesano di piu' a
  // ogni ripetizione (la settima sessione di studio costa piu' della prima).
  // Salendo di livello il valore cresce ma l'esponente si ammorbidisce
  // ([_expExponent]): p^2 a livello 0, p^1.5 quando il valore e' doppio.
  final factor = curve == RewardCurve.exponential
      ? math.pow(p, _expExponent(mult)).toDouble()
      : p;
  return _numBase * mult * factor;
}

/// Campana dell'astinenza: cresce nella fase critica (picco a n=tau), poi cala.
double _bell(int n, int tau, double mult) {
  final x = tau <= 0 ? 0.0 : n / tau;
  return mult * (_absFloor + _absPeak * x * math.exp(1 - x));
}

/// Margine richiesto per il level up anticipato, oltre ai giorni in salute.
enum EarlyMargin {
  /// Nessun margine misurabile (mantenimento, nessuna finestra): bastano i giorni.
  none,

  /// Number: almeno +50% sul target.
  overTarget,

  /// A orario: entro il primo 30% della finestra.
  window,

  /// Number a orario: l'uno o l'altro.
  overOrWindow,
}

/// Cosa suggeriscono i segnali recenti per il prossimo upgrade.
enum UpgradeHint {
  /// Superi spesso il target: alzalo.
  raiseTarget,

  /// Sei tempestivo rispetto al trigger: restringi la finestra.
  narrowWindow,

  /// Sei regolare: aggiungi o irrigidisci un requisito.
  harderCriteria,
}

/// Memo della ruggine foldata, per istanza di [AppData] (immutabile: una
/// modifica crea un'istanza nuova, quindi il memo non invecchia mai).
final _rustMemo = Expando<Map<(Task, String), double>>('rustMemo');

/// Motivo per cui il filtro "Disponibili" della Home non mostra nulla.
enum EmptyAvailable { allDone, later, hidden, closed }

extension SabusScoring on AppData {
  /// Giorno di PRESENZA: l'utente ha interagito (ha un log non vuoto, lo ha
  /// rivisto, o ha confermato la presenza). I giorni assenti sono neutri.
  bool wasPresent(DateTime day) {
    final k = Dates.key(day);
    // Pausa (spec 16): congelato anche se l'app e' stata aperta.
    if (pausedOn(k)) return false;
    if (presentDays.contains(k)) return true;
    final l = log[k];
    if (l != null && l.isNotEmpty) return true;
    return reviewed.contains(k);
  }

  /// Il giorno [dayKey] cade in una pausa dell'app (docs/obiettivi.md, 16)?
  bool pausedOn(String dayKey) {
    for (final p in pauses) {
      if (p.contains(dayKey)) return true;
    }
    return false;
  }

  // Soglie del ciclo di vita
  static const int weeksToUpgrade = 2; // ~2 settimane del ritmo della task
  static const int upgradeFloor = 4; // minimo occorrenze per un upgrade (anche anticipato)
  // Level up anticipato: [upgradeFloor] occorrenze di fila al 100% di salute
  // PIU' un segnale di margine dove si puo' misurare.
  static const double earlyOverTarget = 1.5; // number: almeno +50% sul target
  static const double earlyWindowShare = 0.3; // a orario: entro il primo 30% della finestra
  // Ruggine che sblocca la review (salute al 40%): da pulita e senza una serie
  // alle spalle ([rustShield]) sono 3 mancate di fila (0,30 -> 0,51 -> 0,66)
  // oppure 7 giorni alternando no e si', perche' una riuscita isolata ripara
  // poco ([rustRepairFirst]).
  static const double reviewRust = 0.6;

  /// [reviewRust] come la vede l'utente: salute in percento.
  static int get reviewHealthPct => ((1 - reviewRust) * 100).round();
  static const double overshootCapK = 0.3; // tetto dell'overshoot medio misurato
  // Soglie dei segnali che mettono in evidenza "Sali ora" (tarabili).
  static const double hintOvershoot = 0.15; // superamento medio del target >= 15%
  static const double hintPromptness = 0.7; // completata presto dopo il trigger
  static const double hintConsistency = 0.9; // regolarita' >= 90%
  static const double absEndK = 3.0; // fine astinenza a ~absEndK * tau
  // Ruggine (trascuramento): tarabili.
  static const double rustGrowK = 0.3; // crescita asintotica per occorrenza mancata
  // Mantenimento: ogni requisito violato pesa 1, piu' [rustClauseAgeK] per
  // ogni livello di anzianita' (i requisiti piu' vecchi pesano di piu'),
  // fino a [rustClauseAgeCap] livelli. I pesi si sommano.
  static const double rustClauseAgeK = 0.5;
  static const int rustClauseAgeCap = 4;
  // La serie protegge: una mancata dopo una serie lunga pesa meno. Il peso
  // (requisiti compresi) si dimezza a [rustShieldHalfDays] giorni oltre i
  // primi [rustShieldFrom], e non scende sotto [rustShieldFloor].
  static const int rustShieldFrom = 3; // come il bonus: sotto le 3 di fila non e' una serie
  static const double rustShieldHalfDays = 7;
  static const double rustShieldFloor = 0.25; // una mancata si vede sempre
  // Riparazione: ogni riuscita toglie qualcosa. La prima dopo una mancata toglie
  // poco, cosi' completamenti sparsi non ripuliscono; dalla seconda di fila il
  // passo e' pieno. Due di fila tolgono 0,3.
  static const double rustRepairFirst = 0.1;
  static const double rustRepairK = 0.2;
  static const int rustWindowDays = 60; // finestra di fold dello storico
  static const double rustWeightK = 1.0; // peso extra max di una task arrugginita (1 + K)
  static const double rustBonusSpan = 1.5; // somma dei pesi che azzera il bonus
  static const double rustFreeHealth = 0.8; // sopra questa salute la ruggine non pesa sul bonus
  static const double rustPolarization = 1.0; // p: 1 = peso lineare; sopra 1 la ruggine leggera pesa meno
  static const double repairOverK = 0.5; // derust extra a 2x il target
  static const double repairPromptK = 0.5; // derust extra se fatta subito dopo il trigger
  static const double repairBoostCap = 0.5; // tetto dell'accelerazione (+50%)

  // Settimanale + mantenimento

  bool isWeekly(Task t) => t.period == DomainPeriod.weekly;

  bool weekHasScheduled(Task t, DateTime monday) {
    for (var i = 0; i < 7; i++) {
      final d = Dates.addDays(monday, i);
      if (t.configOn(d).activeOn(d)) return true;
    }
    return false;
  }

  /// La settimana [monday] e' riuscita: la task ha contato in almeno un giorno
  /// previsto (fino a [upTo] incluso, per non valutare il futuro).
  bool weekCounted(Task t, DateTime monday, {DateTime? upTo}) {
    final limit = upTo ?? Dates.addDays(monday, 6);
    for (var i = 0; i < 7; i++) {
      final d = Dates.addDays(monday, i);
      if (d.isAfter(limit)) break;
      if (t.configOn(d).activeOn(d) && taskCounts(t, d)) return true;
    }
    return false;
  }

  /// Occorrenze previste a settimana (frequenza della task).
  int weeklyOccurrences(Task t) {
    if (isWeekly(t)) return 1;
    return t.days.isEmpty ? 7 : t.days.length;
  }

  /// Punti effettivi di una task in un giorno (solo l'occorrenza, niente eco).
  /// Le number contano al massimo il target: l'eccedenza va nel bonus
  /// ([taskDaySurplus]), cosi' la base del giorno non supera mai il 100%.
  double taskDayEarned(Task t, DateTime day) {
    final pts = taskDayBase(t, day);
    return pts <= 0 ? 0 : pts * rustWeightOn(t, day) * alignmentOn(t);
  }

  /// [taskDayEarned] prima dei pesi di ruggine e allineamento. [as] = la task
  /// con requisiti e livello di allora, per ricostruire un giorno passato.
  double taskDayBase(Task t, DateTime day, {Task? as}) {
    if (!appliesOn(t, day)) return 0;
    final c = as ?? t;
    if (isWeekly(c) && !taskCounts(t, day)) return 0;
    final pts = taskPoints(c, day);
    return c.kind == TaskKind.measure
        ? math.min(pts, _numBase * sabusMult(c))
        : pts;
  }

  /// Eccedenza di una number sopra il target (punti, pesati dalla ruggine).
  /// Non entra nella base: alimenta il bonus del giorno.
  double taskDaySurplus(Task t, DateTime day) {
    if (t.kind != TaskKind.measure) return 0;
    if (!appliesOn(t, day)) return 0;
    if (isWeekly(t) && !taskCounts(t, day)) return 0;
    final over = taskPoints(t, day) - _numBase * sabusMult(t);
    return over <= 0 ? 0 : over * rustWeightOn(t, day) * alignmentOn(t);
  }

  /// Eccedenza delle number del giorno come frazione dei punti previsti, al
  /// netto del tetto per task ([taskBonusCap]).
  double daySurplusFraction(DateTime day) =>
      _bonusParts(day).fold(0.0, (sum, p) => sum + p.surplus);

  /// Punti attesi di una task in un giorno (denominatore della percentuale).
  /// Usa [scheduledOn] (non [appliesOn]): le codipendenti contano nel
  /// denominatore anche prima che il trigger sia fatto.
  double taskDayExpected(Task t, DateTime day) {
    if (!scheduledOn(t, day)) return 0;
    if (isWeekly(t) && !taskCounts(t, day)) return 0;
    return expectedAtTarget(t) * rustWeightOn(t, day) * alignmentOn(t);
  }

  /// Bonus di allineamento: una task che contribuisce ad almeno un obiettivo
  /// attivo pesa un po' di piu' nei PROPRI punti, come la ruggine (nella base
  /// del giorno, non nel bonus costanza). Si applica una volta sola anche se
  /// la task contribuisce a piu' obiettivi.
  static const double alignmentK = 1.1;

  double alignmentOn(Task t) {
    for (final g in goals) {
      if (g.active && goalHasHabit(g, t)) return alignmentK;
    }
    return 1;
  }

  /// [t] contribuisce a [g]: e' collegata lei o una sua variante.
  bool goalHasHabit(Goal g, Task t) {
    if (g.taskIds.contains(t.id)) return true;
    final root = variantRootId(t);
    return g.taskIds.any((id) {
      final x = taskById(id);
      return x != null && variantRootId(x) == root;
    });
  }

  /// Peso della ruggine sulla task: 1 = sana, fino a 1 + [rustWeightK] (2x)
  /// quando e' al massimo. Vale sia nei punti attesi sia in quelli fatti:
  /// saltarla costa di piu', farla rende di piu' (prende priorita' da sola).
  /// Oggi usa la ruggine viva; un giorno passato quella COM'ERA a fine di
  /// quel giorno (non quella di oggi: la storia non si riscrive).
  double rustWeightOn(Task t, DateTime day) {
    final r = Dates.key(day) == Dates.key(Dates.today())
        ? derivedRust(t)
        : foldRustUpTo(t, day);
    return 1 + rustWeightK * r.clamp(0.0, 1.0);
  }

  /// Statistiche recenti (finestra) per modulare la soglia:
  /// - successRate: regolarita' (occorrenze riuscite / previste), in [0,1]
  /// - overshoot: superamento medio del target per i number, gia' cappato [0, overshootCapK]
  ({double successRate, double overshoot, int scheduled}) recentStats(Task t,
      {int window = 14}) {
    final ref = Dates.dayOf(DateTime.now());
    // La consistenza conta solo DALL'ultimo reset (upgrade/reconfig/Mantieni):
    // dopo un upgrade la task ha nuovi requisiti, la storia vecchia non vale.
    final floor = t.streakSince ?? t.createdOn;
    var day = Dates.addDays(ref, -1);
    var scheduled = 0, counted = 0;
    var overSum = 0.0;
    var overN = 0;
    for (var i = 0; i < 400 && scheduled < window; i++) {
      if (floor != null && day.isBefore(Dates.dayOf(floor))) break;
      if (scheduledOn(t, day)) {
        scheduled++;
        if (taskCounts(t, day)) {
          counted++;
          final c = t.configOn(day);
          if (c.kind == TaskKind.measure && c.target > 0) {
            final v = valueOf(t, day);
            overSum += (v / c.target - 1).clamp(0.0, overshootCapK);
            overN++;
          }
        }
      }
      day = Dates.addDays(day, -1);
    }
    return (
      successRate: scheduled == 0 ? 0.0 : counted / scheduled,
      overshoot: overN == 0 ? 0.0 : overSum / overN,
      scheduled: scheduled,
    );
  }

  /// Tempestività recente: quanto in fretta, dall'apertura della finestra del
  /// trigger, la codipendente viene completata. In [0,1], curva SATURA (reagire
  /// subito vale quasi il massimo; non è una gara al secondo). Conta solo dove
  /// c'è una finestra vera, cioè le codipendenti; 0 altrove o senza dati.
  double recentPromptness(Task t, {int window = 14}) {
    if (!t.isCodependent) return 0.0;
    final floor = t.streakSince ?? t.createdOn;
    var day = Dates.addDays(Dates.dayOf(DateTime.now()), -1);
    var n = 0;
    var sum = 0.0;
    for (var i = 0; i < 400 && n < window; i++) {
      if (floor != null && day.isBefore(Dates.dayOf(floor))) break;
      if (appliesOn(t, day) && taskCounts(t, day)) {
        final s = promptnessOn(t, day);
        if (s != null) {
          sum += s;
          n++;
        }
      }
      day = Dates.addDays(day, -1);
    }
    return n == 0 ? 0.0 : sum / n;
  }

  /// Tempestivita' di una codipendente in [day], in [0,1]; null se non c'e'
  /// il dato (non codipendente, o orari mancanti). Satura vicino al trigger
  /// (f piccolo -> ~1), cala dopo. Monotona.
  double? promptnessOn(Task t, DateTime day) {
    if (!t.isCodependent) return null;
    final trig = triggerOn(t, day);
    final done = doneMinute(t.id, day);
    final trigDone = trig != null ? doneMinute(trig.id, day) : null;
    if (done == null || trigDone == null) return null;
    final close = t.configOn(day).linkedCloseMin(trigDone) ?? dayEndMin;
    final len = close - trigDone;
    if (len <= 0) return null;
    final f = ((done - trigDone) / len).clamp(0.0, 1.0);
    return 1 - f * f;
  }

  /// Soglia BASE (senza sconti), per famiglia.
  /// Soglia BASE derivata dalla FREQUENZA: occorrenze a settimana x weeksToUpgrade,
  /// con un pavimento. Cosi' una task a giorni alterni non richiede un mese.
  int upgradeBase(Task t) {
    final perWeek = weeklyOccurrences(t);
    final b = perWeek * weeksToUpgrade;
    return b < upgradeFloor ? upgradeFloor : b;
  }

  /// Soglia di successi per l'upgrade: la base, mostrata cosi' com'e'.
  /// Recovery post-downgrade: sotto il picco bastano [upgradeFloor] (stai
  /// riconquistando terreno gia' provato). I segnali (regolarita', overshoot,
  /// tempestivita') non abbassano piu' la soglia in silenzio: alimentano
  /// [upgradeHint] e il "Sali ora" anticipato.
  int upgradeThreshold(Task t) {
    if (t.level < t.peakLevel) return upgradeFloor;
    return upgradeBase(t);
  }

  /// Salute minima di una compagna perche' la principale possa salire ancora.
  static const double companionMinHealth = rustFreeHealth;

  /// Compagne ancora legate a [t] (nate nei suoi level up, non archiviate).
  List<Task> companionsOf(Task t) => tasks
      .where((x) => x.companionOf == t.id && !x.archived)
      .toList(growable: false);

  /// Compagne che bloccano il prossimo upgrade di [t]: salute sotto
  /// [companionMinHealth]. Vuoto = nessun blocco.
  List<Task> upgradeBlockedBy(Task t) => companionsOf(t)
      .where((x) => taskHealth(x) < companionMinHealth)
      .toList(growable: false);

  /// La task non aspetta piu' upgrade: consolidata, pack a fine progressione,
  /// o un tipo che non sale mai (rilevazione, evento, occasione).
  /// L'astinenza non ha livelli ma ha un traguardo (la conclusione): false.
  bool upgradesFinished(Task t) {
    if (t.kind == TaskKind.abstinence) return false;
    if (t.locked || t.isRecord || t.boost == TaskBoost.occasionSignal) {
      return true;
    }
    if (!t.isPackTask) return false;
    final seed = packSeed(t.packId!, t.packSeedKey);
    return seed == null || t.level >= seed.upgrades.length;
  }

  /// La task puo' salire di livello (tipo, stato, passo di pack disponibile,
  /// compagne in salute)?
  bool _upgradeEligible(Task t) {
    if (t.kind == TaskKind.abstinence || t.archived) return false;
    if (upgradesFinished(t)) return false;
    return upgradeBlockedBy(t).isEmpty;
  }

  /// Level up anticipato: la task e' gia' consolidata prima della soglia
  /// piena. Servono [upgradeFloor] occorrenze di fila al 100% di salute E, dove
  /// si puo' misurare, un margine in ognuna (+50% sul target per le number,
  /// primo 30% della finestra per le task a orario). Senza un margine
  /// misurabile (mantenimento, codipendenti senza limite) bastano i giorni.
  bool earlyUpgradeAvailable(Task t) =>
      _upgradeEligible(t) &&
      !upgradeReady(t) &&
      earlyUpgradeProgress(t).met;

  /// Tipo di margine richiesto per il level up anticipato di [t].
  EarlyMargin earlyMarginOf(Task t) {
    final over = t.kind == TaskKind.measure && t.target > 0;
    final window = (t.kind == TaskKind.complete || t.kind == TaskKind.measure) &&
        _hasWindow(t);
    if (over && window) return EarlyMargin.overOrWindow;
    if (over) return EarlyMargin.overTarget;
    if (window) return EarlyMargin.window;
    return EarlyMargin.none;
  }

  /// La task ha una finestra oraria vera? Codipendente: solo con un limite.
  /// Fissa: sempre (orario di inizio e fine).
  bool _hasWindow(Task t) {
    if (t.isCodependent) return t.hasLinkedLimit;
    return t.endMin > t.startMin;
  }

  /// Completata entro il primo [earlyWindowShare] della finestra di [day]?
  /// null se manca l'orario di completamento.
  bool? earlyInWindowOn(Task t, DateTime day) {
    final c = t.configOn(day);
    final done = doneMinute(t.id, day);
    if (done == null) return null;
    int open, len;
    if (t.isCodependent) {
      final trig = triggerOn(t, day);
      final td = trig == null ? null : doneMinute(trig.id, day);
      final close = td == null ? null : c.linkedCloseMin(td);
      if (td == null || close == null) return null;
      open = td;
      len = close - td;
    } else {
      open = c.startMin;
      len = c.endMin - c.startMin;
    }
    if (len <= 0 || done < open) return null;
    return done - open <= len * earlyWindowShare;
  }

  /// L'occorrenza di [day] ha il margine richiesto?
  bool earlyMarginOn(Task t, DateTime day) {
    final m = earlyMarginOf(t);
    if (m == EarlyMargin.none) return true;
    final c = t.configOn(day);
    final over = c.kind == TaskKind.measure &&
        c.target > 0 &&
        valueOf(t, day) >= c.target * earlyOverTarget;
    if (m == EarlyMargin.overTarget) return over;
    final early = earlyInWindowOn(t, day) ?? false;
    if (m == EarlyMargin.window) return early;
    return over || early;
  }

  /// Salute della task a fine [day] (oggi: quella viva).
  double healthOn(Task t, DateTime day) =>
      1 - (Dates.key(day) == Dates.key(Dates.today())
          ? derivedRust(t)
          : foldRustUpTo(t, day));

  /// Ultime occorrenze riuscite di fila (dalla piu' recente), dall'ultimo
  /// level up in poi. Oggi entra solo se gia' riuscito; i giorni assenti non
  /// spezzano. Solo per le task giornaliere.
  List<DateTime> recentSuccessRun(Task t, {int max = upgradeFloor}) {
    final out = <DateTime>[];
    if (isWeekly(t)) return out;
    final floor = t.streakSince ?? t.createdOn;
    var day = Dates.today();
    for (var i = 0; i < 400 && out.length < max; i++) {
      if (floor != null && day.isBefore(Dates.dayOf(floor))) break;
      if (wasPresent(day) && inScopeOn(t, day) && scheduledOn(t, day)) {
        if (taskCounts(t, day)) {
          out.add(day);
        } else if (i != 0) {
          break;
        }
      }
      day = Dates.addDays(day, -1);
    }
    return out;
  }

  /// Avanzamento verso il level up anticipato: occorrenze di fila, dalla piu'
  /// recente, al 100% di salute e col margine richiesto.
  ({int days, int need, EarlyMargin margin, bool met}) earlyUpgradeProgress(
      Task t) {
    final margin = earlyMarginOf(t);
    var n = 0;
    // Utile solo se anticipa davvero: la soglia piena dev'essere piu' lunga.
    if (upgradeThreshold(t) > upgradeFloor) {
      for (final d in recentSuccessRun(t)) {
        if (healthOn(t, d) < 0.995 || !earlyMarginOn(t, d)) break;
        n++;
      }
    }
    return (
      days: n,
      need: upgradeFloor,
      margin: margin,
      met: n >= upgradeFloor,
    );
  }

  /// Target proposto al level up quando superi il target con regolarita':
  /// il valore piu' basso tra le ultime occorrenze riuscite, se sono tutte
  /// almeno a +50%. Cosi' il nuovo target parte da quanto fai davvero, non
  /// da +1. null = nessuna proposta (resta la regola standard).
  double? suggestedTarget(Task t) {
    if (t.kind != TaskKind.measure || t.target <= 0) return null;
    final run = recentSuccessRun(t);
    if (run.length < upgradeFloor) return null;
    var low = double.infinity;
    for (final d in run) {
      final c = t.configOn(d);
      final v = valueOf(t, d);
      if (c.target <= 0 || v < c.target * earlyOverTarget) return null;
      if (v < low) low = v;
    }
    if (t.target % 1 == 0) low = low.floorToDouble();
    return low > t.target ? low : null;
  }

  /// Cosa suggeriscono i segnali recenti per il prossimo upgrade (null =
  /// nessun segnale forte). Priorita': target, poi finestra, poi requisiti.
  UpgradeHint? upgradeHint(Task t) {
    if (!_upgradeEligible(t)) return null;
    final st = recentStats(t);
    if (t.kind == TaskKind.measure && st.overshoot >= hintOvershoot) {
      return UpgradeHint.raiseTarget;
    }
    if (recentPromptness(t) >= hintPromptness) return UpgradeHint.narrowWindow;
    final minRun = math.max(upgradeFloor + 2, (upgradeBase(t) / 2).ceil());
    if (st.successRate >= hintConsistency && st.scheduled >= minRun) {
      return UpgradeHint.harderCriteria;
    }
    return null;
  }

  /// Il "Sali ora" va messo in evidenza (segnale forte) o resta discreto?
  bool upgradeSuggested(Task t) => earlyUpgradeAvailable(t);

  /// Si puo' salire di livello adesso (soglia piena o anticipato)?
  bool levelUpOpen(Task t) => upgradeReady(t) || earlyUpgradeAvailable(t);

  /// Successi che mancano all'upgrade (0 se gia' pronta).
  int upgradeRemaining(Task t) {
    final r = upgradeThreshold(t) - derivedStreak(t);
    return r < 0 ? 0 : r;
  }

  /// Avanzamento [0,1] verso il prossimo upgrade: stessa soglia della Home
  /// ([upgradeThreshold]). Astinenza: verso la conclusione (absEndK * tau).
  /// Archiviata: piena. null = nessun livello da raggiungere
  /// ([upgradesFinished]): niente barra, al suo posto si mostra la streak.
  double? upgradeProgress(Task t) {
    if (upgradesFinished(t)) return null;
    if (t.archived) return 1.0;
    final s = derivedStreak(t);
    final goal = t.kind == TaskKind.abstinence
        ? (absEndK * t.tau).round()
        : upgradeThreshold(t);
    if (goal <= 0) return 1.0;
    return (s / goal).clamp(0.0, 1.0);
  }

  /// Giorni consecutivi chiusi al 100% (stessa % dell'anello: dayPercentSabus).
  /// I giorni senza dati (liberi o assenti) non spezzano la serie. Oggi conta
  /// solo se gia' vinto: un oggi in corso non spezza.
  int dayWinStreak() {
    final today = Dates.today();
    var n = 0;
    for (var i = 0; i < 400; i++) {
      final d = Dates.addDays(today, -i);
      final p = dayPercentSabus(d);
      if (p == null) continue;
      if (p >= 100) {
        n++;
      } else if (i != 0) {
        break;
      }
    }
    return n;
  }

  bool upgradeReady(Task t) =>
      _upgradeEligible(t) && derivedStreak(t) >= upgradeThreshold(t);

  /// Il prossimo passo di upgrade pre-scriptato (null se non e' un pack o e'
  /// a fine progressione).
  PackUpgrade? packNextUpgrade(Task t) {
    if (!t.isPackTask) return null;
    final seed = packSeed(t.packId!, t.packSeedKey);
    if (seed == null || t.level >= seed.upgrades.length) return null;
    return seed.upgrades[t.level];
  }

  /// La finestra di OGGI e' gia' passata senza che la task sia stata completata?
  /// Vale solo per complete/measure (gli altri tipi falliscono con regole loro).
  /// Codipendente: passata solo se il trigger e' stato fatto e il tempo e'
  /// scaduto; con una scadenza fissa, anche se a quell'ora il trigger non era
  /// ancora fatto. Timeframe fisso: ora oltre l'orario di fine.
  bool windowPassedToday(Task t, [int depth = 0]) {
    if (t.kind != TaskKind.complete && t.kind != TaskKind.measure) return false;
    final today = Dates.today();
    if (!scheduledOn(t, today)) return false;
    if (taskCounts(t, today)) return false;
    if (t.isCodependent) {
      final tt = triggerOn(t, today);
      if (doneMinute(tt?.id ?? t.triggerId!, today) != null &&
          (tt == null || taskCounts(tt, today))) {
        return !windowNow(t).open;
      }
      // Scadenza fissa superata: anche facendo il trigger adesso la finestra
      // sarebbe gia' chiusa.
      if (tt != null && t.windowEndMin > 0) {
        final now = DateTime.now();
        if (now.hour * 60 + now.minute >= t.windowEndMin) return true;
      }
      // Trigger non fatto (o annullato): la finestra non si aprira' piu' quando
      // e' passata la finestra del trigger stesso (se ne ha una). Altrimenti si
      // chiude a fine giornata e la mancata entra col fold di domani.
      return tt != null && depth < 8 && windowPassedToday(tt, depth + 1);
    }
    final now = DateTime.now();
    return now.hour * 60 + now.minute >= t.endMin;
  }

  /// La task prevede la review? Quelle di pack non si riconfigurano
  /// liberamente (sono immutabili); l'astinenza ha la sua curva.
  bool reviewable(Task t) =>
      !t.isPackTask && t.kind != TaskKind.abstinence && !t.archived;

  /// Review sbloccata: la ruggine ha raggiunto [reviewRust]. Usa la ruggine
  /// viva, quindi scatta appena la finestra di oggi passa a vuoto.
  bool reconfigReady(Task t) =>
      reviewable(t) && derivedRust(t) >= reviewRust;

  /// Giorno da cui la ruggine riparte dopo una review fatta oggi. Se oggi e'
  /// gia' fallito riparte da domani: quella mancata fa parte di cio' che la
  /// review ha appena ripulito, non deve ricomparire.
  DateTime cleanRustFrom(Task t) {
    final today = Dates.today();
    final failed = windowPassedToday(t) ||
        (t.kind == TaskKind.maintenance && _rustOutcome(t, today) == false);
    return failed ? Dates.addDays(today, 1) : today;
  }

  /// C'e' un'azione di evoluzione pendente (archivia/riconfigura/upgrade)?
  /// Usata per NON bloccare la card quando esce dalla finestra: review e
  /// upgrade restano eseguibili a prescindere dal timeframe.
  bool evolvePending(Task t) =>
      archiveSuggested(t) || reconfigReady(t) || levelUpOpen(t);
  /// Task da mostrare in Home oggi: previste oggi, ma le settimanali gia'
  /// completate questa settimana spariscono dal pool disponibili.
  /// La task e' dentro la sua finestra oraria in questo momento?
  bool inWindowNow(Task t) {
    // Codipendenza: la finestra non e' l'orario fisso ma quella del trigger.
    if (t.isCodependent) return windowNow(t).open;
    final now = DateTime.now();
    final nowM = now.hour * 60 + now.minute;
    return nowM >= t.startMin && nowM < t.endMin;
  }

  /// Task di oggi secondo il filtro della Home.
  List<Task> tasksForFilter(HomeFilter f) {
    final today = Dates.today();
    final hiddenSet =
        hiddenDay == Dates.key(today) ? hidden.toSet() : const <String>{};
    bool weeklySatisfied(Task t) =>
        isWeekly(t) && weekCounted(t, Dates.mondayOf(today), upTo: today);
    bool isDone(Task t) => percentOf(t, today) >= 100;
    return tasksFor(today).where((t) {
      switch (f) {
        case HomeFilter.disponibili:
          // Una task "completa" resta disponibile se c'e' ancora qualcosa da
          // fare: un number puo' sforare il target per piu' punti, e una task
          // pronta all'upgrade si puo' far salire di livello da qui.
          // Un level up (anche anticipato) resta raggiungibile fuori orario:
          // la finestra blocca il check-in, non l'evoluzione.
          final levelUp = levelUpOpen(t);
          final keepDespiteDone = t.kind == TaskKind.measure || levelUp;
          return !hiddenSet.contains(t.id) &&
              !weeklySatisfied(t) &&
              (!isDone(t) || keepDespiteDone) &&
              (inWindowNow(t) || levelUp);
        case HomeFilter.tutte:
          return true;
      }
    }).toList(growable: false);
  }

  /// Perche' "Disponibili" e' vuota adesso, a partire dalle task di oggi non
  /// ancora fatte. [opensAt] = minuto della prossima apertura, solo per
  /// [EmptyAvailable.later].
  ({EmptyAvailable reason, int? opensAt}) emptyAvailableReason() {
    final today = Dates.today();
    final now = DateTime.now();
    final nowM = now.hour * 60 + now.minute;
    final pending = tasksFor(today).where((t) =>
        percentOf(t, today) < 100 &&
        !(isWeekly(t) && weekCounted(t, Dates.mondayOf(today), upTo: today)));
    if (pending.isEmpty) return (reason: EmptyAvailable.allDone, opensAt: null);
    int? next;
    for (final t in pending) {
      if (t.isCodependent || t.startMin <= nowM) continue;
      if (next == null || t.startMin < next) next = t.startMin;
    }
    if (next != null) return (reason: EmptyAvailable.later, opensAt: next);
    // La lista e' vuota: una task non fatta ma in orario e' per forza nascosta.
    if (pending.any(inWindowNow)) {
      return (reason: EmptyAvailable.hidden, opensAt: null);
    }
    return (reason: EmptyAvailable.closed, opensAt: null);
  }

  bool abstinenceConcluded(Task t) =>
      t.kind == TaskKind.abstinence &&
      !t.archived &&
      derivedStreak(t) >= (absEndK * t.tau).round();

  /// Proporre di archiviare l'astinenza? Mai finche' alimenta un obiettivo
  /// ancora aperto: li' la fine la decide il traguardo, non la fase critica.
  bool archiveSuggested(Task t) =>
      abstinenceConcluded(t) &&
      !goals.any((g) {
        final src = g.active && g.sourceTaskId != null
            ? taskById(g.sourceTaskId!)
            : null;
        return src != null && variantRootId(src) == variantRootId(t);
      });

  double sabusMult(Task t) => 1 + _levelK * t.level; // livello 0 = base

  /// Difficolta' mostrata (colore e badge). Per le task normali viene dal
  /// livello. L'astinenza non sale di livello: il colore segue la posizione
  /// sulla sua campana (quanto e' vicina al picco della fase critica), divisa
  /// in terzi: facile all'inizio e in coda, media in salita e in discesa,
  /// difficile intorno al picco (n ~ tau). I punti non cambiano.
  Difficulty difficultyOf(Task t) {
    if (t.kind != TaskKind.abstinence) return t.difficulty;
    return difficultyForBellShare(bellShare(derivedStreak(t), t.tau));
  }

  /// Posizione sulla campana dell'astinenza [0,1]: 0 al pavimento, 1 al picco.
  static double bellShare(int n, int tau) => bellShareAt(n.toDouble(), tau);

  /// Come [bellShare], anche fra un giorno e l'altro (per disegnare la curva).
  static double bellShareAt(double n, int tau) {
    final x = tau <= 0 ? 0.0 : n / tau;
    return x * math.exp(1 - x);
  }

  /// Terzi della campana: sotto 1/3 facile, sotto 2/3 media, poi difficile.
  static Difficulty difficultyForBellShare(double share) {
    if (share < 1 / 3) return Difficulty.easy;
    if (share < 2 / 3) return Difficulty.media;
    return Difficulty.hard;
  }

  /// La task esiste in [day]? Prima di createdOn non conta e non da' punti.
  bool existsOn(Task t, DateTime day) =>
      t.createdOn == null ||
      !Dates.dayOf(day).isBefore(Dates.dayOf(t.createdOn!));

  /// La task "si applica" (entra nel punteggio) in [day]?
  /// - Indipendente: nei suoi giorni (activeOn).
  /// - Codipendente (gate): solo nei giorni in cui il TRIGGER e' stato
  ///   completato, cioe' la finestra si e' aperta. Negli altri giorni e'
  ///   neutra: fuori da numeratore e denominatore, non spezza lo streak.
  bool appliesOn(Task t, DateTime day) {
    // Task boostate (docs/obiettivi.md, 9-10): rilevazioni ed eventi contano
    // solo quando li registri; il segnale d'occasione solo quando lo segni.
    if (t.isRecord) return existsOn(t, day) && valueOf(t, day) > 0;
    if (t.boost == TaskBoost.occasionSignal) return taskCounts(t, day);
    if (!t.configOn(day).activeOn(day)) return false;
    final trig = t.triggerId;
    if (trig == null) return true;
    final tt = triggerOn(t, day);
    if (tt == null) return true; // trigger cancellato: non bloccare la task
    return existsOn(tt, day) && taskCounts(tt, day);
  }

  /// Come [appliesOn] ma SENZA richiedere che il trigger sia gia' fatto: la
  /// task e' comunque "in programma" quel giorno. Serve al DENOMINATORE della
  /// percentuale: una codipendente non e' un dovere nuovo che spunta quando
  /// checki il trigger, c'era gia' da inizio giornata, quindi deve contare
  /// fin dall'inizio (checkare il trigger fa salire la %, non scendere).
  bool scheduledOn(Task t, DateTime day, [int depth = 0]) {
    // Boostate: mai "in programma" prima che accadano (fuori dal denominatore
    // finche' non le registri). Un mese senza uscite non pesa sulla %.
    if (t.isRecord ||
        t.boost == TaskBoost.occasionSignal ||
        t.boost == TaskBoost.occasion) {
      return appliesOn(t, day);
    }
    if (!t.configOn(day).activeOn(day)) return false;
    final trig = t.triggerId;
    if (trig == null) return true;
    final tt = triggerOn(t, day);
    if (tt == null) return true;
    // Trigger archiviato: la finestra non puo' piu' aprirsi, la codipendente
    // resta neutra (non deve arrugginire per una cosa impossibile).
    if (tt.archived) return false;
    // Il trigger e' previsto quel giorno (non serve fatto): esiste ed e' a
    // sua volta in programma (nei suoi giorni; se e' un'occasione, solo
    // quando accade). Guardia di profondita' contro catene cicliche.
    if (!existsOn(tt, day)) return false;
    return depth >= 8 ? true : scheduledOn(tt, day, depth + 1);
  }

  /// Il trigger di [t] che vale in [day]: di norma quello scelto; se quel
  /// giorno era coperto da un'altra variante (vedi [AppStats.tasksInScope]) e
  /// non era gia' stato fatto, la variante che ne ha preso il posto. Senza,
  /// la codipendente resterebbe bloccata da una task che non si vede.
  Task? triggerOn(Task t, DateTime day) {
    final id = t.triggerId;
    final tt = id == null ? null : taskById(id);
    if (tt == null) return null;
    final group = variantGroupOf(tt);
    if (group.length < 2 || taskCounts(tt, day)) return tt;
    final scope = {for (final x in tasksInScopeOn(day)) x.id};
    if (scope.contains(tt.id)) return tt;
    for (final x in group) {
      if (!x.archived && scope.contains(x.id)) return x;
    }
    return tt;
  }

  /// Stato della finestra di codipendenza ADESSO (solo per oggi, uso live UI).
  /// Non codipendente -> sempre aperta. Trigger non ancora fatto oggi -> chiusa.
  /// Fatto -> aperta per windowMinutes dal minuto di completamento, o fino alla
  /// scadenza fissa (windowEndMin).
  ({bool open, int? closesAt}) windowNow(Task t) {
    final trig = t.triggerId;
    if (trig == null) return (open: true, closesAt: null);
    final today = Dates.today();
    final tt = triggerOn(t, today);
    if (tt == null) return (open: true, closesAt: null);
    final m = doneMinute(tt.id, today);
    // L'orario del primo check resta anche dopo un uncheck (la finestra non si
    // allunga con uncheck/recheck): serve che il trigger sia fatto ADESSO.
    if (m == null || !taskCounts(tt, today)) {
      return (open: false, closesAt: null);
    }
    // Nessun limite: aperta fino a fine giornata (nessuna scadenza mostrata).
    final close = t.linkedCloseMin(m);
    if (close == null) return (open: true, closesAt: null);
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    // La scadenza fissa e' un orario di fine come gli altri: a quell'ora la
    // finestra e' gia' chiusa.
    final open = t.windowEndMin > 0 ? nowMin < close : nowMin <= close;
    return (open: open, closesAt: close);
  }

  /// Il giorno "conta" (streak): complete = fatto; measure = raggiunta la soglia.
  /// Ogni giorno si valuta con la configurazione valida ALLORA
  /// ([Task.configOn]): un upgrade del target non rende "mancati" i giorni
  /// gia' riusciti col target vecchio. Il giorno stesso dell'upgrade conta
  /// se riesce con l'una o con l'altra configurazione.
  bool taskCounts(Task t, DateTime day) {
    if (!existsOn(t, day)) return false;
    final v = valueOf(t, day);
    if (_countsWith(t.configOn(day), v)) return true;
    final prev = t.replacedOn(day);
    return prev != null && _countsWith(prev, v);
  }

  bool _countsWith(Task c, double v) {
    if (c.isRecord) return v > 0;
    if (c.kind == TaskKind.complete) return v > 0;
    if (c.kind == TaskKind.maintenance) return v == 0; // intatta
    if (c.kind == TaskKind.abstinence) return v == 0; // pulita
    return v >= c.target; // measure
  }

  /// Punti attesi completando al target (denominatore della percentuale).
  double expectedAtTarget(Task t) {
    final m = sabusMult(t);
    if (t.isRecord) return m;
    if (t.kind == TaskKind.complete) return m;
    if (t.kind == TaskKind.maintenance) return m;
    if (t.kind == TaskKind.abstinence) return _bell(derivedStreak(t), t.tau, m);
    return _numBase * m; // number a target: buffato rispetto alla checklist
  }

  /// Punti effettivi del giorno. Sotto target crescono con la curva scelta;
  /// oltre, un extra che satura verso +30% (sbloccato a giornata completa).
  double taskPoints(Task t, DateTime day) {
    if (!existsOn(t, day)) return 0.0;
    final m = sabusMult(t);
    final v = valueOf(t, day);
    // Rilevazione/evento: punti per averla fatta, non per il valore (spec 5).
    if (t.isRecord) return v > 0 ? m : 0.0;
    if (t.kind == TaskKind.complete) return v > 0 ? m : 0.0;
    if (t.kind == TaskKind.maintenance) return v == 0 ? m : 0.0;
    if (t.kind == TaskKind.abstinence) {
      return v == 0 ? _bell(derivedStreak(t, asOf: day), t.tau, m) : 0.0;
    }
    if (t.target <= 0) return 0.0;
    return _numberPoints(v, t.target, m, t.reward);
  }

  /// Streak reale: occorrenze consecutive "contate" dal log, da ieri all'indietro.
  int derivedStreak(Task t, {DateTime? asOf}) {
    var ref = Dates.dayOf(asOf ?? DateTime.now());
    // Task dormiente (fuori scope): lo streak e' congelato al giorno di uscita.
    if (t.dormantSince != null) {
      final dd = Dates.dayOf(t.dormantSince!);
      if (dd.isBefore(ref)) ref = dd;
    }
    final floor = t.streakSince;
    if (isWeekly(t)) {
      var monday = Dates.mondayOf(ref); // settimana corrente
      var weeks = 0;
      for (var i = 0; i < 200; i++) {
        if (floor != null && monday.isBefore(Dates.mondayOf(Dates.dayOf(floor)))) {
          break;
        }
        if (weekHasScheduled(t, monday)) {
          final up = i == 0 ? ref : Dates.addDays(monday, 6);
          if (weekCounted(t, monday, upTo: up)) {
            weeks++;
          } else if (i != 0) {
            break; // settimana passata non riuscita: spezza
          }
          // settimana corrente ancora aperta: in sospeso, non spezza
        }
        monday = Dates.addDays(monday, -7);
      }
      return weeks;
    }
    var day = ref; // parte da OGGI (aggiornamento in tempo reale col check)
    var streak = 0;
    for (var i = 0; i < 400; i++) {
      if (floor != null && day.isBefore(Dates.dayOf(floor))) break;
      // Giorno assente = freeze: neutro, non conta e non spezza (anche oggi:
      // lo streak resta fermo a ieri finche' non interagisci). La grazia
      // "oggi in sospeso" sotto vale per un giorno PRESENTE non ancora chiuso.
      if (!wasPresent(day)) {
        day = Dates.addDays(day, -1);
        continue;
      }
      if (inScopeOn(t, day) && scheduledOn(t, day)) {
        if (taskCounts(t, day)) {
          streak++;
        } else {
          // La grazia "oggi in sospeso" vale solo per complete/misura
          // (non ancora fatto). Per mantenimento/astinenza un oggi
          // compromesso e' un fallimento esplicito e spezza subito.
          final todayPending = i == 0 &&
              (t.kind == TaskKind.complete || t.kind == TaskKind.measure) &&
              !windowPassedToday(t);
          if (!todayPending) break;
        }
      }
      day = Dates.addDays(day, -1);
    }
    return streak;
  }

  /// Punti BASE del giorno: ogni task conta al massimo il suo target, quindi
  /// la base non supera il 100%. Il superamento delle number va nel bonus.
  double dayPoints(DateTime day) {
    var sum = 0.0;
    for (final t in tasksInScopeOn(day)) {
      sum += taskDayEarned(t, day);
    }
    // Task Tracking della domenica: [trackingShare] dei punti previsti.
    return sum + trackingPoints(day);
  }

  double expectedPointsFor(DateTime day) {
    var sum = 0.0;
    for (final t in tasksInScopeOn(day)) {
      sum += taskDayExpected(t, day);
    }
    return sum;
  }

  /// Bonus del giorno, in ordine:
  /// 1. ogni task porta costanza + eccedenza, al massimo [taskBonusCap];
  /// 2. [bonusCurve] porta la somma a un bonus fino a [bonusReserve];
  /// 3. la ruggine lo riduce ([bonusHealthOn]);
  /// 4. il risultato si ferma a [bonusCap].
  static const double bonusK = 0.005; // per giorno di streak e per livello
  static const double taskBonusCap = 0.4; // grezzo max di UNA task: da sola arriva al 30%, meta' di bonusCap
  static const double bonusCap = 0.6; // tetto del bonus effettivo, dopo la ruggine
  static const double bonusReserve = 0.8; // tetto prima della ruggine: il margine oltre bonusCap la assorbe
  static const double bonusKnee = 0.4; // fine del primo tratto (grezzo)
  static const double bonusSlope1 = 0.75; // primo tratto: 0.75*G -> 30% a 0.4
  static const double bonusSlope2 = bonusSlope1 / 2; // poi meta' pendenza

  /// Bonus prima della ruggine dato il grezzo [g]: lineare a tratti. Primo
  /// tratto 0.75*G fino a G = 0.4 (30%), poi pendenza dimezzata: 60% a
  /// G = 1.2 e [bonusReserve] a G = 1.73 (cinque task al loro tetto).
  static double bonusCurve(double g) {
    if (g <= 0) return 0;
    if (g <= bonusKnee) return bonusSlope1 * g;
    final v = bonusSlope1 * bonusKnee + bonusSlope2 * (g - bonusKnee);
    return math.min(v, bonusReserve);
  }

  /// Report testuale (debug) di come nasce il bonus del giorno:
  /// contributo per task + grezzo vs tetto vs applicato.
  String bonusReport(DateTime day) {
    final rows =
        <({String name, int streak, int level, double freq, double contrib})>[];
    var raw = 0.0;
    for (final t in tasksFor(day)) {
      final s = derivedStreak(t, asOf: day);
      final contrib = taskConsistencyOn(t, day, streak: s);
      if (contrib <= 0) continue;
      raw += contrib;
      rows.add((name: t.name, streak: s, level: t.level, freq: bonusFreq(t, day), contrib: contrib));
    }
    rows.sort((a, b) => b.contrib.compareTo(a.contrib));
    final surplus = daySurplusFraction(day);
    final all = raw + surplus;
    final beforeRust = bonusCurve(all);
    final buf = StringBuffer()
      ..writeln('Formula per task:')
      ..writeln('  per task: min(streak in giorni,30) x (LV+1) x $bonusK x (occorrenze/giorni attivi)')
      ..writeln('  streak in giorni = occorrenze x 7 / occorrenze a settimana')
      ..writeln('  tetto per task (eccedenza compresa): ${(taskBonusCap * 100).toStringAsFixed(0)}%')
      ..writeln('  totale: 0.75 x G fino a G=0.4, poi 0.375 al grado, max 80% (G=1.73); tetto 60% dopo la ruggine')
      ..writeln('')
      ..writeln('Grezzo costanza:   ${(raw * 100).toStringAsFixed(0)}%')
      ..writeln('Eccedenza number:  ${(surplus * 100).toStringAsFixed(0)}%')
      ..writeln('Prima della ruggine: ${(beforeRust * 100).toStringAsFixed(0)}%  (max ${(bonusReserve * 100).toStringAsFixed(0)}%)')
      ..writeln('Tetto finale:      ${(bonusCap * 100).toStringAsFixed(0)}%')
      ..writeln('Salute ambiente:   ${(bonusHealthOn(day) * 100).toStringAsFixed(0)}%  -> effettivo ${(dayBonusEffective(day) * 100).toStringAsFixed(0)}%')
      ..writeln('Task con bonus (streak>=3): ${rows.length}')
      ..writeln('');
    for (final r in rows) {
      buf.writeln('${r.name.padRight(16)}'
          'streak ${r.streak} · LV${r.level} · f${r.freq.toStringAsFixed(2)}  =  +${(r.contrib * 100).toStringAsFixed(1)}%');
    }
    if (rows.isEmpty) buf.writeln('(nessuna task con streak >= 3 oggi)');
    return buf.toString();
  }

  /// Quota del bonus che una task porta in OGNUNO dei suoi giorni attivi:
  /// occorrenze a settimana / giorni attivi. Giornaliera (su qualunque
  /// giorno) = 1, perche' porta bonus solo nei giorni in cui e' prevista;
  /// settimanale su N giorni = 1/N, perche' e' una sola occorrenza spalmata
  /// su N giorni. Cosi' il bonus di una settimana e' proporzionale alla
  /// frequenza (prima c'era un N/7 in piu': quadratico).
  double bonusFreq(Task t, DateTime day) {
    final c = t.configOn(day);
    final active = c.days.isEmpty ? 7 : c.days.length;
    final perWeek = c.period == DomainPeriod.weekly ? 1 : active;
    return perWeek / active;
  }

  /// Streak espresso in GIORNI di costanza: occorrenze x 7 / occorrenze a
  /// settimana. 10 occorrenze di una task a 5 giorni = 14 giorni; 3
  /// settimane riuscite di una settimanale = 21 giorni. Il tetto dei 30 si
  /// applica a questo, cosi' la stessa durata di costanza pesa uguale.
  double streakDays(Task t, DateTime day, int streak) {
    final c = t.configOn(day);
    final active = c.days.isEmpty ? 7 : c.days.length;
    final perWeek = c.period == DomainPeriod.weekly ? 1 : active;
    return streak * 7 / perWeek;
  }

  /// Contributo di [t] al grezzo della costanza in [day]: da 3 occorrenze
  /// di fila, min(streak in giorni, 30) x (LV+1) x K x quota per giorno.
  /// In una settimana una task porta bonus in proporzione a quante volte
  /// va fatta: una a 3 giorni ne porta 3/7 di una quotidiana, una
  /// settimanale 1/7 (a parita' di costanza nel tempo e di livello).
  /// Si ferma a [taskBonusCap]: il livello non ha un massimo, e senza tetto
  /// una sola task mantenuta a lungo porterebbe tutto il bonus.
  double taskConsistencyOn(Task t, DateTime day, {int? streak}) {
    final s = streak ?? derivedStreak(t, asOf: day);
    if (s < 3) return 0;
    final d = streakDays(t, day, s);
    final capped = d > 30 ? 30.0 : d;
    return math.min(
        capped * (t.level + 1) * bonusK * bonusFreq(t, day), taskBonusCap);
  }

  /// Contributo di ogni task al grezzo del bonus di [day]: la costanza e
  /// l'eccedenza delle number (frazione dei punti previsti). L'eccedenza
  /// riempie solo lo spazio che la costanza lascia sotto [taskBonusCap].
  List<({Task task, int streak, double consistency, double surplus})>
      _bonusParts(DateTime day) {
    final exp = expectedPointsFor(day);
    final planned = {for (final t in tasksFor(day)) t.id: t};
    final all = {...planned, for (final t in tasksInScopeOn(day)) t.id: t};
    return [
      for (final t in all.values) _bonusPart(t, day, exp, planned.containsKey(t.id)),
    ];
  }

  ({Task task, int streak, double consistency, double surplus}) _bonusPart(
      Task t, DateTime day, double exp, bool planned) {
    final s = derivedStreak(t, asOf: day);
    final cons = planned ? taskConsistencyOn(t, day, streak: s) : 0.0;
    final sur = exp > 0 ? taskDaySurplus(t, day) / exp : 0.0;
    return (
      task: t,
      streak: s,
      consistency: cons,
      surplus: math.min(sur, taskBonusCap - cons),
    );
  }

  /// Bonus del giorno prima della ruggine, fino a [bonusReserve].
  double _bonusBeforeRust(DateTime day) => bonusCurve(_bonusParts(day)
      .fold(0.0, (sum, p) => sum + p.consistency + p.surplus));

  /// Bonus PIENO del giorno: quello che avresti senza ruggine.
  double dayBonusFraction(DateTime day) =>
      math.min(_bonusBeforeRust(day), bonusCap);

  /// Grezzo della costanza: somma dei [taskConsistencyOn] delle task del
  /// giorno (scope di quel giorno).
  double dayConsistencyRaw(DateTime day) =>
      _bonusParts(day).fold(0.0, (sum, p) => sum + p.consistency);

  /// Bonus EFFETTIVO del giorno (frazione): il bonus prima della ruggine per
  /// la salute dell'ambiente, fino a [bonusCap]. Chi ha costanza oltre il
  /// tetto ha un margine che assorbe un po' di ruggine; [bonusReserve] lo
  /// limita, cosi' le task forti non coprono quelle lasciate andare.
  double dayBonusEffective(DateTime day) {
    final k = Dates.key(day);
    final sealed = ledgerBonus[k];
    if (sealed != null && k != Dates.key(Dates.today())) return sealed;
    return math.min(_bonusBeforeRust(day) * bonusHealthOn(day), bonusCap);
  }

  /// Distribuzione del bonus di [day] tra le task (grafico in Andamento):
  /// per ogni task che porta bonus, la sua costanza ([taskConsistencyOn]) e
  /// l'eccedenza oltre il target delle number (come frazione dei punti
  /// previsti, come in [daySurplusFraction]). [share] = quota del grezzo
  /// totale [0,1]: la curva e la ruggine agiscono sul totale, quindi il bonus
  /// effettivo si divide tra le task nella stessa proporzione. Ordinata dalla
  /// task che porta di piu' a quella che porta di meno.
  List<({Task task, int streak, double consistency, double surplus, double share})>
      bonusDistribution(DateTime day) {
    final rows = [
      for (final p in _bonusParts(day))
        if (p.consistency + p.surplus > 0) p,
    ];
    final total =
        rows.fold(0.0, (sum, p) => sum + p.consistency + p.surplus);
    rows.sort((a, b) =>
        (b.consistency + b.surplus).compareTo(a.consistency + a.surplus));
    return [
      for (final e in rows)
        (
          task: e.task,
          streak: e.streak,
          consistency: e.consistency,
          surplus: e.surplus,
          share: total > 0 ? (e.consistency + e.surplus) / total : 0.0,
        ),
    ];
  }

  /// Bonus perso per la ruggine (frazione): 0 se non ce n'e' o se il margine
  /// oltre [bonusCap] la assorbe tutta.
  double dayBonusPaused(DateTime day) => math.max(
      0, dayBonusFraction(day) - _bonusBeforeRust(day) * bonusHealthOn(day));

  /// Quota [0,1] del bonus guadagnato che la ruggine toglie. A parita' di
  /// ruggine non cambia quando il bonus cresce (solo il margine oltre
  /// [bonusCap] la riduce). Senza bonus e' la quota che toglierebbe.
  double dayRustLoss(DateTime day) {
    final full = dayBonusFraction(day);
    return full > 0 ? dayBonusPaused(day) / full : 1 - bonusHealthOn(day);
  }

  /// % del giorno da sigillare dati i punti base: base * (1 + bonus effettivo)
  /// / attesi. Unica formula, usata da anello, grafico, review e chiusura.
  int sealPct(DateTime day, double base) {
    final exp = expectedPointsFor(day);
    if (exp <= 0) return 0;
    return (base * (1 + dayBonusEffective(day)) / exp * 100).round();
  }

  double? _dayBase(DateTime day) {
    final key = Dates.key(day);
    if (key != Dates.key(Dates.today()) && !wasPresent(day)) return null;
    // Giorno sigillato (bonus incluso): niente ricalcolo degli attesi.
    final sealedBase = ledger[key];
    if (sealedBase != null && ledgerBonus.containsKey(key)) return sealedBase;
    if (expectedPointsFor(day) <= 0) return null;
    return ledger[key] ?? dayPoints(day);
  }

  /// Punti del giorno, bonus costanza effettivo incluso: base * (1 + bonus).
  /// A differenza della % non si riscala con gli upgrade, quindi nel tempo
  /// mostra la crescita reale. null = nessun dato (giorno libero o assente).
  double? dayTotalPoints(DateTime day) {
    final base = _dayBase(day);
    if (base == null) return null;
    return base * (1 + dayBonusEffective(day));
  }

  /// % del giorno (puo' superare 100 con misure oltre target e bonus):
  /// punti fatti (pesati da livello e ruggine) / punti previsti, piu' il bonus
  /// costanza effettivo. I giorni passati sono sigillati (niente ricalcolo).
  /// null = nessun dato (giorno libero o assente).
  int? dayPercentSabus(DateTime day) {
    final sealed = ledgerPct[Dates.key(day)];
    if (sealed != null) return sealed;
    final base = _dayBase(day);
    if (base == null) return null;
    return sealPct(day, base);
  }

  /// % del giorno SENZA bonus (solo punti fatti / previsti): la linea di base
  /// del grafico, cosi' la quota del bonus costanza si vede sopra.
  double? dayBasePct(DateTime day) {
    final base = _dayBase(day);
    if (base == null) return null;
    return base / expectedPointsFor(day) * 100;
  }

  /// Punti che varrebbe una task measure a un dato valore (anteprima guadagno).
  double pointsAtValue(Task t, double v) {
    if (t.kind != TaskKind.measure || t.target <= 0 || v < 0) return 0;
    final m = sabusMult(t);
    return _numberPoints(v, t.target, m, t.reward);
  }

  /// Valore della campana dell'astinenza in un dato giorno (quanto paga stare puliti).
  double abstinenceRewardOn(Task t, DateTime day) =>
      t.kind == TaskKind.abstinence
          ? _bell(derivedStreak(t, asOf: day), t.tau, sabusMult(t))
          : 0.0;

  /// Serie giornaliera del valore registrato per una task (per il plot dei number).
  /// null sui giorni in cui la task non è prevista.
  List<double?> valueSeries(Task t, List<DateTime> days) => [
        for (final d in days)
          t.configOn(d).activeOn(d) ? valueOf(t, d) : null,
      ];

  // ---- Ruggine (trascuramento) --------------------------------------------

  /// Peso della task nella salute dell'ambiente: una dura trascurata pesa piu'
  /// di una facile (coerente con lo scoring proporzionale).
  double _rustWeight(Task t) => switch (t.difficulty) {
        Difficulty.easy => 0.8,
        Difficulty.media => 1.0,
        Difficulty.hard => 1.3,
      };

  /// Esito di una occorrenza valutata per la ruggine (stessa logica del
  /// lifecycle): null = giorno non valutato (assente / non esiste / non e'
  /// un'occorrenza), true = riuscita, false = mancata.
  bool? _rustOutcome(Task t, DateTime day) {
    if (t.archived) return null;
    if (!wasPresent(day)) return null; // giorno assente = freeze, neutro
    if (!existsOn(t, day)) return null;
    if (t.period == DomainPeriod.weekly && t.kind != TaskKind.abstinence) {
      if (day.weekday != DateTime.sunday) return null;
      final monday = Dates.mondayOf(day);
      if (!weekInScope(t, monday)) return null;
      if (!weekHasScheduled(t, monday)) return null;
      return weekCounted(t, monday);
    }
    // Fuori scope (ambiente non attivo quel giorno) = neutro.
    if (!inScopeOn(t, day)) return null;
    if (t.kind == TaskKind.abstinence) return taskCounts(t, day);
    // [scheduledOn], non [appliesOn]: una codipendente il cui trigger e' stato
    // saltato e' comunque mancata (non neutra), come gia' nella percentuale.
    if (!scheduledOn(t, day)) return null;
    return taskCounts(t, day);
  }

  /// Esito di [t] in [day] per i grafici di Andamento, con le stesse regole
  /// della ruggine (vedi [_rustOutcome]). Vale anche per una task archiviata:
  /// il suo passato resta parte dello storico dell'abitudine.
  bool? outcomeOn(Task t, DateTime day) =>
      _rustOutcome(t.archived ? t.copyWith(archived: false) : t, day);

  /// Un passo di crescita della ruggine per un'occorrenza mancata di gravita'
  /// [severity]: con 1 e' il passo base ([rustGrowK]); una gravita' S vale
  /// come S mancate base in fila, quindi resta asintotica verso 1.
  static double rustGrow(double r, double severity) {
    final g = 1 - math.pow(1 - rustGrowK, severity).toDouble();
    return (r + (1 - r) * g).clamp(0.0, 1.0);
  }

  /// Un passo di riparazione per la riuscita numero [run] di fila (da 1),
  /// accelerata da [boost] ([repairBoost]).
  static double rustRepair(double r, int run, double boost) {
    final step = run <= 1 ? rustRepairFirst : rustRepairK;
    final out = r - step * boost;
    // I residui dei decimali non sono ruggine.
    return out < 1e-9 ? 0 : out.clamp(0.0, 1.0);
  }

  /// Peso di un requisito violato in base alla sua anzianita' in livelli.
  static double clauseWeight(int age) =>
      1 + rustClauseAgeK * age.clamp(0, rustClauseAgeCap);

  /// Quanto pesa una mancata in [day] dopo [run] riuscite di fila: 1 = tutta,
  /// fino a [rustShieldFloor] dopo una serie lunga. La serie qui e' quella
  /// REALE (gli esiti in fila), non [derivedStreak], che riparte a ogni level
  /// up: salire di livello non deve togliere la protezione guadagnata. In
  /// giorni ([streakDays]), cosi' vale uguale per ogni frequenza. Chi sbaglia
  /// spesso non ha serie da spendere: per lui non cambia nulla.
  double rustShield(Task t, DateTime day, int run) {
    if (run < rustShieldFrom) return 1;
    final over = math.max(0.0, streakDays(t, day, run) - rustShieldFrom);
    return math.max(
        rustShieldFloor, rustShieldHalfDays / (rustShieldHalfDays + over));
  }

  /// Gravita' di un'occorrenza mancata: 1 per tutte le task, tranne il
  /// mantenimento, dove e' la somma dei pesi dei requisiti violati (piu'
  /// requisiti = piu' ruggine; quelli dei livelli bassi pesano di piu').
  /// Settimanale: basta UN giorno intatto (logica OR), quindi la settimana
  /// fallisce solo se tutti i giorni attivi sono infranti, e conta il giorno
  /// MIGLIORE (quello con la gravita' piu' bassa).
  double missSeverity(Task t, DateTime day) {
    if (t.kind != TaskKind.maintenance) return 1;
    if (t.period == DomainPeriod.weekly) {
      final monday = Dates.mondayOf(day);
      double? best;
      for (var i = 0; i < 7; i++) {
        final d = Dates.addDays(monday, i);
        if (d.isAfter(day)) break;
        if (!t.configOn(d).activeOn(d)) continue;
        final s = _dayClauseSeverity(t, d);
        if (s > 0 && (best == null || s < best)) best = s;
      }
      return best ?? 1;
    }
    final s = _dayClauseSeverity(t, day);
    return s > 0 ? s : 1;
  }

  /// Somma dei pesi dei requisiti violati in [day] (0 se nessuno).
  double _dayClauseSeverity(Task t, DateTime day) {
    final mask = valueOf(t, day).toInt();
    if (mask == 0) return 0;
    final ages = t.criteriaAgeOn(day);
    var s = 0.0;
    var counted = false;
    for (var i = 0; i < ages.length; i++) {
      if ((mask & (1 << i)) != 0) {
        s += clauseWeight(ages[i]);
        counted = true;
      }
    }
    // Infranta senza requisiti riconoscibili: vale come una mancata base.
    return counted ? s : 1;
  }

  /// La task settimanale e' stata in scope almeno un giorno della settimana?
  bool weekInScope(Task t, DateTime monday) {
    for (var i = 0; i < 7; i++) {
      if (inScopeOn(t, Dates.addDays(monday, i))) return true;
    }
    return false;
  }

  /// Ruggine ricalcolata foldando lo storico recente (fino a IERI), invece di
  /// un accumulatore salvato: niente cold-start, riflette il pattern reale.
  /// Crescita asintotica sui mancati; ogni riuscita ripara ([rustRepair]), ma
  /// una isolata toglie meno di quanto aggiunge una mancata: completamenti
  /// sparsi non ripuliscono una task inconsistente da settimane.
  double foldRust(Task t) {
    final yesterday = Dates.addDays(Dates.today(), -1);
    // Ripulita oggi: lo storico fino a ieri non conta piu'.
    final since = t.rustSince;
    if (since != null && Dates.dayOf(since).isAfter(yesterday)) return 0;
    return foldRustUpTo(t, yesterday);
  }

  /// Come [foldRust] ma folda fino a [last] INCLUSO: serve a ricostruire la
  /// ruggine com'era a fine di un giorno passato (grafico retroattivo).
  double foldRustUpTo(Task t, DateTime last) {
    // Memo per istanza di AppData (immutabile): grafici e sigilli chiedono
    // la stessa ruggine molte volte.
    final memo = _rustMemo[this] ??= <(Task, String), double>{};
    return memo[(t, Dates.key(last))] ??= _foldRustUpTo(t, last);
  }

  double _foldRustUpTo(Task t, DateTime last) {
    var day = Dates.addDays(last, -rustWindowDays);
    // Àncore delle review: il fold riparte da capo dall'ultima (foglio
    // pulito). Quelle successive a [last] non contano: quel giorno la ruggine
    // c'era ancora e lo storico non si riscrive.
    for (final a in [...t.rustResets, if (t.rustSince != null) t.rustSince!]) {
      final d = Dates.dayOf(a);
      if (d.isAfter(day) && !d.isAfter(last)) day = d;
    }
    var r = 0.0;
    var run = 0;
    for (var i = 0; i <= rustWindowDays && !day.isAfter(last); i++) {
      final o = _rustOutcome(t, day);
      if (o != null) {
        if (o) {
          run++;
          r = rustRepair(r, run, repairBoost(t, day));
        } else {
          r = rustGrow(r, missSeverity(t, day) * rustShield(t, day, run));
          run = 0;
        }
      }
      day = Dates.addDays(day, 1);
    }
    return r;
  }

  /// Ruggine effettiva di oggi: la base salvata (foldata fino a ieri dal
  /// lifecycle) piu' l'aggiustamento del giorno vivo. Una finestra passata a
  /// vuoto oggi la fa gia' salire. Un completamento di oggi la ripara SUBITO
  /// (lo stesso passo che il fold farebbe a fine giornata): la ruggine scende
  /// mentre spunti la task, e ancora un po' se superi il target.
  double derivedRust(Task t) {
    var r = t.rust;
    final today = Dates.today();
    // Review fatta dopo la mancata di oggi: si riparte da domani.
    final since = t.rustSince;
    if (since != null && Dates.dayOf(since).isAfter(today)) {
      return r.clamp(0.0, 1.0);
    }
    if (wasPresent(today) && _rustOutcome(t, today) == true) {
      r = rustRepair(r, _runBefore(t, today) + 1, repairBoost(t, today));
    } else if (wasPresent(today) &&
        inScopeOn(t, today) &&
        scheduledOn(t, today) &&
        !taskCounts(t, today) &&
        windowPassedToday(t)) {
      r = rustGrow(r,
          missSeverity(t, today) * rustShield(t, today, _shieldRunBefore(t, today)));
    }
    return r.clamp(0.0, 1.0);
  }

  /// Moltiplicatore della riparazione per un'occorrenza riuscita in [day]:
  /// gli stessi segnali degli upgrade (superamento del target per le number,
  /// tempestivita' per le codipendenti) la accelerano, fino a +50%.
  double repairBoost(Task t, DateTime day) {
    var b = 0.0;
    final c = t.configOn(day); // superamento rispetto al target di allora
    if (c.kind == TaskKind.measure && c.target > 0) {
      b += (valueOf(t, day) / c.target - 1).clamp(0.0, 1.0) * repairOverK;
    }
    final pr = promptnessOn(t, day);
    if (pr != null) b += pr * repairPromptK;
    return 1 + b.clamp(0.0, repairBoostCap);
  }

  /// Riuscite consecutive che finiscono il giorno prima di [day] (i giorni
  /// neutri non spezzano la serie).
  int _runBefore(Task t, DateTime day, {DateTime? from}) {
    var run = 0;
    var d = Dates.addDays(day, -1);
    for (var i = 0; i < rustWindowDays; i++) {
      if (from != null && d.isBefore(from)) break;
      final o = _rustOutcome(t, d);
      if (o == false) break;
      if (o == true) run++;
      d = Dates.addDays(d, -1);
    }
    return run;
  }

  /// Come [_runBefore], ma conta solo dall'ultima review in poi, come il fold
  /// ([_foldRustUpTo]): oggi e domani la stessa mancata pesa uguale.
  int _shieldRunBefore(Task t, DateTime day) {
    DateTime? anchor;
    for (final a in [...t.rustResets, if (t.rustSince != null) t.rustSince!]) {
      final d = Dates.dayOf(a);
      if (!d.isAfter(day) && (anchor == null || d.isAfter(anchor))) anchor = d;
    }
    return _runBefore(t, day, from: anchor);
  }

  double taskHealth(Task t) => 1 - derivedRust(t);

  /// Ruggine dell'ambiente attivo [0,1]: SOMMA dei pesi [rustPressure] delle
  /// task in scope, per difficolta', su [rustBonusSpan]. Non e' una media:
  /// non si diluisce col numero di task. La ruggine leggera (salute > 80%)
  /// non conta; una task quasi del tutto arrugginita pausa oltre meta' del
  /// bonus, due lo azzerano.
  double environmentRust() => _weightedRust(
      tasksInScope().where((t) => !t.archived), derivedRust);

  /// Ruggine dell'ambiente COM'ERA a fine giorno [d] (grafico retroattivo),
  /// con lo scope di QUEL giorno ([tasksInScopeOn]): cambiare ambiente oggi
  /// non cambia la ruggine (ne' il bonus) dei giorni passati.
  double environmentRustAsOf(DateTime d) => _weightedRust(
      tasksInScopeOn(d).where((t) => !t.archived && existsOn(t, d)),
      (t) => foldRustUpTo(t, d));

  double _weightedRust(Iterable<Task> tasks, double Function(Task) rustOf) {
    var sum = 0.0;
    for (final t in tasks) {
      sum += _rustWeight(t) * rustPressure(rustOf(t));
    }
    return (sum / rustBonusSpan).clamp(0.0, 1.0);
  }

  /// Peso di una task sul bonus in base alla sua salute h = 1 - ruggine:
  /// ((0.8 - h) / 0.8)^p, zero sopra l'80%. Con p = 1 cresce in linea retta:
  /// anche una sola mancata (salute 70%) si sente.
  static double rustPressure(double rust) {
    final h = 1 - rust.clamp(0.0, 1.0);
    if (h >= rustFreeHealth) return 0;
    final x = (rustFreeHealth - h) / rustFreeHealth;
    return math.pow(x, rustPolarization).toDouble();
  }

  /// Salute dell'ambiente [0,1] = quota del bonus costanza attiva in [d].
  /// 1 = nessuna ruggine (bonus pieno); scende con la ruggine (bonus in pausa).
  double bonusHealthOn(DateTime d) {
    final r = Dates.key(d) == Dates.key(Dates.today())
        ? environmentRust()
        : environmentRustAsOf(d);
    return (1 - r).clamp(0.0, 1.0);
  }

  /// Completamenti costanti che restano per ripulire la ruggine di una task
  /// (riparazione lineare). 0 = sana.
  int rustRepairsLeft(Task t) {
    final r = derivedRust(t);
    if (r <= 0) return 0;
    final today = Dates.today();
    final run = _runBefore(t, today) +
        (wasPresent(today) && _rustOutcome(t, today) == true ? 1 : 0);
    var left = r;
    var n = 0;
    while (left > 0) {
      n++;
      left = rustRepair(left, run + n, 1);
    }
    return n;
  }

  /// Task in scope arrugginite, dalla piu' marcia. [min] = soglia per comparire.
  List<Task> rustyInScope({double min = 0.05}) {
    final out = tasksInScope()
        .where((t) => !t.archived && derivedRust(t) > min)
        .toList();
    out.sort((a, b) => derivedRust(b).compareTo(derivedRust(a)));
    return out;
  }

  /// Distribuzione della ruggine dell'ambiente tra le task (grafico in
  /// Andamento): per ogni task arrugginita in scope, la sua ruggine e il suo
  /// peso sul bonus ([_rustWeight] x [rustPressure], la stessa somma di
  /// [environmentRust]). [share] = quota di quel peso sul totale [0,1]; le
  /// task con ruggine leggera (salute > 80%) hanno peso e quota 0. Ordinata
  /// dalla task che pesa di piu' a quella che pesa di meno.
  List<({Task task, double rust, double impact, double share})>
      rustDistribution({double min = 0.05}) {
    final rows = <({Task task, double rust, double impact})>[];
    var total = 0.0;
    for (final t in tasksInScope()) {
      if (t.archived) continue;
      final r = derivedRust(t).clamp(0.0, 1.0);
      if (r <= min) continue;
      final impact = _rustWeight(t) * rustPressure(r);
      total += impact;
      rows.add((task: t, rust: r, impact: impact));
    }
    rows.sort((a, b) {
      final c = b.impact.compareTo(a.impact);
      return c != 0 ? c : b.rust.compareTo(a.rust);
    });
    return [
      for (final e in rows)
        (
          task: e.task,
          rust: e.rust,
          impact: e.impact,
          share: total > 0 ? e.impact / total : 0.0,
        ),
    ];
  }
}
