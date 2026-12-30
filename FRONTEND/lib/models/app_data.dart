import '../data/dates.dart';
import 'goals.dart';
import 'models.dart';

enum TrendRange { week, month, year }

extension TrendRangeLabel on TrendRange {
  String get label => switch (this) {
        TrendRange.week => '7 giorni',
        TrendRange.month => '30 giorni',
        TrendRange.year => '12 mesi',
      };
}

/// Le due modalita' del prototipo: la demo gia' popolata e la
/// configurazione da zero, ciascuna con il proprio archivio.
enum PrototypeMode { proxy, zero }

/// Tappe del primo utilizzo. Sono uno stato salvato, non un contatore in
/// memoria: se l'utente chiude l'app a meta' tutorial, riprende da li'.
enum OnboardingStage {
  welcome, // onboarding a schermo intero (promessa -> pack -> promemoria)
  done,
}

class OnboardingState {
  const OnboardingState({required this.stage});

  final OnboardingStage stage;

  static const start = OnboardingState(stage: OnboardingStage.welcome);
  static const finished = OnboardingState(stage: OnboardingStage.done);

  bool get active => stage != OnboardingStage.done;

  OnboardingState copyWith({OnboardingStage? stage}) =>
      OnboardingState(stage: stage ?? this.stage);

  Map<String, dynamic> toJson() => {'stage': stage.name};

  /// Le tappe del vecchio tour guidato (taskIntro, placeWizard, ...) non
  /// esistono piu': chi le aveva salvate risulta onboarding concluso.
  factory OnboardingState.fromJson(Map<String, dynamic> j) => OnboardingState(
        stage: OnboardingStage.values.firstWhere(
          (s) => s.name == j['stage'],
          orElse: () => OnboardingStage.done,
        ),
      );
}

/// Stato completo dell'app. Immutabile: ogni modifica passa da copyWith,
/// cosi' Riverpod sa sempre quando ridisegnare.
class AppData {
  const AppData({
    required this.tasks,
    required this.coreIds,
    required this.places,
    required this.activePlaceId,
    required this.log,
    required this.range,
    required this.onboarding,
    this.ledger = const {},
    this.ledgerPct = const {},
    this.reviewed = const {},
    this.hiddenDay = '',
    this.hidden = const [],
    this.presentDays = const {},
    this.doneAt = const {},
    this.pausedPackIds = const {},
    this.scopeDays = const {},
    this.scopeLast = const {},
    this.placeLast = const {},
    this.ledgerBonus = const {},
    this.goals = const [],
    this.pauses = const [],
    this.badges = const {},
    this.recapSeenWeek = '',
    this.wrappedSeen = const {},
    this.variantHintsDismissed = const {},
  });

  /// Suggerimenti di varianti scartati: chiavi nome+icona (vedi
  /// [variantSuggestions]) che l'utente non vuole unire.
  final Set<String> variantHintsDismissed;

  /// Obiettivi: oggetti liberi con unita', rilevazioni e task collegate.
  final List<Goal> goals;

  /// Congelamenti automatici per inattivita': i giorni dentro sono assenti
  /// per lo scoring, anche se l'app e' stata aperta.
  final List<AppPause> pauses;

  /// Badge ottenuti: id -> dataKey (spec 17). Non si perdono mai.
  final Map<String, String> badges;

  /// Lunedi' (dataKey) della settimana il cui riepilogo e' gia' stato visto.
  final String recapSeenWeek;

  /// Wrapped gia' aperti: chiavi del periodo ('2026-11' mese, '2026' anno).
  /// Il pallino del profilo resta acceso finche' l'ultimo non e' qui.
  final Set<String> wrappedSeen;

  final List<Task> tasks;

  /// Le task della Core Session, attive in ogni ambiente che la tiene accesa.
  final List<String> coreIds;
  final List<Place> places;

  /// Un solo ambiente per volta puo' stare nell'hub.
  final String? activePlaceId;

  /// dataKey -> (taskId -> quantita' registrata quel giorno).
  final Map<String, Map<String, double>> log;
  final TrendRange range;
  final OnboardingState onboarding;

  /// dataKey -> punti sigillati del giorno (consolidati / rivisti).
  final Map<String, double> ledger;

  /// dataKey -> percentuale Sabus SIGILLATA del giorno (congelata, non si
  /// ricalcola piu' col passare degli upgrade/bonus).
  final Map<String, int> ledgerPct;

  /// dataKey dei giorni gia' rivisti (una review per giorno).
  final Set<String> reviewed;

  /// Task nascoste manualmente (swipe) e il giorno a cui si riferiscono.
  final String hiddenDay;
  final List<String> hidden;

  /// dataKey dei giorni in cui l'utente era PRESENTE (ha interagito).
  /// I giorni assenti sono neutri: lo scoring li congela (freeze), cosi'
  /// l'app non genera dati non reali mentre l'utente non la usa.
  final Set<String> presentDays;

