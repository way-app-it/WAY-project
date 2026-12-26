import 'dart:math' as math;

import '../data/dates.dart';

// Obiettivi v2: oggetti liberi creati dall'utente (nome, partenza, arrivo,
// unita'). La curva e i tempi non si chiedono: si ricavano dalle rilevazioni
// dopo una fase di raccolta dati, e le milestone si ricalibrano in silenzio.
// Documento di progetto: "Obiettivi: elementi comuni e variabili" (Claude Docs).

/// Unita' di misura: decide la prima curva da provare, la forchetta interna di
/// durata, la precisione e da dove puo' arrivare il valore in automatico.
enum GoalUnit {
  kg,
  cfu,

  /// Secondi su uno sprint: scendono.
  sprint,

  /// Secondi o minuti di durata (plank, apnea, corsa continua): salgono.
  duration,
  distance,
  reps,
  perWeek,
  eur,
  abstinence,
  custom,
}

/// Forma della curva (prima solo da modello, ora scelta sui dati).
enum GoalCurve { linear, saturating, accelerating, sCurve, steps }

/// active: in corso. completed: arrivo raggiunto, l'utente sceglie se
/// archiviarlo o estenderlo. reached: nella collezione degli obiettivi
/// raggiunti. archived: tolto dall'utente, resta solo nello storico dei badge.
enum GoalStatus { active, completed, reached, archived }

class UnitSpec {
  const UnitSpec({
    required this.symbolIt,
    required this.symbolEn,
    required this.nameIt,
    required this.nameEn,
    required this.curve,
    required this.granularity,
    required this.category,
  });

  final String symbolIt;
  final String symbolEn;
  final String nameIt;
  final String nameEn;

  /// Prima curva da provare (finche' i dati non dicono altro).
  final GoalCurve curve;
  final double granularity;

  /// Categoria per le seed consigliate.
  final GoalCategory category;
}

enum GoalCategory { body, study, sport, money, quit, habit }

const Map<GoalUnit, UnitSpec> unitSpecs = {
  GoalUnit.kg: UnitSpec(
      symbolIt: 'kg',
      symbolEn: 'kg',
      nameIt: 'Peso corporeo',
      nameEn: 'Body weight',
      curve: GoalCurve.saturating,
      granularity: 0.5,
      category: GoalCategory.body),
  GoalUnit.cfu: UnitSpec(
      symbolIt: 'CFU',
      symbolEn: 'credits',
      nameIt: 'CFU ed esami',
      nameEn: 'Credits and exams',
      curve: GoalCurve.steps,
      granularity: 1,
      category: GoalCategory.study),
  GoalUnit.sprint: UnitSpec(
      symbolIt: 's',
      symbolEn: 's',
      nameIt: 'Tempo sullo sprint',
      nameEn: 'Sprint time',
      curve: GoalCurve.saturating,
      granularity: 0.05,
      category: GoalCategory.sport),
  GoalUnit.duration: UnitSpec(
      symbolIt: 'min',
      symbolEn: 'min',
      nameIt: 'Durata (plank, apnea, corsa)',
      nameEn: 'Duration (plank, breath hold, run)',
      curve: GoalCurve.saturating,
      granularity: 0.5,
      category: GoalCategory.sport),
  GoalUnit.distance: UnitSpec(
      symbolIt: 'km',
      symbolEn: 'km',
      nameIt: 'Distanza',
      nameEn: 'Distance',
      curve: GoalCurve.saturating,
      granularity: 0.5,
      category: GoalCategory.sport),
  GoalUnit.reps: UnitSpec(
      symbolIt: 'rip.',
      symbolEn: 'reps',
      nameIt: 'Ripetizioni o carico',
      nameEn: 'Reps or load',
      curve: GoalCurve.saturating,
      granularity: 1,
      category: GoalCategory.sport),
  GoalUnit.perWeek: UnitSpec(
      symbolIt: 'volte/sett.',
      symbolEn: 'times/week',
      nameIt: 'Volte a settimana',
      nameEn: 'Times a week',
      curve: GoalCurve.saturating,
      granularity: 1,
      category: GoalCategory.habit),
  GoalUnit.eur: UnitSpec(
      symbolIt: '€',
      symbolEn: '€',
      nameIt: 'Risparmi',
      nameEn: 'Savings',
      curve: GoalCurve.linear,
      granularity: 10,
      category: GoalCategory.money),
  GoalUnit.abstinence: UnitSpec(
      symbolIt: 'giorni',
      symbolEn: 'days',
      nameIt: 'Giorni di astinenza',
      nameEn: 'Days clean',
      curve: GoalCurve.linear,
      granularity: 1,
      category: GoalCategory.quit),
  GoalUnit.custom: UnitSpec(
      symbolIt: '',
      symbolEn: '',
      nameIt: 'Altro',
      nameEn: 'Other',
      curve: GoalCurve.linear,
      granularity: 1,
      category: GoalCategory.habit),
};

