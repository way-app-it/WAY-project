import '../data/dates.dart';

enum Difficulty { easy, media, hard }

/// Regola del prodotto: LV0-1 facile, LV2-4 media, LV5+ difficile.
/// La difficolta' non si sceglie, si ottiene.
Difficulty difficultyForLevel(int level) {
  if (level <= 1) return Difficulty.easy;
  if (level <= 4) return Difficulty.media;
  return Difficulty.hard;
}

/// Come si registra l'esecuzione: una spunta oppure una quantita'.
enum TaskKind { complete, measure, maintenance, abstinence }

/// Task boostata: meccanica speciale che il wizard classico non offre, si
/// ottiene dagli obiettivi (docs/obiettivi.md, sezione 9).
enum TaskBoost {
  none,

  /// Registra una misura (peso, saldo): punti per averla fatta, non per il
  /// valore; non e' mai "in programma" (fuori dal denominatore).
  reading,

  /// Evento raro (esame superato): come la rilevazione, ma il valore si somma.
  event,

  /// Segnale d'occasione ("sono uscito"): conta solo quando lo segni, i giorni
  /// senza occasione sono neutri (spec 10).
  occasionSignal,

  /// Mantenimento a occasione: valutato solo nei giorni con l'occasione.
  occasion,
}

/// Come cresce il valore di quello che fai oltre la soglia.
enum RewardCurve { linear, exponential }

/// Periodo del dominio: ogni giorno scelto, oppure una volta a settimana.
enum DomainPeriod { daily, weekly }

/// Filtro della Home: cosa mostrare tra le task di oggi.
enum HomeFilter { disponibili, tutte }

/// Finestra oraria nel JSON: i minuti ('startMin'/'endMin') piu' le ore
/// arrotondate ('start'/'end') per chi legge un salvataggio con una versione
/// precedente dell'app.
Map<String, dynamic> windowJson(int startMin, int endMin) => {
      'start': startMin ~/ 60,
      'end': (endMin / 60).ceil(),
      'startMin': startMin,
      'endMin': endMin,
    };

/// Legge un estremo della finestra: i minuti se ci sono, altrimenti le ore
/// dei salvataggi vecchi (x60). null se manca del tutto.
int? windowMinuteFromJson(Map<String, dynamic> j, String key) {
  final m = j['${key}Min'];
  if (m is num) return m.toInt();
  final h = j[key];
  if (h is num) return h.toInt() * 60;
  return null;
}

/// Fine giornata: la finestra puo' chiudere a mezzanotte (24:00).
const int dayEndMin = 24 * 60;

/// Orario di partenza di una task nuova: 06:00-24:00, cosi' chi finisce tardi
/// puo' ancora segnarla.
const int defaultStartMin = 6 * 60;
const int defaultEndMin = dayEndMin;

/// La finestra copre tutta la giornata (00:00-24:00)?
bool isAllDayWindow(int startMin, int endMin) =>
    startMin <= 0 && endMin >= dayEndMin;

/// "Tutto il giorno" si offre solo al mantenimento: li' l'orario conta poco.
/// Complete e number usano la finestra per avvisi e level up anticipato;
/// l'astinenza un orario non ce l'ha.
bool kindAllowsAllDay(TaskKind kind) => kind == TaskKind.maintenance;

/// Finestra dopo il cambio di tipo [from] -> [to]: il "tutto il giorno" scelto
/// col mantenimento non passa ai tipi che non lo offrono (torna 06-24).
({int start, int end}) windowOnKindChange(
        TaskKind from, TaskKind to, int startMin, int endMin) =>
    kindAllowsAllDay(from) &&
            !kindAllowsAllDay(to) &&
            isAllDayWindow(startMin, endMin)
        ? (start: defaultStartMin, end: defaultEndMin)
        : (start: startMin, end: endMin);