  /// dataKey -> (taskId -> minuto del giorno in cui la task e' stata completata).
  /// Serve alla codipendenza: da quando si e' aperta la finestra del trigger.
  /// Registrato solo per complete/measure (le uniche che fanno da trigger).
  final Map<String, Map<String, int>> doneAt;

  /// Pack applicati ma SOSPESI (toggle off): le loro task restano salvate ma
  /// escono dallo scope (lo streak si congela, come la dormienza).
  final Set<String> pausedPackIds;

  /// dataKey -> id delle task che quel giorno sono state IN SCOPE (ambiente
  /// attivo, Core, pack) almeno per un momento. Serve alla ruggine: una task di
  /// un ambiente in cui non sei stato non e' un'occorrenza mancata. I giorni
  /// senza registrazione (salvataggi vecchi) valgono come "in scope".
  final Map<String, List<String>> scopeDays;

  /// dataKey -> id delle task in scope all'ULTIMO salvataggio di quel giorno
  /// (lo scope con cui la giornata si e' chiusa). E' lo scope con cui si
  /// calcolano punti, bonus e ruggine dei giorni passati: cambiare ambiente
  /// oggi non riscrive la storia.
  final Map<String, List<String>> scopeLast;

  /// dataKey -> id dell'ambiente attivo all'ULTIMO salvataggio di quel giorno
  /// ('' = nessun ambiente). Serve ai grafici: un cambio d'ambiente da un
  /// giorno all'altro viene segnato, cosi' un salto nel trend ha un contesto.
  /// I giorni senza registrazione (salvataggi vecchi) non segnano nulla.
  final Map<String, String> placeLast;

  /// dataKey -> bonus effettivo SIGILLATO del giorno (frazione), come
  /// [ledgerPct]: un giorno passato non si ricalcola piu' (ambiente, livelli,
  /// ruggine di oggi). Solo per i giorni con punti previsti.
  final Map<String, double> ledgerBonus;

  /// Collega le ancore condivise tra pack, una volta per tutte:
  /// - se piu' task portano lo stesso anchorKey ne resta una (quella scelta in
  ///   passato come primaria, se c'e', altrimenti la prima attiva) e chi
  ///   dipendeva dalle altre passa a lei;
  /// - ogni task in attesa di un'ancora (triggerAnchorKey) la aggancia come
  ///   triggerId appena l'ancora esiste.
  /// Serve all'applicazione di un pack e a migrare i salvataggi vecchi, dove
  /// l'ancora si risolveva a ogni lettura.
  AppData linkAnchors({Map<String, String> primary = const {}}) {
    bool live(Task t) =>
        !t.archived && (t.packId == null || !pausedPackIds.contains(t.packId));
    final byKey = <String, List<Task>>{};
    for (final t in tasks) {
      if (t.anchorKey != null && !t.archived) {
        byKey.putIfAbsent(t.anchorKey!, () => []).add(t);
      }
    }
    final keeper = <String, String>{}; // anchorKey -> id
    final dropped = <String, String>{}; // id doppione -> id tenuto
    byKey.forEach((key, list) {
      final chosen = list.where((t) => t.id == primary[key] && live(t));
      final keep = chosen.isNotEmpty
          ? chosen.first
          : list.firstWhere(live, orElse: () => list.first);
      keeper[key] = keep.id;
      for (final t in list) {
        if (t.id != keep.id) dropped[t.id] = keep.id;
      }
    });
    var changed = dropped.isNotEmpty;
    final next = <Task>[];
    for (final t in tasks) {
      if (dropped.containsKey(t.id)) continue;
      var u = t;
      if (u.triggerId != null && dropped.containsKey(u.triggerId)) {
        u = u.copyWith(triggerId: dropped[u.triggerId]);
      }
      final waiting = u.triggerAnchorKey;
      if (waiting != null && keeper[waiting] != null && keeper[waiting] != u.id) {
        u = u.copyWith(clearTrigger: true).copyWith(triggerId: keeper[waiting]);
      }
      if (!identical(u, t)) changed = true;
      next.add(u);
    }
    if (!changed) return this;
    return copyWith(
      tasks: next,
      coreIds: coreIds.where((id) => !dropped.containsKey(id)).toList(),
    );
  }