/// Forchetta interna di durata in giorni, dalla sola unita' (mai mostrata).
/// Serve a scegliere la prima curva e a limitare il fit. null = nessuna idea
/// (risparmi, unita' libere): si aspettano i dati.
({double lo, double hi})? priorDays(GoalUnit u, double start, double target) {
  final d = (target - start).abs();
  if (d == 0) return null;
  double log2Ratio() {
    final a = math.max(start.abs(), 1e-6), b = math.max(target.abs(), 1e-6);
    final lo = math.min(a, b), hi = math.max(a, b);
    // Partenza da zero: si ragiona come se partisse da un decimo dell'arrivo.
    final base = start <= 0 ? hi / 10 : lo;
    return math.max(0.25, math.log(hi / base) / math.ln2);
  }

  ({double lo, double hi}) r(double lo, double hi) =>
      (lo: math.max(14.0, lo), hi: math.max(28.0, hi));
  switch (u) {
    case GoalUnit.kg:
      return r(12 * d, 70 * d); // 10 kg: 4 mesi - 2 anni
    case GoalUnit.cfu:
      return r(6 * d, 18 * d); // 60 CFU: 1 - 3 anni
    case GoalUnit.sprint:
      final double pct = start > 0 ? d / start * 100 : 5;
      return r(45 * pct, 180 * pct); // 11 -> 8 s: 3 - 13 anni
    case GoalUnit.duration:
      final l = log2Ratio();
      return r(30 * l, 180 * l); // raddoppio: 1 - 6 mesi
    case GoalUnit.distance:
    case GoalUnit.reps:
      final l = log2Ratio();
      return r(60 * l, 365 * l); // raddoppio: 2 - 12 mesi
    case GoalUnit.perWeek:
      return r(30 * d, 90 * d); // +1: 1 - 3 mesi
    case GoalUnit.abstinence:
      return (lo: d, hi: d); // segue il calendario
    case GoalUnit.eur:
    case GoalUnit.custom:
      return null;
  }
}

/// Una rilevazione del tracker. [confirmed]: "nessun cambiamento" o conferma
/// di un valore automatico (conta per il tracking della settimana).
class GoalReading {
  const GoalReading(
      {required this.day, required this.value, this.confirmed = false});
  final String day; // dataKey
  final double value;
  final bool confirmed;

  Map<String, dynamic> toJson() =>
      {'day': day, 'value': value, if (confirmed) 'confirmed': true};
  factory GoalReading.fromJson(Map<String, dynamic> j) => GoalReading(
        day: j['day'] as String,
        value: (j['value'] as num).toDouble(),
        confirmed: j['confirmed'] == true,
      );
}

/// Una milestone raggiunta: non si tocca piu'.
class ReachedStep {
  const ReachedStep({required this.value, required this.day});
  final double value;
  final String day; // dataKey

  Map<String, dynamic> toJson() => {'value': value, 'day': day};
  factory ReachedStep.fromJson(Map<String, dynamic> j) => ReachedStep(
      value: (j['value'] as num).toDouble(), day: j['day'] as String);
}

/// Un tratto concluso di un obiettivo esteso: partenza, arrivo e date. Le
/// tappe raggiunte restano nel conteggio ([steps]) per numerare le nuove.
class GoalLeg {
  const GoalLeg({
    required this.start,
    required this.target,
    required this.from,
    required this.to,
    this.steps = 0,
    this.mastery = false,
  });

  final double start;
  final double target;
  final String from; // dataKey di inizio
  final String to; // dataKey di arrivo
  final int steps;

  /// Tratto generato dall'app (o piu' ambizioso): vale una stella.
  final bool mastery;