/// "HH:MM" di un minuto del giorno (24*60 -> "24:00").
String hhmm(int minute) {
  final h = minute ~/ 60, m = minute % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

class Criterion {
  const Criterion({required this.id, required this.text});

  final String id;
  final String text;

  Criterion copyWith({String? text}) =>
      Criterion(id: id, text: text ?? this.text);

  Map<String, dynamic> toJson() => {'id': id, 'text': text};

  factory Criterion.fromJson(Map<String, dynamic> j) =>
      Criterion(id: j['id'] as String, text: j['text'] as String);
}

/// Giorni e orari di una task legati a una data ([day], dataKey). In
/// [Task.nextSchedule] e' il giorno DA cui valgono, in
/// [Task.scheduleHistory] quello FINO a cui sono valsi (escluso).
class DatedSchedule {
  const DatedSchedule({
    required this.day,
    required this.days,
    required this.startMin,
    required this.endMin,
    required this.windowMinutes,
    this.windowEndMin = 0,
  });

  final String day;
  final List<int> days;
  final int startMin;
  final int endMin;
  final int windowMinutes;
  final int windowEndMin;

  Map<String, dynamic> toJson() => {
        'day': day,
        'days': days,
        ...windowJson(startMin, endMin),
        'windowMinutes': windowMinutes,
        if (windowEndMin > 0) 'windowEndMin': windowEndMin,
      };

  factory DatedSchedule.fromJson(Map<String, dynamic> j) => DatedSchedule(
        day: j['day'] as String,
        days: (j['days'] as List).map((e) => (e as num).toInt()).toList(),
        startMin: windowMinuteFromJson(j, 'start') ?? defaultStartMin,
        endMin: windowMinuteFromJson(j, 'end') ?? defaultEndMin,
        windowMinutes: (j['windowMinutes'] as num?)?.toInt() ?? 120,
        windowEndMin: (j['windowEndMin'] as num?)?.toInt() ?? 0,
      );
}

class Task {
  const Task({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.description,
    required this.days,
    required this.criteria,
    required this.kind,
    required this.reward,
    required this.target,
    this.startMin = 6 * 60,
    this.endMin = 23 * 60,
    this.period = DomainPeriod.daily,
    this.tau = 14,
    this.streakSince,
    this.createdOn,
    this.editableUntil,
    this.dormantSince,
    this.archived = false,
    this.locked = false,
    required this.level,
    this.peakLevel = 0,
    this.triggerId,
    this.windowMinutes = 120,
    this.windowEndMin = 0,
    this.packId,
    this.packSeedKey,
    this.levelHistory = const [],
    this.nextSchedule,
    this.scheduleHistory = const [],
    this.anchorKey,
    this.triggerAnchorKey,
    this.rust = 0,
    this.rustSince,
    this.rustResets = const [],
    this.companionOf,
    this.companionLevel = 0,
    this.boost = TaskBoost.none,
    this.variantOf,
  });

  /// Variante: id della task principale di cui questa e' una variante (stessa
  /// abitudine, pensata per un altro ambiente: es. "Pulizie" di casa e
  /// dell'ufficio). Ogni variante resta una task a se' (livello, ruggine,
  /// storico propri); il legame le mostra insieme nella lista Task e fa valere
  /// una sola variante per volta: quella dell'ambiente attivo ha la priorita'
  /// su quella del nucleo. null = task principale o task senza varianti.
  final String? variantOf;

  bool get isVariant => variantOf != null;

  /// Meccanica speciale (task boostata), vedi [TaskBoost].
  final TaskBoost boost;

  bool get isBoosted => boost != TaskBoost.none;

  /// Rilevazione o evento: si registra dalla schermata dell'obiettivo.
  bool get isRecord => boost == TaskBoost.reading || boost == TaskBoost.event;

  final String id;
  final String name;
  final String iconKey;
  final String description;

  /// Giorni della settimana in cui la task vale, 0 = lunedi'.
  final List<int> days;
  final List<Criterion> criteria;
  final TaskKind kind;
  final RewardCurve reward;

  /// Quantita' che vale il 100% della giornata.
  final double target;

  /// Finestra oraria in MINUTI dal mezzanotte (passo di 5 minuti nella UI):
  /// si apre a [startMin] e chiude a [endMin] (escluso; 24*60 = mezzanotte).
  final int startMin;
  final int endMin;
  final DomainPeriod period;

  /// Astinenza: durata della fase critica (giorni) per la curva a campana.
  final int tau;

  /// Data da cui contare lo streak (azzerata con "Mantieni").
  final DateTime? streakSince;

  /// Nascita della task: prima di questa data non esiste (niente punti/streak).
  final DateTime? createdOn;

  /// Entro questo istante i requisiti si possono ancora correggere
  /// (margine dopo creazione, level up, level down o revisione). Le correzioni
  /// fatte nel margine non lo spostano.
  final DateTime? editableUntil;

  /// Margine per correggere i requisiti.
  static const editMargin = Duration(hours: 12);

  /// Scadenza di un margine che parte adesso.
  static DateTime newEditDeadline() => DateTime.now().add(editMargin);

  /// Impostato quando la task esce dallo scope (core + ambienti): lo streak
  /// si congela a questa data finche' non rientra in scope.
  final DateTime? dormantSince;

  bool get editable =>
      editableUntil != null && DateTime.now().isBefore(editableUntil!);

  /// "Modifica" c'e' solo nel margine; i pack sono immutabili. Nome e icona
  /// passano da "Rinomina", sempre.
  bool get canEditRequirements => editable && !isPackTask;

  /// Task conclusa/archiviata (fuori dallo scope).
  final bool archived;

  /// Consolidata: niente piu' upgrade, lo streak cresce a oltranza.
  final bool locked;

  /// Le task nascono a livello 0 e salgono con la costanza.
  final int level;

  /// Livello massimo mai raggiunto. Sotto il picco il recupero e' scontato
  /// (impalcatura verso terreno gia' conquistato); al picco torna il rigore.
  final int peakLevel;


  /// Codipendenza: id della task-trigger (check o number) da cui dipende il
  /// timeframe. null = task indipendente con timeframe fisso (giorni + orario).
  final String? triggerId;

  /// Durata (minuti) della finestra che si apre al completamento del trigger.
  /// 0 = nessuna durata. Non vale se c'e' una scadenza fissa ([windowEndMin]).
  final int windowMinutes;

  /// Scadenza fissa della finestra (minuto del giorno, escluso come [endMin]):
  /// si apre comunque al completamento del trigger ma chiude sempre a
  /// quest'ora. 0 = nessuna scadenza fissa, vale [windowMinutes].
  final int windowEndMin;

  /// La finestra del trigger ha una fine (durata o scadenza fissa)?
  bool get hasLinkedLimit => windowEndMin > 0 || windowMinutes > 0;

  /// Minuto in cui chiude la finestra aperta al minuto [opened]; null se resta
  /// aperta fino a fine giornata.
  int? linkedCloseMin(int opened) => windowEndMin > 0
      ? windowEndMin
      : (windowMinutes > 0 ? opened + windowMinutes : null);

  /// Identita' di ancora condivisa tra pack (es. 'wake', 'breakfast'): quando
  /// un pack porta un'ancora che esiste gia', riusa quella task invece di
  /// crearne un doppione (risolto una volta, all'applicazione del pack).
  final String? anchorKey;

  /// Ancora attesa ma non ancora presente (es. il pack Mattina vuole 'wake'
  /// prima che arrivi Circadiano). Finche' resta qui la task e' libera; quando
  /// un pack porta l'ancora diventa un triggerId vero e questo campo si svuota.
  final String? triggerAnchorKey;

  bool get isCodependent => triggerId != null;

  /// Ruggine: trascuramento accumulato [0,1]. Cresce in modo asintotico quando
  /// la task viene mancata, si ripara in modo lineare con la costanza. Abbassa
  /// la salute dell'ambiente (tetto della % giornaliera). E' derivata dal log
  /// (fold): editare e salire di livello NON la resettano; la ripuliscono la
  /// review (con o senza level down) e la riattivazione, via [withCleanRust].
  final double rust;

  /// Data da cui il fold della ruggine riparte: impostata dalla review per
  /// dare davvero un foglio pulito (il fold ignora lo storico precedente).
  /// null = fold sulla finestra piena.
  final DateTime? rustSince;

  /// Ripartenze precedenti a [rustSince], dalla piu' vecchia: servono a
  /// ricostruire la ruggine com'era nei giorni passati (i grafici non devono
  /// cambiare quando una review ripulisce la task).
  final List<DateTime> rustResets;

  /// Ruggine azzerata: da [from] in poi il fold riparte da zero.
  Task withCleanRust(DateTime from) => copyWith(
        rust: 0,
        rustSince: from,
        rustResets: [...rustResets, if (rustSince != null) rustSince!],
      );

  /// Codipendenza da un pack: id del pack applicato a cui questa task appartiene
  /// (null = task normale creata dall'utente). Le task di un pack non sono
  /// modificabili/eliminabili singolarmente e hanno upgrade pre-scriptati.
  final String? packId;

  /// Chiave del seed nel blueprint del pack: serve a ritrovare gli upgrade
  /// pre-decisi di questa specifica task.
  final String? packSeedKey;

  bool get isPackTask => packId != null;

  /// Task compagna: nata durante il level up di un'altra task (id qui). Non e'
  /// codipendente, vive per conto suo, ma e' legata al livello [companionLevel]
  /// della principale: se la principale scende sotto quel livello, la
  /// compagna esce dall'ambiente (o dal Core). Finche' e' legata, la
  /// principale puo' salire ancora solo se la compagna e' in buona salute.
  final String? companionOf;
  final int companionLevel;

  bool get isCompanion => companionOf != null;

  /// Storico degli stati dei livelli inferiori: a ogni upgrade viene impilato
  /// uno snapshot della configurazione PRE-upgrade (criteri, tipo, target,
  /// giorni, orario, periodo, finestra). Il level down lo ripristina.
  final List<Map<String, dynamic>> levelHistory;

  /// Giorni e orari gia' scelti ma non ancora in vigore, salvati dalle versioni
  /// che li lasciavano cambiare fuori dal margine. [days], [startMin], [endMin] e
  /// [windowMinutes] e [windowEndMin] restano quelli di oggi. null = nessuna modifica in attesa.
  final DatedSchedule? nextSchedule;

  /// Giorni e orari passati, dal piu' vecchio: tengono fermo lo storico quando
  /// cambiano senza un level up.
  final List<DatedSchedule> scheduleHistory;

  Difficulty get difficulty => difficultyForLevel(level);

  /// Livello da mostrare. null per l'astinenza: non sale di livello e il suo
  /// colore segue la campana ([SabusScoring.difficultyOf]), non il livello.
  int? get shownLevel => kind == TaskKind.abstinence ? null : level;

  bool activeOn(DateTime day) => days.contains(Dates.weekdayIndex(day));

  Task copyWith({
    String? name,
    String? iconKey,
    String? description,
    List<int>? days,
    List<Criterion>? criteria,
    TaskKind? kind,
    RewardCurve? reward,
    double? target,
    int? startMin,
    int? endMin,
    DomainPeriod? period,
    int? tau,
    DateTime? streakSince,
    DateTime? createdOn,
    DateTime? editableUntil,
    DateTime? dormantSince,
    bool clearDormant = false,
    bool? archived,
    bool? locked,
    int? level,
    int? peakLevel,
    String? triggerId,
    bool clearTrigger = false,
    int? windowMinutes,
    int? windowEndMin,
    String? packId,
    String? packSeedKey,
    bool clearPack = false,
    List<Map<String, dynamic>>? levelHistory,
    DatedSchedule? nextSchedule,
    bool clearNextSchedule = false,
    List<DatedSchedule>? scheduleHistory,
    String? anchorKey,
    String? triggerAnchorKey,
    double? rust,
    DateTime? rustSince,
    bool clearRustSince = false,
    List<DateTime>? rustResets,
    String? companionOf,
    int? companionLevel,
    bool clearCompanion = false,
    TaskBoost? boost,
    String? variantOf,
    bool clearVariant = false,
  }) {
    return Task(
      id: id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      description: description ?? this.description,
      days: days ?? this.days,
      criteria: criteria ?? this.criteria,
      kind: kind ?? this.kind,
      reward: reward ?? this.reward,
      target: target ?? this.target,
      startMin: startMin ?? this.startMin,
      endMin: endMin ?? this.endMin,
      period: period ?? this.period,
      tau: tau ?? this.tau,
      streakSince: streakSince ?? this.streakSince,
      createdOn: createdOn ?? this.createdOn,
      editableUntil: editableUntil ?? this.editableUntil,
      dormantSince:
          clearDormant ? null : (dormantSince ?? this.dormantSince),
      archived: archived ?? this.archived,
      locked: locked ?? this.locked,
      level: level ?? this.level,
      peakLevel: peakLevel ?? this.peakLevel,
      triggerId: clearTrigger ? null : (triggerId ?? this.triggerId),
      triggerAnchorKey:
          clearTrigger ? null : (triggerAnchorKey ?? this.triggerAnchorKey),
      anchorKey: anchorKey ?? this.anchorKey,
      windowMinutes: windowMinutes ?? this.windowMinutes,
      windowEndMin: windowEndMin ?? this.windowEndMin,
      packId: clearPack ? null : (packId ?? this.packId),
      packSeedKey: packSeedKey ?? this.packSeedKey,
      levelHistory: levelHistory ?? this.levelHistory,
      nextSchedule:
          clearNextSchedule ? null : (nextSchedule ?? this.nextSchedule),
      scheduleHistory: scheduleHistory ?? this.scheduleHistory,
      rust: rust ?? this.rust,
      rustSince: clearRustSince ? null : (rustSince ?? this.rustSince),
      rustResets: rustResets ?? this.rustResets,
      companionOf: clearCompanion ? null : (companionOf ?? this.companionOf),
      companionLevel:
          clearCompanion ? 0 : (companionLevel ?? this.companionLevel),
      boost: boost ?? this.boost,
      variantOf: clearVariant ? null : (variantOf ?? this.variantOf),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'iconKey': iconKey,
        'description': description,
        'locked': locked,
        'days': days,
        'criteria': criteria.map((c) => c.toJson()).toList(),
        'kind': kind.name,
        'reward': reward.name,
        'target': target,
        ...windowJson(startMin, endMin),
        'period': period.name,
        'tau': tau,
        'streakSince': streakSince?.toIso8601String(),
        'createdOn': createdOn?.toIso8601String(),
        'editableUntil': editableUntil?.toIso8601String(),
        'dormantSince': dormantSince?.toIso8601String(),
        'archived': archived,
        'level': level,
        'peakLevel': peakLevel,
        'triggerId': triggerId,
        'windowMinutes': windowMinutes,
        if (windowEndMin > 0) 'windowEndMin': windowEndMin,
        'packId': packId,
        'packSeedKey': packSeedKey,
        'levelHistory': levelHistory,
        if (nextSchedule != null) 'nextSchedule': nextSchedule!.toJson(),
        if (scheduleHistory.isNotEmpty)
          'scheduleHistory': [for (final s in scheduleHistory) s.toJson()],
        'anchorKey': anchorKey,
        'triggerAnchorKey': triggerAnchorKey,
        'rust': rust,
        'rustSince': rustSince?.toIso8601String(),
        'rustResets': [for (final d in rustResets) d.toIso8601String()],
        'companionOf': companionOf,
        'companionLevel': companionLevel,
        if (boost != TaskBoost.none) 'boost': boost.name,
        if (variantOf != null) 'variantOf': variantOf,
      };

  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as String,
        name: j['name'] as String,
        iconKey: j['iconKey'] as String? ?? 'book',
        description: j['description'] as String? ?? '',
        days: (j['days'] as List<dynamic>? ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        criteria: (j['criteria'] as List<dynamic>? ?? const [])
            .map((e) => Criterion.fromJson(e as Map<String, dynamic>))
            .toList(),
        kind: TaskKind.values.firstWhere(
          (k) => k.name == j['kind'],
          orElse: () => TaskKind.complete,
        ),
        reward: RewardCurve.values.firstWhere(
          (r) => r.name == j['reward'],
          orElse: () => RewardCurve.linear,
        ),
        target: (j['target'] as num?)?.toDouble() ?? 1,
        startMin: windowMinuteFromJson(j, 'start') ?? 6 * 60,
        endMin: windowMinuteFromJson(j, 'end') ?? 23 * 60,
        period: DomainPeriod.values.firstWhere(
          (p) => p.name == j['period'],
          orElse: () => DomainPeriod.daily,
        ),
        tau: (j['tau'] as num?)?.toInt() ?? 14,
        streakSince: j['streakSince'] != null
            ? DateTime.parse(j['streakSince'] as String)
            : null,
        editableUntil: j['editableUntil'] != null
            ? DateTime.parse(j['editableUntil'] as String)
            : null,
        dormantSince: j['dormantSince'] != null
            ? DateTime.parse(j['dormantSince'] as String)
            : null,
        createdOn: j['createdOn'] != null
            ? DateTime.parse(j['createdOn'] as String)
            : null,
        archived: j['archived'] == true,
        locked: j['locked'] == true,
        level: (j['level'] as num?)?.toInt() ?? 0,
        peakLevel: (j['peakLevel'] as num?)?.toInt() ??
            (j['level'] as num?)?.toInt() ??
            0,
        triggerId: j['triggerId'] as String?,
        windowMinutes: (j['windowMinutes'] as num?)?.toInt() ?? 120,
        windowEndMin: (j['windowEndMin'] as num?)?.toInt() ?? 0,
        packId: j['packId'] as String?,
        packSeedKey: j['packSeedKey'] as String?,
        levelHistory: (j['levelHistory'] as List<dynamic>? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
        nextSchedule: j['nextSchedule'] != null
            ? DatedSchedule.fromJson(
                Map<String, dynamic>.from(j['nextSchedule'] as Map))
            : null,
        scheduleHistory: [
          for (final e in j['scheduleHistory'] as List<dynamic>? ?? const [])
            DatedSchedule.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        anchorKey: j['anchorKey'] as String?,
        triggerAnchorKey: j['triggerAnchorKey'] as String?,
        rust: (j['rust'] as num?)?.toDouble() ?? 0,
        rustSince: j['rustSince'] != null
            ? DateTime.parse(j['rustSince'] as String)
            : null,
        rustResets: [
          for (final d in j['rustResets'] as List? ?? const [])
            DateTime.parse(d as String),
        ],
        companionOf: j['companionOf'] as String?,
        companionLevel: (j['companionLevel'] as num?)?.toInt() ?? 0,
        boost: TaskBoost.values.firstWhere(
          (b) => b.name == j['boost'],
          orElse: () => TaskBoost.none,
        ),
        variantOf: j['variantOf'] as String?,
      );

  // --- Storico livelli ------------------------------------------------------

  /// Fotografa la configurazione che definisce il livello attuale. [until] e'
  /// il giorno dell'upgrade che la sostituisce: i giorni PRIMA di quella data
  /// vanno valutati con questa configurazione (target, tipo, giorni), non con
  /// quella nuova.
  Map<String, dynamic> levelSnapshot({DateTime? until}) => {
        'criteria': criteria.map((c) => c.toJson()).toList(),
        'kind': kind.name,
        'target': target,
        'days': days,
        ...windowJson(startMin, endMin),
        'period': period.name,
        'windowMinutes': windowMinutes,
        if (windowEndMin > 0) 'windowEndMin': windowEndMin,
        if (until != null) 'until': Dates.key(until),
      };

  /// Ripristina la configurazione di uno snapshot (level down, storico).
  Task restoredFrom(Map<String, dynamic> s) => copyWith(
        criteria: (s['criteria'] as List)
            .map((j) => Criterion.fromJson(Map<String, dynamic>.from(j as Map)))
            .toList(),
        kind: TaskKind.values.byName(s['kind'] as String),
        target: (s['target'] as num).toDouble(),
        days: (s['days'] as List).map((e) => (e as num).toInt()).toList(),
        startMin: windowMinuteFromJson(s, 'start') ?? startMin,
        endMin: windowMinuteFromJson(s, 'end') ?? endMin,
        period: DomainPeriod.values.byName(s['period'] as String),
        windowMinutes: (s['windowMinutes'] as num).toInt(),
        windowEndMin: (s['windowEndMin'] as num?)?.toInt() ?? 0,
      );

  /// Data (chiave) da cui lo snapshot [i] non vale piu'. Gli snapshot salvati
  /// prima che la data venisse registrata non ce l'hanno: per l'ultimo si
  /// ricava ([_lastLevelUpKey]), per gli altri non si puo' sapere e restano
  /// fuori dalla valutazione storica.
  String? _snapshotUntil(int i) {
    final u = levelHistory[i]['until'];
    if (u is String) return u;
    return i == levelHistory.length - 1 ? _lastLevelUpKey : null;
  }

  /// Giorno dell'ultimo level up quando lo snapshot non lo dice. L'upgrade
  /// porta [streakSince] a quel giorno, ma dopo anche una review lo sposta in
  /// avanti; [editableUntil] invece lo tocca solo il cambio di livello (12 ore
  /// dopo). Vale il piu' vecchio dei due.
  String? get _lastLevelUpKey {
    final since = streakSince == null ? null : Dates.key(streakSince!);
    final edit = editableUntil == null
        ? null
        : Dates.key(editableUntil!.subtract(const Duration(hours: 12)));
    if (since == null || edit == null) return since;
    return edit.compareTo(since) < 0 ? edit : since;
  }

  /// Configurazione valida in [day]: se il giorno precede un upgrade, quella
  /// del livello di allora. Cosi' alzare il target non riscrive la storia
  /// (i giorni a 5 restano riusciti anche dopo il passaggio a 6). Lo stesso
  /// vale per giorni e orari cambiati senza level up ([scheduleHistory]) e per
  /// quelli che entreranno in vigore ([nextSchedule]).
  Task configOn(DateTime day) {
    if (levelHistory.isEmpty &&
        scheduleHistory.isEmpty &&
        nextSchedule == null) {
      return this;
    }
    final k = Dates.key(day);
    final next = nextSchedule;
    if (next != null && k.compareTo(next.day) >= 0) return _withSchedule(next);
    final i = configIndexOn(day);
    final current = i == levelHistory.length;
    final config = current ? this : restoredFrom(levelHistory[i]);
    for (final s in scheduleHistory) {
      if (k.compareTo(s.day) >= 0) continue;
      // Un level up arrivato prima del cambio: i giorni di allora sono gia'
      // nello snapshot del livello.
      final replaced = !current && _snapshotUntil(i)!.compareTo(s.day) < 0;
      return replaced ? config : config._withSchedule(s);
    }
    return config;
  }

  Task _withSchedule(DatedSchedule s) => copyWith(
        days: s.days,
        startMin: s.startMin,
        endMin: s.endMin,
        windowMinutes: s.windowMinutes,
        windowEndMin: s.windowEndMin,
      );

  /// [nextSchedule] entra in vigore se il suo giorno e' arrivato; quello che
  /// sostituisce passa nello storico.
  Task withScheduleDue(DateTime today) {
    final next = nextSchedule;
    if (next == null || Dates.key(today).compareTo(next.day) < 0) return this;
    return _withSchedule(next).copyWith(
      clearNextSchedule: true,
      scheduleHistory: [
        ...scheduleHistory,
        DatedSchedule(
          day: next.day,
          days: days,
          startMin: startMin,
          endMin: endMin,
          windowMinutes: windowMinutes,
          windowEndMin: windowEndMin,
        ),
      ],
    );
  }

  /// Indice della configurazione valida in [day] nella pila dei livelli:
  /// 0..levelHistory.length-1 = snapshot storici, levelHistory.length = la
  /// configurazione attuale. Stessa logica di [configOn].
  int configIndexOn(DateTime day) {
    if (levelHistory.isEmpty) return 0;
    final k = Dates.key(day);
    final last = _snapshotUntil(levelHistory.length - 1);
    if (last == null || k.compareTo(last) >= 0) return levelHistory.length;
    for (var i = 0; i < levelHistory.length; i++) {
      final u = _snapshotUntil(i);
      if (u != null && k.compareTo(u) < 0) return i;
    }
    return levelHistory.length;
  }

  /// Anzianita' (in livelli) di ogni requisito della configurazione valida in
  /// [day]: 0 = introdotto proprio a quel livello, n = presente senza
  /// interruzioni negli n livelli precedenti. I requisiti si riconoscono dal
  /// testo (l'upgrade li rigenera con id nuovi), ignorando maiuscole e spazi.
  List<int> criteriaAgeOn(DateTime day) {
    final k = configIndexOn(day);
    String norm(String s) => s.trim().toLowerCase();
    Set<String> textsAt(int i) => i == levelHistory.length
        ? {for (final c in criteria) norm(c.text)}
        : {
            for (final j in (levelHistory[i]['criteria'] as List? ?? const []))
              norm(((j as Map)['text'] as String?) ?? ''),
          };
    final cur = k == levelHistory.length ? this : restoredFrom(levelHistory[k]);
    return [
      for (final c in cur.criteria)
        () {
          final t = norm(c.text);
          var age = 0;
          for (var i = k - 1; i >= 0 && textsAt(i).contains(t); i--) {
            age++;
          }
          return age;
        }(),
    ];
  }

  /// Configurazione sostituita proprio in [day] (il giorno dell'upgrade), se
  /// c'e'. Quel giorno resta riuscito anche se raggiunto col vecchio target.
  Task? replacedOn(DateTime day) {
    if (levelHistory.isEmpty) return null;
    final k = Dates.key(day);
    for (var i = levelHistory.length - 1; i >= 0; i--) {
      if (_snapshotUntil(i) == k) return restoredFrom(levelHistory[i]);
    }
    return null;
  }
}

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.glyphKey,
    required this.description,
    required this.useCore,
    required this.taskIds,
  });

  final String id;
  final String name;
  final String glyphKey;
  final String description;

  /// Se vero le task del nucleo sono gia' dentro, implicitamente.
  final bool useCore;
  final List<String> taskIds;

  Place copyWith({
    String? name,
    String? glyphKey,
    String? description,
    bool? useCore,
    List<String>? taskIds,
  }) {
    return Place(
      id: id,
      name: name ?? this.name,
      glyphKey: glyphKey ?? this.glyphKey,
      description: description ?? this.description,
      useCore: useCore ?? this.useCore,
      taskIds: taskIds ?? this.taskIds,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'glyphKey': glyphKey,
        'description': description,
        'useCore': useCore,
        'taskIds': taskIds,
      };

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        id: j['id'] as String,
        name: j['name'] as String,
        glyphKey: j['glyphKey'] as String? ?? 'pin',
        description: j['description'] as String? ?? '',
        useCore: j['useCore'] as bool? ?? true,
        taskIds: (j['taskIds'] as List<dynamic>? ?? const [])
            .map((e) => e as String)
            .toList(),
      );
}