  AppData copyWith({
    List<Task>? tasks,
    List<String>? coreIds,
    List<Place>? places,
    String? activePlaceId,
    bool clearActivePlace = false,
    Map<String, Map<String, double>>? log,
    TrendRange? range,
    OnboardingState? onboarding,
    Map<String, double>? ledger,
    Map<String, int>? ledgerPct,
    Set<String>? reviewed,
    String? hiddenDay,
    List<String>? hidden,
    Set<String>? presentDays,
    Map<String, Map<String, int>>? doneAt,
    Set<String>? pausedPackIds,
    Map<String, List<String>>? scopeDays,
    Map<String, List<String>>? scopeLast,
    Map<String, String>? placeLast,
    Map<String, double>? ledgerBonus,
    List<Goal>? goals,
    List<AppPause>? pauses,
    Map<String, String>? badges,
    String? recapSeenWeek,
    Set<String>? wrappedSeen,
    Set<String>? variantHintsDismissed,
  }) {
    return AppData(
      tasks: tasks ?? this.tasks,
      coreIds: coreIds ?? this.coreIds,
      places: places ?? this.places,
      activePlaceId:
          clearActivePlace ? null : (activePlaceId ?? this.activePlaceId),
      log: log ?? this.log,
      range: range ?? this.range,
      onboarding: onboarding ?? this.onboarding,
      ledger: ledger ?? this.ledger,
      ledgerPct: ledgerPct ?? this.ledgerPct,
      reviewed: reviewed ?? this.reviewed,
      hiddenDay: hiddenDay ?? this.hiddenDay,
      hidden: hidden ?? this.hidden,
      presentDays: presentDays ?? this.presentDays,
      doneAt: doneAt ?? this.doneAt,
      pausedPackIds: pausedPackIds ?? this.pausedPackIds,
      scopeDays: scopeDays ?? this.scopeDays,
      scopeLast: scopeLast ?? this.scopeLast,
      placeLast: placeLast ?? this.placeLast,
      ledgerBonus: ledgerBonus ?? this.ledgerBonus,
      goals: goals ?? this.goals,
      pauses: pauses ?? this.pauses,
      badges: badges ?? this.badges,
      recapSeenWeek: recapSeenWeek ?? this.recapSeenWeek,
      wrappedSeen: wrappedSeen ?? this.wrappedSeen,
      variantHintsDismissed:
          variantHintsDismissed ?? this.variantHintsDismissed,
    );
  }

  Map<String, dynamic> toJson() => {
        'tasks': tasks.map((t) => t.toJson()).toList(),
        'coreIds': coreIds,
        'places': places.map((p) => p.toJson()).toList(),
        'activePlaceId': activePlaceId,
        'log': log.map(
          (day, values) => MapEntry(day, values.map((k, v) => MapEntry(k, v))),
        ),
        'range': range.name,
        'onboarding': onboarding.toJson(),
        'ledger': ledger,
        'ledgerPct': ledgerPct,
        'reviewed': reviewed.toList(),
        'hiddenDay': hiddenDay,
        'hidden': hidden,
        'presentDays': presentDays.toList(),
        'doneAt': doneAt.map(
          (day, m) => MapEntry(day, m.map((k, v) => MapEntry(k, v))),
        ),
        'pausedPackIds': pausedPackIds.toList(),
        'scopeDays': scopeDays,
        'scopeLast': scopeLast,
        'placeLast': placeLast,
        'ledgerBonus': ledgerBonus,
        'goals': goals.map((g) => g.toJson()).toList(),
        'pauses': pauses.map((p) => p.toJson()).toList(),
        'badges': badges,
        'recapSeenWeek': recapSeenWeek,
        'wrappedSeen': wrappedSeen.toList(),
        if (variantHintsDismissed.isNotEmpty)
          'variantHintsDismissed': variantHintsDismissed.toList(),
      };