  Map<String, dynamic> toJson() => {
        'start': start,
        'target': target,
        'from': from,
        'to': to,
        'steps': steps,
        if (mastery) 'mastery': true,
      };
  factory GoalLeg.fromJson(Map<String, dynamic> j) => GoalLeg(
        start: (j['start'] as num).toDouble(),
        target: (j['target'] as num).toDouble(),
        from: j['from'] as String,
        to: j['to'] as String,
        steps: (j['steps'] as num?)?.toInt() ?? 0,
        mastery: j['mastery'] == true,
      );
}

/// Una milestone della roadmap: valore e giorno attivo previsto.
class GoalStep {
  const GoalStep({required this.value, required this.atDay, this.reachedOn});
  final double value;
  final double atDay;
  final String? reachedOn;
  bool get reached => reachedOn != null;
}

class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.unit,
    required this.start,
    required this.target,
    required this.createdOn,
    this.customUnit = '',
    this.readings = const [],
    this.taskIds = const [],
    this.sourceTaskId,
    this.curve,
    this.horizonDays,
    this.fitWeek = '',
    this.reached = const [],
    this.status = GoalStatus.active,
    this.reachedOn,
    this.legs = const [],
    this.mastery = false,
  });

  final String id;
  final String name;
  final GoalUnit unit;

  /// Etichetta dell'unita' scritta dall'utente (solo [GoalUnit.custom]).
  final String customUnit;
  final double start;
  final double target;
  final DateTime createdOn;

  /// Rilevazioni del tracker, in ordine di giorno.
  final List<GoalReading> readings;

  /// Task che contribuiscono (una task puo' stare su piu' obiettivi).
  final List<String> taskIds;

  /// Task trascinata nel tracker: il valore si aggiorna da solo.
  final String? sourceTaskId;

  /// Curva scelta sui dati. null = ancora in raccolta dati.
  final GoalCurve? curve;

  /// Durata stimata in giorni ATTIVI (i congelamenti non contano).
  /// null = in raccolta dati: niente milestone ne' previsioni.
  final double? horizonDays;

  /// Lunedi' (dataKey) dell'ultimo ricalcolo.
  final String fitWeek;
  final List<ReachedStep> reached;
  final GoalStatus status;
  final String? reachedOn;

  /// Tratti gia' conclusi, se l'obiettivo e' stato esteso (dal primo).
  final List<GoalLeg> legs;

  /// Il tratto in corso e' un livello di maestria: raggiungerlo vale una
  /// stella.
  final bool mastery;

  UnitSpec get spec => unitSpecs[unit]!;
  bool get descending => target < start;
  bool get collecting => horizonDays == null;
  bool get active => status == GoalStatus.active;

  /// Arrivo raggiunto, in attesa della scelta: archiviare o estendere.
  bool get awaitingChoice => status == GoalStatus.completed;

  /// Livello dell'obiettivo: 1 + le estensioni.
  int get level => legs.length + 1;

  /// Tappe raggiunte in tutto, tratti precedenti compresi.
  int get totalSteps =>
      legs.fold<int>(0, (s, l) => s + l.steps) + reached.length;

  /// Stelle di maestria: tratti di maestria conclusi.
  int get masteryStars =>
      legs.where((l) => l.mastery).length +
      (mastery && status != GoalStatus.active ? 1 : 0);

  /// Partenza e giorno d'inizio del primo tratto (per lo storico).
  double get originStart => legs.isEmpty ? start : legs.first.start;
  String get originDay => legs.isEmpty ? Dates.key(createdOn) : legs.first.from;

  String symbol(bool it) => unit == GoalUnit.custom
      ? customUnit
      : (it ? spec.symbolIt : spec.symbolEn);

  Goal copyWith({
    String? name,
    double? target,
    String? customUnit,
    List<GoalReading>? readings,
    List<String>? taskIds,
    String? sourceTaskId,
    bool clearSource = false,
    GoalCurve? curve,
    double? horizonDays,
    String? fitWeek,
    List<ReachedStep>? reached,
    GoalStatus? status,
    String? reachedOn,
    bool clearReachedOn = false,
    List<GoalLeg>? legs,
  }) =>
      Goal(
        id: id,
        name: name ?? this.name,
        unit: unit,
        customUnit: customUnit ?? this.customUnit,
        start: start,
        target: target ?? this.target,
        createdOn: createdOn,
        readings: readings ?? this.readings,
        taskIds: taskIds ?? this.taskIds,
        sourceTaskId: clearSource ? null : (sourceTaskId ?? this.sourceTaskId),
        curve: curve ?? this.curve,
        horizonDays: horizonDays ?? this.horizonDays,
        fitWeek: fitWeek ?? this.fitWeek,
        reached: reached ?? this.reached,
        status: status ?? this.status,
        reachedOn: clearReachedOn ? null : (reachedOn ?? this.reachedOn),
        legs: legs ?? this.legs,
        mastery: mastery,
      );

  /// Estende l'obiettivo raggiunto: il tratto concluso va nello storico e ne
  /// parte uno nuovo da [from] (il valore attuale) a [newTarget], con
  /// tappe nuove. [horizon]: durata stimata del nuovo tratto, cosi' le tappe
  /// si vedono subito; poi la ricalibrazione settimanale la aggiusta.
  Goal extended({
    required double from,
    required double newTarget,
    required DateTime on,
    required double horizon,
    required bool mastery,
  }) =>
      Goal(
        id: id,
        name: name,
        unit: unit,
        customUnit: customUnit,
        start: from,
        target: newTarget,
        createdOn: on,
        readings: readings,
        taskIds: taskIds,
        sourceTaskId: sourceTaskId,
        curve: curve ?? spec.curve,
        horizonDays: horizon,
        fitWeek: Dates.key(Dates.mondayOf(on)),
        status: GoalStatus.active,
        legs: [
          ...legs,
          GoalLeg(
            start: start,
            target: target,
            from: Dates.key(createdOn),
            to: reachedOn ?? Dates.key(on),
            steps: reached.length,
            mastery: this.mastery,
          ),
        ],
        mastery: mastery,
      );

  Map<String, dynamic> toJson() => {
        'v': 2,
        'id': id,
        'name': name,
        'unit': unit.name,
        if (customUnit.isNotEmpty) 'customUnit': customUnit,
        'start': start,
        'target': target,
        'createdOn': createdOn.toIso8601String(),
        'readings': readings.map((r) => r.toJson()).toList(),
        'taskIds': taskIds,
        'sourceTaskId': sourceTaskId,
        'curve': curve?.name,
        'horizonDays': horizonDays,
        'fitWeek': fitWeek,
        'reached': reached.map((r) => r.toJson()).toList(),
        'status': status.name,
        'reachedOn': reachedOn,
        if (legs.isNotEmpty) 'legs': legs.map((l) => l.toJson()).toList(),
        if (mastery) 'mastery': true,
      };

  /// Legge anche gli obiettivi della prima versione (modelli del catalogo):
  /// diventano obiettivi liberi con la stessa partenza, arrivo e unita'.
  factory Goal.fromJson(Map<String, dynamic> j) {
    T? pick<T extends Enum>(List<T> values, Object? name) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return null;
    }

    final legacyTpl = j['templateId'] as String?;
    var unit = pick(GoalUnit.values, j['unit']);
    var custom = j['customUnit'] as String? ?? '';
    if (legacyTpl != null) {
      unit = switch (legacyTpl) {
        'weight' => GoalUnit.kg,
        'run' => GoalUnit.distance,
        'savings' => GoalUnit.eur,
        'quit' => GoalUnit.abstinence,
        _ => GoalUnit.custom,
      };
      if (unit == GoalUnit.custom) {
        custom = j['family'] == 'identity' ? '%' : (j['unit'] as String? ?? '');
      }
    }
    final legacyStatus = j['status'] == 'paused' ? 'active' : j['status'];
    var start = (j['start'] as num?)?.toDouble() ?? 0;
    var target = (j['target'] as num?)?.toDouble() ?? 1;
    if (legacyTpl != null && j['family'] == 'identity') {
      start = start * 100;
      target = target * 100;
    }
    return Goal(
      id: j['id'] as String,
      name: j['name'] as String? ?? '',
      unit: unit ?? GoalUnit.custom,
      customUnit: custom,
      start: start,
      target: target,
      createdOn: DateTime.parse(j['createdOn'] as String),
      readings: (j['readings'] as List<dynamic>? ?? const [])
          .map((e) => GoalReading.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      taskIds: (j['taskIds'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      sourceTaskId: (j['sourceTaskId'] ?? j['valueTaskId']) as String?,
      // La v1 aveva una stima del ritmo da modello: la v2 riparte dai dati.
      curve: legacyTpl != null ? null : pick(GoalCurve.values, j['curve']),
      horizonDays:
          legacyTpl != null ? null : (j['horizonDays'] as num?)?.toDouble(),
      fitWeek: legacyTpl != null ? '' : j['fitWeek'] as String? ?? '',
      reached: (j['reached'] as List<dynamic>? ?? const [])
          .map((e) => ReachedStep.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      status: pick(GoalStatus.values, legacyStatus) ?? GoalStatus.active,
      reachedOn: j['reachedOn'] as String?,
      legs: (j['legs'] as List<dynamic>? ?? const [])
          .map((e) => GoalLeg.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      mastery: j['mastery'] == true,
    );
  }
}

/// Intervallo di congelamento per inattivita' (sempre chiuso: va da un giorno
/// passato a ieri). Il campo manual resta solo per leggere i dati vecchi.
class AppPause {
  const AppPause({
    required this.from,
    this.to,
    this.manual = false,
    this.acknowledged = false,
  });

  final String from; // dataKey, incluso
  final String? to; // dataKey, incluso
  final bool manual;

  /// L'utente ha gia' visto il "Bentornato" per questa pausa.
  final bool acknowledged;

  bool contains(String dayKey) =>
      dayKey.compareTo(from) >= 0 && (to == null || dayKey.compareTo(to!) <= 0);

  AppPause copyWith({String? to, bool? acknowledged}) => AppPause(
        from: from,
        to: to ?? this.to,
        manual: manual,
        acknowledged: acknowledged ?? this.acknowledged,
      );

  Map<String, dynamic> toJson() =>
      {'from': from, 'to': to, 'manual': manual, 'ack': acknowledged};

  factory AppPause.fromJson(Map<String, dynamic> j) => AppPause(
        from: j['from'] as String,
        // Una pausa manuale rimasta aperta (v1) si chiude il giorno stesso.
        to: j['to'] as String? ?? j['from'] as String,
        manual: j['manual'] == true,
        acknowledged: j['ack'] == true,
      );
}

// ---------------------------------------------------------------------------
// Curve
// ---------------------------------------------------------------------------

const double curveK = 3.0;
const int curveSteps = 4;

/// Frazione di avanzamento f(u) in [0,1], u = t/T in [0,1].
double curveFraction(GoalCurve c, double u) {
  final x = u.clamp(0.0, 1.0);
  switch (c) {
    case GoalCurve.linear:
      return x;
    case GoalCurve.saturating:
      return (1 - math.exp(-curveK * x)) / (1 - math.exp(-curveK));
    case GoalCurve.accelerating:
      return (math.exp(curveK * x) - 1) / (math.exp(curveK) - 1);
    case GoalCurve.sCurve:
      double l(double v) => 1 / (1 + math.exp(-2 * curveK * (v - 0.5)));
      final lo = l(0), hi = l(1);
      return (l(x) - lo) / (hi - lo);
    case GoalCurve.steps:
      if (x >= 1) return 1;
      return ((x * curveSteps).floor() + 1) / curveSteps;
  }
}

/// Valore atteso al giorno attivo [t]. Serve un obiettivo gia' calibrato.
double expectedValue(Goal g, double t) =>
    g.start +
    (g.target - g.start) *
        curveFraction(g.curve ?? g.spec.curve, t / (g.horizonDays ?? 1));

// ---------------------------------------------------------------------------
// Milestone
// ---------------------------------------------------------------------------

/// Durata massima tra due milestone, in giorni.
const double stepMaxDays = 30;

double roundTo(double v, double g) => g <= 0 ? v : (v / g).round() * g;

/// Precisione dei passi: quella dell'unita', ma mai piu' fine di 1/20 del
/// percorso (un'unita' libera da 0 a 10.000 non fa passi da 1).
double stepGranularity(Goal g) {
  final span = (g.target - g.start).abs();
  var gr = g.spec.granularity;
  while (gr * 20 < span / 10) {
    gr *= 10;
  }
  return gr;
}

/// Roadmap: milestone raggiunte (intoccabili) + quelle future ricavate dalla
/// curva, una ogni [stepMaxDays] al massimo. Vuota durante la raccolta dati.
List<GoalStep> roadmap(Goal g) {
  final steps = <GoalStep>[
    for (final r in g.reached)
      GoalStep(value: r.value, atDay: 0, reachedOn: r.day),
  ];
  final h = g.horizonDays;
  if (h == null) return steps;
  final gr = stepGranularity(g);
  final n = math.max(1, (h / stepMaxDays).ceil());
  final last = g.reached.isEmpty ? g.start : g.reached.last.value;
  final dir = g.descending ? -1.0 : 1.0;
  for (var i = 1; i <= n; i++) {
    final t = i * h / n;
    final v = i == n ? g.target : roundTo(expectedValue(g, t), gr);
    if (i < n && v == g.target) continue;
    if ((v - last) * dir <= 0) continue;
    if (steps.isNotEmpty && !steps.last.reached && steps.last.value == v) {
      continue;
    }
    steps.add(GoalStep(value: v, atDay: t));
  }
  return steps;
}

bool passes(Goal g, double v, double step) =>
    g.descending ? v <= step : v >= step;

/// Quanto deve saltare un valore, rispetto al tratto partenza-arrivo, perche'
/// sembri un errore di battitura: da solo, oppure insieme a un ordine di
/// grandezza diverso (7,5 al posto di 75).
const double oddJumpShare = 1.2;
const double oddJumpShareWithRatio = 0.5;
const double oddRatio = 3;

/// [v] sembra scritto male, dopo [prev]? Serve solo a chiedere conferma: il
/// valore si puo' sempre salvare.
bool readingLooksOff(Goal g, double prev, double v) {
  final span = (g.target - g.start).abs();
  final jump = (v - prev).abs();
  if (span <= 0 || jump <= 0) return false;
  if (jump > span * oddJumpShare) return true;
  final lo = math.min(v.abs(), prev.abs());
  final hi = math.max(v.abs(), prev.abs());
  return lo > 0 && hi / lo >= oddRatio && jump > span * oddJumpShareWithRatio;
}

// ---------------------------------------------------------------------------
// Calibrazione sui dati
// ---------------------------------------------------------------------------

/// Raccolta dati: servono almeno 3 rilevazioni e 21 giorni attivi.
const int fitMinObservations = 3;
const double fitMinActiveDays = 21;
const double fitAlpha = 0.5;
const double fitMaxChange = 0.3;

/// Curve tra cui scegliere la piu' simile ai dati.
const List<GoalCurve> fitCandidates = [
  GoalCurve.linear,
  GoalCurve.saturating,
  GoalCurve.accelerating,
  GoalCurve.sCurve,
];

/// La curva e la durata che spiegano meglio le osservazioni (giorno attivo,
/// valore), con il punto di partenza (0, start) fisso. La forchetta
/// dell'unita' limita la durata; senza forchetta si cerca tra 2 settimane e
/// 10 anni. null se i dati non bastano.
({GoalCurve curve, double horizon})? fitCurve(
    Goal g, List<({double t, double v})> obs) {
  if (obs.length < fitMinObservations || g.target == g.start) return null;
  final prior = priorDays(g.unit, g.start, g.target);
  final lo = prior == null ? 14.0 : math.max(14.0, prior.lo / 2);
  final hi = prior == null ? 3650.0 : math.max(lo * 2, prior.hi * 2);
  ({GoalCurve curve, double horizon})? best;
  var bestErr = double.infinity;
  for (final c in fitCandidates) {
    for (var i = 0; i <= 200; i++) {
      final T = lo * math.pow(hi / lo, i / 200).toDouble();
      var s = 0.0;
      for (final o in obs) {
        final e =
            g.start + (g.target - g.start) * curveFraction(c, o.t / T) - o.v;
        s += e * e;
      }
      // A parita', meglio la forma prevista dall'unita' (dati piatti).
      if (c != g.spec.curve) s *= 1.0001;
      if (s < bestErr) {
        bestErr = s;
        best = (curve: c, horizon: T);
      }
    }
  }
  return best;
}

/// Nuova durata, smussata e con variazione massima del 30% per ricalcolo.
double adaptHorizon(double current, double fitted) {
  final next = current + fitAlpha * (fitted - current);
  final lo = current * (1 - fitMaxChange), hi = current * (1 + fitMaxChange);
  return next.clamp(lo, hi).toDouble();
}

// ---------------------------------------------------------------------------
// Congelamento automatico
// ---------------------------------------------------------------------------

const int pauseAbsenceDays = 3;
const int pauseEmptyWindow = 7;
const double pauseEmptyShare = 0.2;

/// Giorni ATTIVI tra [from] e [to] (escluso [to]), saltando quelli congelati.
double activeDaysBetween(
    DateTime from, DateTime to, bool Function(String dayKey) paused) {
  var d = Dates.dayOf(from);
  final end = Dates.dayOf(to);
  var n = 0;
  for (var i = 0; i < 5000 && d.isBefore(end); i++) {
    if (!paused(Dates.key(d))) n++;
    d = Dates.addDays(d, 1);
  }
  return n.toDouble();
}

// ---------------------------------------------------------------------------
// Estensione: il prossimo traguardo
// ---------------------------------------------------------------------------

/// Unita' in cui lo sforzo segue il rapporto tra arrivo e partenza (raddoppi,
/// percentuali) e non la differenza.
const Set<GoalUnit> ratioUnits = {
  GoalUnit.sprint,
  GoalUnit.duration,
  GoalUnit.distance,
  GoalUnit.reps,
};

/// Rapporto massimo per un tratto di maestria in salita (mai piu' del doppio)
/// e minimo in discesa (mai sotto la meta').
const double extendMaxRatio = 2.0;

/// Se il tratto e' durato meno di questa quota della durata prevista
/// dall'unita', era troppo facile: il prossimo chiede [extendHarder] volte
/// lo sforzo. *Tarabili.*
const double extendEasyShare = 0.5;
const double extendHarder = 1.25;

/// Il prossimo traguardo suggerito per estendere [g], partendo da [current]
/// (il valore di oggi, che puo' aver superato l'arrivo) dopo [activeDays]
/// giorni attivi spesi sul tratto concluso. Chiede lo stesso sforzo del
/// tratto concluso, o di piu' se e' stato troppo facile: stessa differenza
/// per le unita' lineari, stesso rapporto per quelle a raddoppi. null se non
/// c'e' un passo sensato (es. gia' 7 volte a settimana).
double? suggestExtension(Goal g, double current, double activeDays) {
  final dir = g.descending ? -1.0 : 1.0;
  final base = (current - g.target) * dir > 0 ? current : g.target;
  final span = (g.target - g.start).abs();
  if (span == 0) return null;
  final prior = priorDays(g.unit, g.start, g.target);
  final expected = prior == null ? null : math.sqrt(prior.lo * prior.hi);
  final harder = expected != null && activeDays < expected * extendEasyShare
      ? extendHarder
      : 1.0;
  double next;
  if (ratioUnits.contains(g.unit) && g.start > 0 && g.target > 0) {
    var r = math.pow(g.target / g.start, harder).toDouble();
    r = g.descending
        ? r.clamp(1 / extendMaxRatio, 1.0)
        : r.clamp(1.0, extendMaxRatio);
    next = base * r;
  } else if (ratioUnits.contains(g.unit) && !g.descending) {
    // Partenza da zero: il rapporto non si legge, al massimo un raddoppio.
    next = math.min(base + span * harder, base * extendMaxRatio);
  } else {
    next = base + dir * span * harder;
  }
  if (g.unit == GoalUnit.perWeek) next = math.min(next, 7);
  final gr = stepGranularity(g);
  next = roundTo(next, gr);
  if ((next - base) * dir < gr - 1e-9) {
    next = base + dir * gr;
    if (g.unit == GoalUnit.perWeek && next > 7) return null;
  }
  // Pesi, tempi e distanze non scendono a zero o sotto.
  if (g.descending &&
      next <= 0 &&
      g.unit != GoalUnit.eur &&
      g.unit != GoalUnit.custom) {
    return null;
  }
  return next;
}

/// Il nuovo traguardo [target] chiede almeno lo sforzo di [suggested]? Allora
/// e' un livello di maestria.
bool isMasteryTarget(Goal g, double target, double? suggested) {
  if (suggested == null) return false;
  final dir = g.descending ? -1.0 : 1.0;
  return (target - suggested) * dir >= -1e-9;
}

/// Durata stimata del nuovo tratto: quella del tratto concluso, scalata con
/// la distanza da percorrere rispetto al suggerimento. Tra 2 settimane e 10
/// anni.
double extensionHorizon(
    double prevDays, double from, double target, double? suggested) {
  var h = math.max(prevDays, 14.0);
  if (suggested != null && (suggested - from).abs() > 1e-9) {
    h *= (target - from).abs() / (suggested - from).abs();
  }
  return h.clamp(14.0, 3650.0).toDouble();
}