  factory AppData.fromJson(Map<String, dynamic> j) {
    final rawLog = (j['log'] as Map<String, dynamic>? ?? const {});
    // Obiettivi v1: le task degli alberi erano task di pack 'goal:<modello>'.
    // Nella v2 diventano task normali nella Core, collegate al loro obiettivo.
    final legacyGoalTasks = <String, List<String>>{}; // packId -> task ids
    final rawTasks = [
      for (final e in (j['tasks'] as List<dynamic>? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ];
    for (final t in rawTasks) {
      final pid = t['packId'] as String?;
      if (pid != null && pid.startsWith('goal:')) {
        legacyGoalTasks.putIfAbsent(pid, () => []).add(t['id'] as String);
        t['packId'] = null;
        t['packSeedKey'] = null;
      }
    }
    final legacyIds = legacyGoalTasks.values.expand((x) => x).toList();
    final rawGoals = [
      for (final e in (j['goals'] as List<dynamic>? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ];
    for (final g in rawGoals) {
      final tpl = g['templateId'] as String?;
      if (tpl != null && g['taskIds'] == null) {
        g['taskIds'] = legacyGoalTasks['goal:$tpl'] ?? const <String>[];
      }
    }
    final rawCore = (j['coreIds'] as List<dynamic>? ?? const [])
        .map((e) => e as String)
        .toList();
    return AppData(
      tasks: rawTasks.map(Task.fromJson).toList(),
      coreIds: [
        ...rawCore,
        for (final id in legacyIds)
          if (!rawCore.contains(id)) id,
      ],
      places: (j['places'] as List<dynamic>? ?? const [])
          .map((e) => Place.fromJson(e as Map<String, dynamic>))
          .toList(),
      activePlaceId: j['activePlaceId'] as String?,
      log: rawLog.map(
        (day, values) => MapEntry(
          day,
          (values as Map<String, dynamic>)
              .map((k, v) => MapEntry(k, (v as num).toDouble())),
        ),
      ),
      range: TrendRange.values.firstWhere(
        (r) => r.name == j['range'],
        orElse: () => TrendRange.week,
      ),
      onboarding: j['onboarding'] == null
          ? OnboardingState.finished
          : OnboardingState.fromJson(j['onboarding'] as Map<String, dynamic>),
      ledger: (j['ledger'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, (v as num).toDouble())),
      ledgerPct: (j['ledgerPct'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, (v as num).toInt())),
      reviewed: ((j['reviewed'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toSet()),
      hiddenDay: j['hiddenDay'] as String? ?? '',
      hidden: ((j['hidden'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList()),
      presentDays: ((j['presentDays'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toSet()),
      doneAt: (j['doneAt'] as Map<String, dynamic>? ?? const {}).map(
        (day, m) => MapEntry(
          day,
          (m as Map<String, dynamic>)
              .map((k, v) => MapEntry(k, (v as num).toInt())),
        ),
      ),
      pausedPackIds: ((j['pausedPackIds'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .where((id) => !id.startsWith('goal:'))
          .toSet()),
      scopeDays: (j['scopeDays'] as Map<String, dynamic>? ?? const {}).map(
        (day, ids) => MapEntry(
            day, (ids as List<dynamic>).map((e) => e as String).toList()),
      ),
      scopeLast: (j['scopeLast'] as Map<String, dynamic>? ?? const {}).map(
        (day, ids) => MapEntry(
            day, (ids as List<dynamic>).map((e) => e as String).toList()),
      ),
      placeLast: (j['placeLast'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, v as String)),
      ledgerBonus: (j['ledgerBonus'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, (v as num).toDouble())),
      goals: rawGoals.map(Goal.fromJson).toList(),
      pauses: (j['pauses'] as List<dynamic>? ?? const [])
          .map((e) => AppPause.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      badges: (j['badges'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, v as String)),
      recapSeenWeek: j['recapSeenWeek'] as String? ?? '',
      wrappedSeen: ((j['wrappedSeen'] as List<dynamic>? ?? const [])
          .map((e) => e as String)).toSet(),
      variantHintsDismissed:
          ((j['variantHintsDismissed'] as List<dynamic>? ?? const [])
              .map((e) => e as String)).toSet(),
    ).linkAnchors(
      // Scelte di primaria dei salvataggi vecchi: decidono quale doppione resta.
      primary: (j['anchorPrimary'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, v as String)),
    );
  }
}

/// Tutte le letture derivate stanno qui: nessuna schermata ricalcola a
/// modo suo, e la regola del prodotto vive in un posto solo.
extension AppStats on AppData {
  /// Fa entrare in vigore i giorni e gli orari il cui giorno e' arrivato
  /// ([Task.nextSchedule]).
  AppData withSchedulesDue() {
    final today = Dates.today();
    final next = [for (final t in tasks) t.withScheduleDue(today)];
    for (var i = 0; i < next.length; i++) {
      if (!identical(next[i], tasks[i])) return copyWith(tasks: next);
    }
    return this;
  }

  /// C'e' la giornata di ieri da rivedere (non ancora rivista)?
  bool get reviewAvailable {
    final y = Dates.addDays(Dates.today(), -1);
    if (reviewed.contains(Dates.key(y))) return false;
    return tasksFor(y).isNotEmpty;
  }

  Task? taskById(String id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  Place? get activePlace {
    if (activePlaceId == null) return null;
    for (final p in places) {
      if (p.id == activePlaceId) return p;
    }
    return null;
  }

  bool isCore(String taskId) => coreIds.contains(taskId);

  /// Le task in carico nell'ambiente attivo, nucleo incluso quando previsto.
  /// Senza ambiente attivo resta solo la Core Session. Di ogni abitudine c'e'
  /// al massimo una variante, vedi [_onePerHabit]; una del nucleo gia' svolta
  /// oggi con un'altra variante lascia il posto a quella, vedi [doneInsteadOf].
  /// [day] futuro: lo scope che ci sara' quel giorno restando in questo
  /// ambiente (cio' che hai gia' fatto oggi li' non conta).
  List<Task> tasksInScope([DateTime? day]) {
    final place = activePlace;
    final isToday = day == null || Dates.sameDay(day, Dates.today());
    final ids = place == null
        ? _onePerHabit(const [], coreIds, day)
        : _onePerHabit(place.taskIds, place.useCore ? coreIds : const [], day);
    final own = {...?place?.taskIds};
    final scoped = <Task>[];
    for (final id in ids) {
      final t = taskById(id);
      if (t == null) continue;
      scoped.add(own.contains(id) || !isToday ? t : doneInsteadOf(t) ?? t);
    }
    // Le task dei pack applicati (non sospesi) stanno SEMPRE in scope, sopra
    // l'ambiente attivo: un pack e' una routine che porti con te ovunque.
    for (final t in tasks) {
      if (t.packId != null && !pausedPackIds.contains(t.packId)) {
        if (!scoped.any((x) => x.id == t.id)) scoped.add(t);
      }
    }
    // Un'ancora condivisa resta in scope finche' qualcuno in scope dipende da
    // lei, anche se il suo pack e' sospeso (es. Circadiano in pausa ma la
    // Sveglia serve ancora al pack Mattina).
    for (var i = 0; i < scoped.length; i++) {
      final trig = scoped[i].triggerId;
      if (trig == null || scoped.any((x) => x.id == trig)) continue;
      final tt = taskById(trig);
      if (tt != null && tt.packId != null && !tt.archived) scoped.add(tt);
    }
    return List<Task>.unmodifiable(scoped);
  }

  /// Id dei pack attualmente applicati (hanno almeno una task installata).
  Set<String> get appliedPackIds =>
      {for (final t in tasks) if (t.packId != null) t.packId!};

  /// Le task installate da un dato pack.
  /// La task era in scope in [day]? Oggi: scope attuale o gia' registrato.
  /// Giorni passati senza registrazione (dati vecchi): si', come prima.
  bool inScopeOn(Task t, DateTime day) {
    final k = Dates.key(day);
    final rec = scopeDays[k];
    if (k == Dates.key(Dates.today())) {
      if (rec != null && rec.contains(t.id)) return true;
      return tasksInScope().any((x) => x.id == t.id);
    }
    return rec == null || rec.contains(t.id);
  }

  /// Registra lo scope attuale nel giorno di oggi (unione con quello gia'
  /// registrato). Tiene solo gli ultimi [keepDays] giorni.
  /// Registra anche lo scope ATTUALE come ultimo del giorno ([scopeLast]) e
  /// l'ambiente attivo ([placeLast], tenuto per tutto lo storico: e' una
  /// stringa per giorno e serve ai grafici).
  AppData withScopeRecorded({int keepDays = 120}) {
    final k = Dates.key(Dates.today());
    final placeNow = activePlaceId ?? '';
    final withPlace = placeLast[k] == placeNow
        ? this
        : copyWith(placeLast: {...placeLast, k: placeNow});
    return withPlace._withScopeOnly(k, keepDays);
  }

  AppData _withScopeOnly(String k, int keepDays) {
    final now = tasksInScope().map((t) => t.id).toList();
    final prev = scopeDays[k] ?? const <String>[];
    // Una variante coperta da quella dell'ambiente e' neutra per oggi, anche se
    // prima del cambio d'ambiente era in vista: non conta come mancata. Se
    // invece l'avevi gia' segnata, il giorno le resta.
    final covered = _coveredIds();
    final merged = {
      for (final id in prev)
        if (!covered.contains(id) || _settledToday(id)) id,
      ...now,
    };
    final last = scopeLast[k];
    final sameUnion =
        merged.length == prev.length &&
        merged.containsAll(prev) &&
        scopeDays.containsKey(k);
    final sameLast = last != null &&
        last.length == now.length &&
        {...last}.containsAll(now);
    if (sameUnion && sameLast) return this;
    final cutoff = Dates.key(Dates.addDays(Dates.today(), -keepDays));
    final next = <String, List<String>>{
      for (final e in scopeDays.entries)
        if (e.key.compareTo(cutoff) >= 0) e.key: e.value,
      k: merged.toList(),
    };
    final nextLast = <String, List<String>>{
      for (final e in scopeLast.entries)
        if (e.key.compareTo(cutoff) >= 0) e.key: e.value,
      k: now,
    };
    return copyWith(scopeDays: next, scopeLast: nextLast);
  }

  /// Id dell'ambiente in cui si e' chiuso [day] ('' = nessun ambiente);
  /// null se quel giorno non e' registrato. Oggi: l'ambiente attivo.
  String? placeIdOn(DateTime day) {
    final k = Dates.key(day);
    if (k == Dates.key(Dates.today())) return activePlaceId ?? '';
    return placeLast[k];
  }

  /// Ambiente di [day] per i grafici: id ('' = nessuno) e nome (null se
  /// nessun ambiente o se l'ambiente e' stato eliminato). Null se il giorno
  /// non e' registrato.
  ({String id, String? name})? placeMarkOn(DateTime day) {
    final id = placeIdOn(day);
    if (id == null) return null;
    String? name;
    for (final p in places) {
      if (p.id == id) name = p.name;
    }
    return (id: id, name: name);
  }

  /// Le task in scope in [day], per lo SCORING (punti, attesi, bonus,
  /// ruggine dell'ambiente). Oggi: lo scope attuale. Un giorno passato: lo
  /// scope con cui quel giorno si e' chiuso ([scopeLast]; in mancanza
  /// l'unione [scopeDays]). Senza nessuna registrazione (salvataggi vecchi o
  /// oltre la finestra tenuta) resta lo scope attuale, come prima.
  List<Task> tasksInScopeOn(DateTime day) {
    final k = Dates.key(day);
    if (k == Dates.key(Dates.today())) return tasksInScope();
    final ids = scopeLast[k] ?? scopeDays[k];
    if (ids == null) return tasksInScope();
    return ids.map(taskById).whereType<Task>().toList(growable: false);
  }

  List<Task> tasksOfPack(String packId) =>
      tasks.where((t) => t.packId == packId).toList(growable: false);

  List<Task> tasksFor(DateTime day) => tasksInScopeOn(day)
      .where((t) => !t.archived && t.configOn(day).activeOn(day))
      .toList(growable: false);

  double valueOf(Task task, DateTime day) => log[Dates.key(day)]?[task.id] ?? 0;

  /// Primo giorno con dati reali: il più vecchio tra le voci di log e le date
  /// di creazione delle task. Base per la vista "Storico". Oggi se vuoto.
  DateTime get firstLoggedDay {
    DateTime? min;
    for (final k in log.keys) {
      final d = Dates.parse(k);
      if (min == null || d.isBefore(min)) min = d;
    }
    for (final t in tasks) {
      final c = t.createdOn;
      if (c != null) {
        final cd = Dates.dayOf(c);
        if (min == null || cd.isBefore(min)) min = cd;
      }
    }
    return min ?? Dates.today();
  }

  /// Minuto del giorno in cui [taskId] e' stata completata in [day], se c'e'.
  int? doneMinute(String taskId, DateTime day) => doneAt[Dates.key(day)]?[taskId];

  /// Percentuale della singola task in un giorno. Puo' superare 100.
  int percentOf(Task task, DateTime day) {
    final v = valueOf(task, day);
    if (task.kind == TaskKind.maintenance) return v == 0 ? 100 : 0;
    if (task.kind == TaskKind.abstinence) return v == 0 ? 100 : 0;
    if (task.kind == TaskKind.complete) return v > 0 ? 100 : 0;
    if (task.target <= 0) return 0;
    return (v / task.target * 100).round();
  }

  List<Task> tasksOf(Place place) =>
      _onePerHabit(place.taskIds, place.useCore ? coreIds : const [])
          .map(taskById)
          .whereType<Task>()
          .toList(growable: false);

  int loadOf(Place place) => tasksOf(place).length;

  /// Solo le task PROPRIE dell'ambiente (escluso il core, che e' globale).
  /// Usato nell'anteprima delle card: il core non va contato come "dell'ambiente".
  int ownLoadOf(Place place) {
    final core = coreIds.toSet();
    return place.taskIds.where((id) => !core.contains(id)).length;
  }

  // --- Varianti --------------------------------------------------------------

  /// Id della principale del gruppo di varianti di [t] (se stessa quando non
  /// e' una variante, o quando la principale non esiste piu').
  String variantRootId(Task t) {
    final r = t.variantOf;
    if (r != null && r != t.id && taskById(r) != null) return r;
    return t.id;
  }

  /// Gli id di un ambiente ([own]) e del nucleo che vale li' ([core]), con al
  /// massimo una variante per abitudine: quella dell'ambiente ha la priorita'
  /// su quella del nucleo; se lo stesso posto ne contiene piu' d'una (varianti
  /// collegate quando erano gia' li') vale la prima. Le altre restano salvate
  /// dove sono, coperte. Le archiviate non coprono e non sono coperte.
  /// Una variante dell'ambiente non prevista in [day] (default oggi) non copre
  /// quella del nucleo che invece lo e': altrimenti quel giorno l'abitudine
  /// sparirebbe del tutto. Una settimanale vale per l'intera settimana.
  List<String> _onePerHabit(List<String> own, List<String> core,
      [DateTime? day]) {
    final ids = {...core, ...own};
    if (!tasks.any((t) => t.isVariant)) return ids.toList();
    final winner = <String, String>{}; // principale -> id che vale
    for (final id in [...own, ...core]) {
      final t = taskById(id);
      if (t == null || t.archived) continue;
      winner.putIfAbsent(variantRootId(t), () => id);
    }
    final when = day ?? Dates.today();
    bool planned(Task t) {
      final c = t.configOn(when);
      return c.period == DomainPeriod.weekly || c.activeOn(when);
    }

    final ownIds = own.toSet();
    for (final id in core) {
      final t = taskById(id);
      if (t == null || t.archived || !planned(t)) continue;
      final w = winner[variantRootId(t)]!;
      if (ownIds.contains(w) && !planned(taskById(w)!)) {
        winner[variantRootId(t)] = id;
      }
    }
    bool stays(String id) {
      final t = taskById(id);
      return t == null || t.archived || winner[variantRootId(t)] == id;
    }

    return ids.where(stays).toList();
  }

  /// Le task dell'ambiente attivo (o del nucleo) coperte da un'altra variante.
  Set<String> _coveredIds() {
    final place = activePlace;
    return {
      ...?place?.taskIds,
      if (place == null || place.useCore) ...coreIds,
    }.difference({for (final t in tasksInScope()) t.id});
  }

  static bool _isDoable(Task t) =>
      t.kind == TaskKind.complete || t.kind == TaskKind.measure;

  /// Oggi [id] ha gia' un esito suo: fatta (check, number) o infranta.
  bool _settledToday(String id) {
    final t = taskById(id);
    if (t == null) return false;
    final today = Dates.today();
    return _isDoable(t)
        ? percentOf(t, today) >= 100
        : valueOf(t, today) > 0;
  }

  /// La variante con cui oggi l'abitudine di [t] (del nucleo) e' gia' stata
  /// svolta: fino a fine giornata resta lei in vista, fatta, coi suoi punti, e
  /// [t] non va rifatta ne' conta come mancata. null se nessuna e' stata
  /// fatta, o se e' stata fatta proprio [t].
  Task? doneInsteadOf(Task t) {
    if (t.archived || !_isDoable(t) || _settledToday(t.id)) return null;
    final today = Dates.today();
    for (final x in variantGroupOf(t)) {
      if (x.id != t.id &&
          !x.archived &&
          _isDoable(x) &&
          x.activeOn(today) &&
          _settledToday(x.id)) {
        return x;
      }
    }
    return null;
  }

  /// La variante che vale al posto di [t] in [place] (null = la sola Core
  /// Session), o null se [t] non e' coperta li'.
  Task? coveredBy(Task t, Place? place) {
    if (t.archived) return null;
    final ids = place == null
        ? _onePerHabit(const [], coreIds)
        : _onePerHabit(place.taskIds, place.useCore ? coreIds : const []);
    if (ids.contains(t.id)) return null;
    final root = variantRootId(t);
    for (final id in ids) {
      final x = taskById(id);
      if (x != null && !x.archived && variantRootId(x) == root) return x;
    }
    return null;
  }

  /// Le altre varianti di [taskId] presenti in [ids]: quelle di cui prende il
  /// posto entrando li'.
  List<Task> variantsIn(Iterable<String> ids, String taskId) {
    final t = taskById(taskId);
    if (t == null) return const [];
    final root = variantRootId(t);
    return [
      for (final id in ids)
        if (id != taskId)
          if (taskById(id) case final x?)
            if (!x.archived && variantRootId(x) == root) x,
    ];
  }

  /// Uno stesso posto (nucleo o ambiente) contiene piu' varianti di [t]?
  bool variantsOverlap(Task t) => [coreIds, for (final p in places) p.taskIds]
      .any((ids) =>
          ids.contains(t.id) && variantsIn(ids, t.id).isNotEmpty);

  /// Il gruppo di varianti di [t]: principale per prima, poi le varianti
  /// nell'ordine della lista.
  List<Task> variantGroupOf(Task t) {
    final root = variantRootId(t);
    return [
      for (final x in tasks)
        if (x.id == root) x,
      for (final x in tasks)
        if (x.id != root && variantRootId(x) == root) x,
    ];
  }

  /// La lista Task raggruppata: un gruppo per abitudine, nell'ordine in cui
  /// compare per la prima volta. Le task senza varianti sono gruppi da uno.
  List<List<Task>> variantGroups() {
    final order = <String>[];
    for (final t in tasks) {
      final r = variantRootId(t);
      if (!order.contains(r)) order.add(r);
    }
    return [for (final r in order) variantGroupOf(taskById(r)!)];
  }

  /// La variante da mostrare per un gruppo: la prima in scope nell'ambiente
  /// attivo (e' quella che si sta allenando qui, col suo livello), altrimenti
  /// la principale.
  Task variantShown(List<Task> group) {
    final scope = {for (final t in tasksInScope()) t.id};
    for (final t in group) {
      if (!t.archived && scope.contains(t.id)) return t;
    }
    return group.first;
  }

  /// Le varianti "number" del gruppo di [t] (issue #63): nel Trend il grafico
  /// di un numero unisce lo storico di tutte le sue varianti, archiviate
  /// comprese, perche' sono la stessa abitudine in ambienti diversi.
  List<Task> measureVariantsOf(Task t) => [
        for (final x in variantGroupOf(t))
          if (x.kind == TaskKind.measure) x,
      ];

  /// Primo giorno dello storico di un gruppo di varianti: la creazione piu'
  /// vecchia tra le varianti, o il primo giorno con dati se manca.
  DateTime variantGroupFirstDay(List<Task> group) {
    DateTime? first;
    for (final t in group) {
      final c = t.createdOn;
      if (c == null) return firstLoggedDay;
      final d = Dates.dayOf(c);
      if (first == null || d.isBefore(first)) first = d;
    }
    return first ?? firstLoggedDay;
  }

  /// Una variante del gruppo era prevista in [day]: giorno della settimana
  /// attivo e task gia' creata.
  bool variantGroupExpectedOn(List<Task> group, DateTime day) {
    final d = Dates.dayOf(day);
    return group.any((t) =>
        t.configOn(d).activeOn(d) &&
        (t.createdOn == null || !Dates.dayOf(t.createdOn!).isAfter(d)));
  }

  /// Valore unito di un gruppo di varianti "number" in [day]: la somma dei
  /// valori registrati dalle varianti previste quel giorno (0 se nessuna ha
  /// registrato). null quando nessuna variante era prevista.
  double? variantGroupValueOn(List<Task> group, DateTime day) {
    if (!variantGroupExpectedOn(group, day)) return null;
    final d = Dates.dayOf(day);
    final l = log[Dates.key(d)];
    var sum = 0.0;
    for (final t in group) {
      if (!t.configOn(d).activeOn(d)) continue;
      sum += l?[t.id] ?? 0;
    }
    return sum;
  }

  /// Il gruppo e' fuori dall'ambiente attivo: c'e' un ambiente attivo e
  /// nessuna sua variante e' in scope li'. Senza ambiente attivo niente e'
  /// "fuori ambiente" (resta la sola Core Session, che si gestisce a parte).
  bool groupOutsidePlace(List<Task> group) {
    if (activePlace == null) return false;
    final scope = {for (final t in tasksInScope()) t.id};
    return !group.any((t) => scope.contains(t.id));
  }

  /// Il gruppo e' spento nella sezione Task: fuori dall'ambiente attivo, o la
  /// variante mostrata e' archiviata.
  bool groupOff(List<Task> group) =>
      variantShown(group).archived || groupOutsidePlace(group);

  /// I gruppi nell'ordine della sezione Task: prima le abitudini del nucleo,
  /// poi le altre accese nell'ambiente attivo, in fondo quelle spente (anche
  /// se del nucleo, quando l'ambiente non lo usa). Dentro ogni fascia resta
  /// l'ordine di [variantGroups].
  List<List<Task>> taskListGroups() {
    final core = <List<Task>>[];
    final here = <List<Task>>[];
    final off = <List<Task>>[];
    for (final g in variantGroups()) {
      if (groupOff(g)) {
        off.add(g);
      } else if (isCore(variantShown(g).id)) {
        core.add(g);
      } else {
        here.add(g);
      }
    }
    return [...core, ...here, ...off];
  }

  /// Gli ambienti (per nome) in cui [t] e' presente, nucleo compreso.
  List<Place> placesOf(Task t) => [
        for (final p in places)
          if (p.taskIds.contains(t.id) || (p.useCore && isCore(t.id))) p,
      ];

  /// Dove puo' stare una codipendente di [triggerId]: solo dove c'e' gia' il
  /// trigger, o una sua variante (vedi [AppStats.triggerOn]); altrove non si
  /// sbloccherebbe mai. Un trigger ancora fuori da ogni posto segue la sua
  /// codipendente: vale allora il trigger da cui dipende lui, e cosi' via.
  /// Null = nessun limite: trigger di un pack (attivo ovunque) o nessuno
  /// della catena gia' collocato.
  ({bool core, Set<String> placeIds})? triggerSpots(String? triggerId) {
    final seen = <String>{};
    var id = triggerId;
    while (id != null && seen.add(id)) {
      final t = taskById(id);
      if (t == null || t.packId != null) return null;
      final group = [
        t,
        for (final x in variantGroupOf(t))
          if (x.id != t.id && !x.archived) x,
      ];
      final core = group.any((x) => isCore(x.id));
      final placeIds = {
        for (final x in group)
          for (final p in placesOf(x)) p.id,
      };
      if (core || placeIds.isNotEmpty) return (core: core, placeIds: placeIds);
      id = t.triggerId;
    }
    return null;
  }

  /// Chiave di somiglianza per le varianti create prima che esistessero:
  /// stesso nome (senza maiuscole/spazi) e stessa icona.
  static String variantHintKey(Task t) =>
      '${t.name.trim().toLowerCase()}|${t.iconKey}';

  /// Una task puo' far parte di un gruppo di varianti? Le task dei pack e le
  /// compagne hanno gia' un legame loro (pack / livello della principale).
  static bool variantEligible(Task t) => !t.isPackTask && !t.isCompanion;

  /// Gruppi di task "gemelle" non ancora legate (stesso nome e icona), da
  /// proporre come varianti: sono le varianti nate prima di questa funzione,
  /// create a mano una per ambiente. Esclusi i suggerimenti gia' scartati.
  List<List<Task>> variantSuggestions() {
    final byKey = <String, List<Task>>{};
    for (final t in tasks) {
      if (t.archived || !variantEligible(t)) continue;
      if (variantRootId(t) != t.id) continue; // gia' variante di qualcuno
      final k = variantHintKey(t);
      if (variantHintsDismissed.contains(k)) continue;
      (byKey[k] ??= []).add(t);
    }
    return [
      for (final g in byKey.values)
        if (g.length > 1) g,
    ];
  }
}
