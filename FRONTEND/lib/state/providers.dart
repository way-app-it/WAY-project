import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:path_provider/path_provider.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../data/seed.dart';
import '../data/packs.dart';
import '../models/packs_off.dart';
import '../models/goals.dart';
import '../models/goal_engine.dart';
import '../models/app_data.dart';
import '../models/sabus_scoring.dart';
import '../theme/way_colors.dart';
import '../models/backup_diff.dart';
import '../services/analytics.dart';
import '../services/backup_file.dart';
import '../services/notifications.dart';
import '../services/review_prompt.dart';
import '../fx/haptics.dart';
import '../fx/progress_alerts.dart';
import '../models/models.dart';

const proxyKey = 'way.prototype.v1';
const zeroKey = 'way.prototype.zero.v1';
const modeKey = 'way.prototype.mode.v1';

/// Contesto d'uso dell'editor unico (il task wizard): la stessa interfaccia
/// serve creazione, modifica, upgrade e riconfigurazione; cambia solo cosa
/// succede allo stato di progressione al salvataggio.
enum TaskEditMode { create, edit, upgrade, reconfig }

/// Copia dei dati messa da parte prima dell'ultimo ripristino, una per
/// modalita' come gli archivi.
String safetyCopyKeyFor(PrototypeMode mode) => 'way.restore.safety.${mode.name}';

String storageKeyFor(PrototypeMode mode) =>
    mode == PrototypeMode.zero ? zeroKey : proxyKey;

/// Quello che main() legge dal disco prima del primo frame.
class Bootstrap {
  const Bootstrap({required this.mode, required this.data});

  final PrototypeMode mode;
  final AppData data;

  static Bootstrap load(SharedPreferences prefs) {
    // Default 'zero' (app vuota + tutorial) per le NUOVE installazioni.
    // 'proxy' (dati demo) solo se esplicitamente salvato: e' un residuo del
    // prototipo, un utente reale parte da zero e viene guidato dall'onboarding.
    final mode = prefs.getString(modeKey) == 'proxy'
        ? PrototypeMode.proxy
        : PrototypeMode.zero;
    return Bootstrap(mode: mode, data: readData(prefs, mode));
  }

  static AppData readData(SharedPreferences prefs, PrototypeMode mode) {
    final raw = prefs.getString(storageKeyFor(mode));
    if (raw == null) return freshData(mode);
    try {
      final data = AppData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return packsEnabled ? data : data.withPacksDetached();
    } catch (_) {
      // Archivio illeggibile (formato vecchio, dato corrotto): si riparte
      // pulito invece di aprire l'app su una schermata rotta.
      return freshData(mode);
    }
  }

  static AppData freshData(PrototypeMode mode) =>
      mode == PrototypeMode.zero ? buildEmptyData() : buildProxyData();
}

/// Riempiti da main() con override.
final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('prefsProvider va sovrascritto in main()'),
);
final bootstrapProvider = Provider<Bootstrap>(
  (ref) =>
      throw UnimplementedError('bootstrapProvider va sovrascritto in main()'),
);

final modeProvider =
    NotifierProvider<ModeController, PrototypeMode>(ModeController.new);

final appProvider = NotifierProvider<AppController, AppData>(AppController.new);

/// Orologio della UI, aggiornato ogni minuto dalla Shell: chi dipende
/// dall'ora (finestre, scadenze di oggi) lo guarda per ridisegnarsi.
final clockProvider = StateProvider<DateTime>((ref) => DateTime.now());

/// Selettori: i widget guardano solo la fetta che li riguarda.
final activePlaceProvider = Provider<Place?>(
  (ref) => ref.watch(appProvider).activePlace,
);
final onboardingProvider = Provider<OnboardingState>(
  (ref) => ref.watch(appProvider).onboarding,
);

/// Il tutorial esiste solo nella modalita' "configura da 0".
final tutorialActiveProvider = Provider<bool>((ref) {
  final mode = ref.watch(modeProvider);
  final ob = ref.watch(onboardingProvider);
  return mode == PrototypeMode.zero && ob.active;
});

String newId() {
  final r = Random();
  return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${r.nextInt(46656).toRadixString(36)}';
}

class ModeController extends Notifier<PrototypeMode> {
  @override
  PrototypeMode build() => ref.read(bootstrapProvider).mode;

  void set(PrototypeMode next) {
    if (next == state) return;
    final prefs = ref.read(prefsProvider);
    prefs.setString(modeKey, next.name);
    state = next;
    // Ogni modalita' ha il suo archivio: passare da una all'altra non
    // distrugge il lavoro fatto nell'altra.
    ref.read(appProvider.notifier).loadFor(next);
  }
}

class AppController extends Notifier<AppData> {
  @override
  AppData build() => _reconcileDormancy(_consolidate(ref
          .read(bootstrapProvider)
          .data
          // Pausa per inattivita' (docs/obiettivi.md, 16): prima del
          // consolidamento, cosi' i giorni in pausa restano neutri.
          .withInactivityDetected()))
      .withGoalsRefreshed()
      .withWeekRecordBadges();

  PrototypeMode get _mode => ref.read(modeProvider);

  Timer? _backupTimer;

  void _write(AppData next) {
    final reconciled = _reconcileDormancy(next.withSchedulesDue())
        .withScopeRecorded()
        // Passi, arrivo, ritmo e badge degli obiettivi (spec 6, 17).
        .withGoalsRefreshed();
    state = reconciled;
    final prefs = ref.read(prefsProvider);
    // Salvataggio non atteso: la UI non deve mai fermarsi per una scrittura.
    prefs.setString(storageKeyFor(_mode), jsonEncode(reconciled.toJson()));
    _scheduleAutoBackup();
  }

  /// Aggiorna dormantSince di ogni task in base allo scope: una task non in
  /// core ne' in alcun ambiente diventa dormiente (streak congelato); se rientra
  /// in scope torna attiva. Centralizzato qui -> copre OGNI cambio di scope.
  AppData _reconcileDormancy(AppData d) {
    final today = Dates.today();
    final active = <String>{...d.coreIds};
    for (final p in d.places) {
      active.addAll(p.taskIds);
    }
    var changed = false;
    final tasks = <Task>[];
    for (final t in d.tasks) {
      final inScope = active.contains(t.id) ||
          (t.packId != null && !d.pausedPackIds.contains(t.packId));
      if (inScope && t.dormantSince != null) {
        tasks.add(t.copyWith(clearDormant: true));
        changed = true;
      } else if (!inScope && t.dormantSince == null) {
        tasks.add(t.copyWith(dormantSince: today));
        changed = true;
      } else {
        tasks.add(t);
      }
    }
    return changed ? d.copyWith(tasks: tasks) : d;
  }

  /// Auto-backup su file esterno retrievable, debounced (coalescia i tap).
  /// NB: sopravvive a crash/corruzione/reinstall, NON alla disinstallazione
  /// (per quella serve "Condividi backup" verso Drive/File).
  void _scheduleAutoBackup() {
    _backupTimer?.cancel();
    final json = exportState();
    final mode = _mode.name;
    _backupTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_writeExternalBackup('way_backup_$mode.json', json));
    });
  }

  Future<void> _writeExternalBackup(String name, String content) async {
    try {
      final dir = await getExternalStorageDirectory();
      if (dir == null) return;
      await File('${dir.path}/$name').writeAsString(content, flush: true);
    } catch (_) {
      // storage non disponibile: l'app non deve mai rompersi per il backup.
    }
  }

  void loadFor(PrototypeMode mode) {
    state =
        Bootstrap.readData(ref.read(prefsProvider), mode).withSchedulesDue();
  }

  void resetCurrentMode() => _write(Bootstrap.freshData(_mode));

  /// Esporta lo stato corrente come JSON (backup manuale).
  String exportState() =>
      encodeBackup(state, mode: _mode, savedAt: DateTime.now());

  /// Legge un backup, gia' riparato se vecchio, senza importarlo: serve al
  /// confronto con i dati attuali.
  BackupRead previewBackup(String raw) => readBackup(raw, (d) {
        final data = _migrateImported(d);
        return packsEnabled ? data : data.withPacksDetached();
      });

  /// Importa uno stato da JSON. Ritorna false se il backup non e' valido.
  bool importState(String raw) {
    try {
      final data = previewBackup(raw).data;
      if (data == null) return false;
      _write(data);
      Analytics.track('backup imported');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// I dati di prima dell'ultimo ripristino, se ci sono.
  String? get safetyCopy =>
      ref.read(prefsProvider).getString(safetyCopyKeyFor(_mode));

  /// Ripristino scelto dall'utente: mette da parte i dati attuali e solo dopo
  /// li sostituisce. Se la copia non riesce non tocca niente.
  Future<bool> restoreBackup(String raw) async {
    if (previewBackup(raw).status != BackupReadStatus.ok) return false;
    final prefs = ref.read(prefsProvider);
    final key = safetyCopyKeyFor(_mode);
    if (!isEmptyData(state)) {
      try {
        if (!await prefs.setString(key, exportState())) return false;
      } catch (_) {
        return false;
      }
    } else if (raw == prefs.getString(key)) {
      // Si sta tornando indietro da un archivio vuoto: la copia e' di nuovo
      // lo stato attuale, non serve piu'.
      await prefs.remove(key);
    }
    return importState(raw);
  }

  /// Ripara i backup vecchi: le task di un pack salvate prima che la
  /// codipendenza per ancora venisse serializzata tornano come timeframe fisso.
  /// Le ricostruiamo dal blueprint (packId + packSeedKey), unica fonte
  /// affidabile del loro tipo, poi colleghiamo le ancore. Non rimuove task
  /// salvo doppioni d'ancora (gia' nascosti nella versione precedente).
  AppData _migrateImported(AppData d) {
    var changed = false;
    final tasks = d.tasks.map((t) {
      if (t.packId == null || t.packSeedKey == null) return t;
      final seed = packSeed(t.packId!, t.packSeedKey);
      if (seed == null) return t;
      final needsAnchor = seed.triggerAnchorKey != null &&
          t.triggerId == null &&
          t.triggerAnchorKey == null;
      final needsKey = seed.anchorKey != null && t.anchorKey == null;
      if (!needsAnchor && !needsKey) return t;
      changed = true;
      return t.copyWith(
        triggerAnchorKey: needsAnchor ? seed.triggerAnchorKey : null,
        anchorKey: needsKey ? seed.anchorKey : null,
        // Una codipendente non ha orario fisso: lo normalizziamo.
        startMin: needsAnchor ? 0 : null,
        endMin: needsAnchor ? 23 * 60 : null,
      );
    }).toList();
    return changed ? d.copyWith(tasks: tasks).linkAnchors() : d;
  }

  // ---- Rollover / snapshot ----
  Map<String, Map<String, double>> _deepLog(AppData d) => {
        for (final e in d.log.entries) e.key: Map<String, double>.from(e.value),
      };

  double _basePoints(AppData d, String dateKey) =>
      d.dayPoints(Dates.parse(dateKey));

  /// Consolida i giorni passati non ancora sigillati (ledger dai valori del log).
  AppData _consolidate(AppData data) {
    final d = data.withSchedulesDue();
    final todayKey = Dates.key(Dates.today());
    final ledger = Map<String, double>.from(d.ledger);
    final ledgerPct = Map<String, int>.from(d.ledgerPct);
    final ledgerBonus = Map<String, double>.from(d.ledgerBonus);
    for (final k in d.log.keys) {
      if (k.compareTo(todayKey) >= 0) continue;
      final day = Dates.parse(k);
      // Bonus del giorno: sigillato a parte (anche sui giorni gia' sigillati
      // prima che esistesse), con lo scope di quel giorno.
      if (!ledgerBonus.containsKey(k) && d.expectedPointsFor(day) > 0) {
        ledgerBonus[k] = d.dayBonusEffective(day);
      }
      // Sigillo una volta sola: un giorno passato non si ricalcola piu'
      // (ne' base ne' percentuale) -> niente drift retroattivo da upgrade/bonus.
      if (ledger.containsKey(k) && ledgerPct.containsKey(k)) continue;
      final b = ledger[k] ?? _basePoints(d, k);
      ledger[k] = b;
      ledgerPct[k] = d.sealPct(day, b);
    }
    final rust = {for (final t in d.tasks) t.id: t.rust};
    // Ruggine: ricalcolata foldando lo storico (niente cold-start, niente
    // drift): vale subito anche per i backup vecchi. La riparazione richiede
    // consistenza (vedi foldRust). A [SabusScoring.reviewRust] sblocca la
    // review della task.
    for (final t in d.tasks) {
      if (t.archived) continue;
      rust[t.id] = d.foldRust(t);
    }
    final tasks = d.tasks.map((t) {
      if (t.archived) return t;
      return t.copyWith(rust: rust[t.id] ?? t.rust);
    }).toList();
    return d.copyWith(
        ledger: ledger,
        ledgerPct: ledgerPct,
        ledgerBonus: ledgerBonus,
        tasks: tasks);
  }

  // ---- Ciclo di vita: azioni ----
  List<Criterion> _mkCriteria(List<String> texts) => [
        for (var i = 0; i < texts.length; i++)
          Criterion(
              id: 'c${DateTime.now().microsecondsSinceEpoch}_$i',
              text: texts[i]),
      ];

  void applyUpgrade(
    Task t, {
    required List<String> requirements,
    required List<int> days,
    required int startMin,
    required int endMin,
    required DomainPeriod period,
    TaskKind? kind,
    double? target,
    RewardCurve? reward,
    int? tau,
    bool toNumber = false,
    String? triggerId,
    int? windowMinutes,
    int? windowEndMin,
    Task? companion,
  }) {
    final nextLevel = t.level + 1;
    final newKind = kind ??
        (toNumber && t.kind == TaskKind.complete ? TaskKind.measure : t.kind);
    final isAbst = newKind == TaskKind.abstinence;
    final codep = triggerId != null && !isAbst;
    var up = t.copyWith(
      level: nextLevel,
      peakLevel: nextLevel > t.peakLevel ? nextLevel : t.peakLevel,
      streakSince: Dates.today(),
      editableUntil: Task.newEditDeadline(),
      // Impila lo stato PRE-upgrade: il level down lo ripristina.
      levelHistory: [
        ...t.levelHistory,
        t.levelSnapshot(until: Dates.today()),
      ],
      criteria: _mkCriteria(requirements),
      kind: newKind,
      reward: reward ?? t.reward,
      tau: tau ?? t.tau,
      days: isAbst ? const [0, 1, 2, 3, 4, 5, 6] : days,
      startMin: (codep || isAbst) ? 0 : startMin,
      endMin: (codep || isAbst) ? 23 * 60 : endMin,
      period: (codep || isAbst) ? DomainPeriod.daily : period,
      triggerId: triggerId,
      clearTrigger: !codep,
      windowMinutes: windowMinutes ?? t.windowMinutes,
      windowEndMin: windowEndMin ?? t.windowEndMin,
      clearNextSchedule: true,
    );
    if (newKind == TaskKind.measure) {
      up = up.copyWith(
          target: target ?? (t.kind == TaskKind.measure ? t.target : 1));
    }
    if (codep) {
      final trig = state.taskById(triggerId);
      final allowed = trig?.days ?? up.days;
      final clamped = up.days.where(allowed.contains).toList();
      up = up.copyWith(days: clamped.isEmpty ? allowed : clamped);
    }
    updateTask(up);
    if (companion != null) _addCompanion(up, companion);
    Analytics.track('task leveled up', {
      'level': nextLevel,
      'kind': newKind.name,
      'from_pack': false,
      'companion': companion != null,
    });
  }

  /// Aggiunge la task compagna nata nel level up di [main]: legata al nuovo
  /// livello della principale, entra nel Core se la principale e' del Core,
  /// altrimenti negli ambienti che contengono la principale (o in quello
  /// attivo, se la principale vive solo li' tramite un pack).
  void _addCompanion(Task main, Task companion) {
    final linked = companion.copyWith(
      companionOf: main.id,
      companionLevel: main.level,
      level: 0,
      peakLevel: 0,
      streakSince: Dates.today(),
      createdOn: Dates.today(),
      editableUntil: Task.newEditDeadline(),
    );
    final inCore = state.isCore(main.id);
    var placeIds = [
      for (final p in state.places)
        if (p.taskIds.contains(main.id)) p.id,
    ];
    if (!inCore && placeIds.isEmpty && state.activePlaceId != null) {
      placeIds = [state.activePlaceId!];
    }
    _write(state.copyWith(
      tasks: [...state.tasks, linked],
      // Senza ambienti che la contengano, la compagna va nel Core: non deve
      // restare fuori da tutto.
      coreIds: inCore || placeIds.isEmpty
          ? [...state.coreIds, linked.id]
          : state.coreIds,
      places: [
        for (final p in state.places)
          if (!inCore && placeIds.contains(p.id))
            p.copyWith(taskIds: [...p.taskIds, linked.id])
          else
            p,
      ],
    ));
  }

  /// Level down di [main] al livello [toLevel]: le compagne nate a un livello
  /// ormai perso escono dall'ambiente e dal Core (restano nella lista task,
  /// sciolte dal legame, cosi' non bloccano piu' gli upgrade).
  void _releaseCompanions(Task main, int toLevel) {
    final drop = {
      for (final t in state.tasks)
        if (t.companionOf == main.id && t.companionLevel > toLevel) t.id,
    };
    if (drop.isEmpty) return;
    _write(state.copyWith(
      tasks: [
        for (final t in state.tasks)
          if (drop.contains(t.id)) t.copyWith(clearCompanion: true) else t,
      ],
      coreIds: state.coreIds.where((id) => !drop.contains(id)).toList(),
      places: [
        for (final p in state.places)
          p.copyWith(
              taskIds: p.taskIds.where((id) => !drop.contains(id)).toList()),
      ],
    ));
  }

  /// "Mantieni": azzera i contatori e lo streak (ferma la crescita del bonus)
  /// senza toccare livello o configurazione.
  /// Consolida: blocca gli upgrade per sempre; lo streak prosegue a oltranza
  /// (non azzera nulla). Resta comunque declassabile se si arrugginisce.
  void consolidateTask(Task t) => updateTask(t.copyWith(locked: true));

  /// Modifica nel margine ([Task.editMargin]), che non riparte: tipo,
  /// requisiti, target, curva, finestra. Nome e icona: [renameTask]. La
  /// codipendenza segue il triggerId passato dall'editor (null = timeframe
  /// fisso); l'ancora dei pack non si tocca mai (resta codipendente).
  void applyTaskEdit(
    Task t, {
    required List<String> requirements,
    required List<int> days,
    required int startMin,
    required int endMin,
    required DomainPeriod period,
    TaskKind? kind,
    double? target,
    RewardCurve? reward,
    int? tau,
    String? triggerId,
    int? windowMinutes,
    int? windowEndMin,
  }) {
    final codep = triggerId != null;
    updateTask(t.copyWith(
      criteria: _mkCriteria(requirements),
      kind: kind ?? t.kind,
      target: target ?? t.target,
      reward: reward ?? t.reward,
      tau: tau ?? t.tau,
      days: days,
      startMin: codep ? 0 : startMin,
      endMin: codep ? 23 * 60 : endMin,
      period: codep ? DomainPeriod.daily : period,
      triggerId: triggerId,
      clearTrigger: !codep,
      windowMinutes: windowMinutes ?? t.windowMinutes,
      windowEndMin: windowEndMin ?? t.windowEndMin,
      clearNextSchedule: true,
    ));
  }

  // --- Storico livelli (per il level down) ----------------------------------

  /// Scende di un livello RIPRISTINANDO lo stato precedente dallo storico
  /// (criteri, tipo, target, giorni, orario, periodo, finestra). Se non c'e'
  /// storico (task vecchie), scala solo il livello.
  void levelDown(Task t) {
    Analytics.track('task leveled down', {'level': t.level});
    if (t.level <= 0) return;
    _releaseCompanions(t, t.level - 1);
    // Foglio pulito: la ruggine riparte da qui.
    final cleanFrom = state.cleanRustFrom(t);
    final hist = [...t.levelHistory];
    if (hist.isEmpty) {
      updateTask(t.copyWith(
        level: t.level - 1,
        streakSince: Dates.today(),
        editableUntil: Task.newEditDeadline(),
      ).withCleanRust(cleanFrom));
      return;
    }
    final snap = hist.removeLast();
    // I cambi di giorni e orari fatti nel livello perso non valgono prima.
    final until = snap['until'];
    final r = t.restoredFrom(snap).copyWith(
          level: t.level - 1,
          streakSince: Dates.today(),
          editableUntil: Task.newEditDeadline(),
          levelHistory: hist,
          clearNextSchedule: true,
          scheduleHistory: [
            for (final s in t.scheduleHistory)
              if (until is! String || s.day.compareTo(until) <= 0) s,
          ],
        ).withCleanRust(cleanFrom);
    updateTask(r);
  }

  /// Review di una task arrugginita: applica la nuova configurazione e
  /// ripulisce la ruggine, anche se resta com'era. Riapre il margine per
  /// correggere i requisiti.
  void applyReconfig(
    Task t, {
    String? name,
    String? iconKey,
    required List<String> requirements,
    required List<int> days,
    required int startMin,
    required int endMin,
    required DomainPeriod period,
    TaskKind? kind,
    double? target,
    RewardCurve? reward,
    int? tau,
    bool downgrade = false,
    String? triggerId,
    int? windowMinutes,
    int? windowEndMin,
  }) {
    final newKind = kind ?? t.kind;
    final isAbst = newKind == TaskKind.abstinence;
    final codep = triggerId != null && !isAbst;
    var r = t.copyWith(
      name: name ?? t.name,
      iconKey: iconKey ?? t.iconKey,
      streakSince: Dates.today(),
      editableUntil: Task.newEditDeadline(),
      criteria: _mkCriteria(requirements),
      kind: newKind,
      reward: reward ?? t.reward,
      tau: tau ?? t.tau,
      days: isAbst ? const [0, 1, 2, 3, 4, 5, 6] : days,
      startMin: (codep || isAbst) ? 0 : startMin,
      endMin: (codep || isAbst) ? 23 * 60 : endMin,
      period: (codep || isAbst) ? DomainPeriod.daily : period,
      triggerId: triggerId,
      clearTrigger: !codep,
      windowMinutes: windowMinutes ?? t.windowMinutes,
      windowEndMin: windowEndMin ?? t.windowEndMin,
      clearNextSchedule: true,
    );
    if (newKind == TaskKind.measure) {
      r = r.copyWith(
          target: target ?? (t.kind == TaskKind.measure ? t.target : 1));
    }
    if (downgrade) {
      r = r.copyWith(level: t.level > 0 ? t.level - 1 : 0);
      _releaseCompanions(t, r.level);
    }
    if (codep) {
      final trig = state.taskById(triggerId);
      final allowed = trig?.days ?? r.days;
      final clamped = r.days.where(allowed.contains).toList();
      r = r.copyWith(days: clamped.isEmpty ? allowed : clamped);
    }
    updateTask(r.withCleanRust(state.cleanRustFrom(t)));
  }

  void archiveTask(Task t) {
    updateTask(t.copyWith(archived: true));
    Analytics.track('task archived', {'kind': t.kind.name, 'level': t.level});
  }

  /// Riabilita una task archiviata, ripartendo da zero (streak fresco e foglio
  /// pulito sulla ruggine: il fold riparte da oggi).
  void unarchiveTask(Task t) => updateTask(t.copyWith(
        archived: false,
        streakSince: Dates.today(),
      ).withCleanRust(Dates.today()));

  /// Nasconde una task dalla Home per il giorno corrente (swipe).
  void hideTaskToday(String taskId) {
    final today = Dates.key(Dates.today());
    final list = state.hiddenDay == today ? [...state.hidden] : <String>[];
    if (!list.contains(taskId)) list.add(taskId);
    _write(state.copyWith(hiddenDay: today, hidden: list));
  }

  void showHiddenToday() => _write(
      state.copyWith(hiddenDay: Dates.key(Dates.today()), hidden: const []));

  // ---- Review di ieri ----
  /// Applica la review: le correzioni valgono come se fossero state fatte ieri,
  /// a valore pieno. Lo streak si puo' salvare e anche spezzare.
  void applyReview(Map<String, double> proposed) {
    final y = Dates.addDays(Dates.today(), -1);
    final key = Dates.key(y);
    final tasks = state.tasksFor(y);

    // stato proposto (copia del log con i valori proposti per ieri)
    final propLog = _deepLog(state);
    final propDay = Map<String, double>.from(propLog[key] ?? const {});
    for (final t in tasks) {
      if (proposed.containsKey(t.id)) propDay[t.id] = proposed[t.id]!;
    }
    propLog[key] = propDay;
    final proposedData = state.copyWith(log: propLog);

    // Valore pieno: i punti di ieri sono quelli del log corretto. Il log
    // finale riscrive il valore rivisto di ogni task toccata, cosi' un
    // fallimento segnalato spezza davvero lo streak (e un recupero lo salva).
    final sealedPts = proposedData.dayPoints(y);

    final finalLog = _deepLog(state);
    final finalDay = Map<String, double>.from(finalLog[key] ?? const {});
    for (final t in tasks) {
      if (proposed.containsKey(t.id)) finalDay[t.id] = proposed[t.id]!;
    }
    finalLog[key] = finalDay;

    final ledger = Map<String, double>.from(state.ledger)..[key] = sealedPts;
    final ledgerPct = Map<String, int>.from(state.ledgerPct);
    ledgerPct[key] = proposedData.sealPct(y, sealedPts);
    final ledgerBonus = _sealBonus(proposedData, state.ledgerBonus, y);
    final reviewed = {...state.reviewed, key};
    _write(state.copyWith(
        log: finalLog,
        ledger: ledger,
        ledgerPct: ledgerPct,
        ledgerBonus: ledgerBonus,
        reviewed: reviewed));
    Analytics.track('review completed', {'corrections': proposed.length});
  }

  /// Salta la review: sigilla ieri com'era (nessuna correzione).
  void skipReview() {
    Analytics.track('review skipped');
    final key = Dates.key(Dates.addDays(Dates.today(), -1));
    final b = _basePoints(state, key);
    final day = Dates.parse(key);
    final ledger = Map<String, double>.from(state.ledger)..[key] = b;
    final ledgerPct = Map<String, int>.from(state.ledgerPct);
    ledgerPct[key] = state.sealPct(day, b);
    _write(state.copyWith(
        ledger: ledger,
        ledgerPct: ledgerPct,
        ledgerBonus: _sealBonus(state, state.ledgerBonus, day),
        reviewed: {...state.reviewed, key}));
  }

  /// Sigilla il bonus effettivo di [day] calcolato su [d] (sostituisce un
  /// sigillo precedente: la review chiude davvero la giornata).
  Map<String, double> _sealBonus(
      AppData d, Map<String, double> prev, DateTime day) {
    final out = Map<String, double>.from(prev)..remove(Dates.key(day));
    final probe = d.copyWith(ledgerBonus: out);
    if (probe.expectedPointsFor(day) > 0) {
      out[Dates.key(day)] = probe.dayBonusEffective(day);
    }
    return out;
  }

  // --- Task -----------------------------------------------------------------

  void addTask(Task task) {
    _addTask(task);
    Analytics.track('task created', {'kind': task.kind.name});
  }

  void _addTask(Task task) => _write(state.copyWith(tasks: [
        ...state.tasks,
        task.copyWith(
          streakSince: task.streakSince ?? Dates.today(),
          createdOn: task.createdOn ?? Dates.today(),
          editableUntil: task.editableUntil ?? Task.newEditDeadline(),
        ),
      ]));

  /// Nome e icona si cambiano SEMPRE, anche fuori dalla finestra di edit
  /// (non toccano condizioni/finestra, quindi non vanno gatati da editable).
  void renameTask(Task t, {required String name, required String iconKey}) =>
      updateTask(t.copyWith(name: name, iconKey: iconKey));

  void updateTask(Task task) => _write(
        state.copyWith(
          tasks: [
            for (final t in state.tasks)
              if (t.id == task.id) task else t,
          ],
        ),
      );

  void deleteTask(String taskId) {
    _deleteTask(taskId);
    Analytics.track('task deleted');
  }

  void _deleteTask(String taskId) => _write(
        state.copyWith(
          tasks: _promoteVariants(taskId)
              .where((t) => t.id != taskId)
              .toList(),
          goals: _goalsWithoutTask(taskId),
          coreIds: state.coreIds.where((id) => id != taskId).toList(),
          places: [
            for (final p in state.places)
              p.copyWith(
                  taskIds: p.taskIds.where((id) => id != taskId).toList()),
          ],
        ),
      );

  // --- Varianti -------------------------------------------------------------

  /// Le task con [removedId] tolta dal ruolo di principale: se aveva varianti,
  /// la prima diventa la nuova principale e le altre la seguono. Cosi'
  /// eliminare la principale non scioglie il gruppo.
  List<Task> _promoteVariants(String removedId) {
    final heirs = [
      for (final t in state.tasks)
        if (t.variantOf == removedId && t.id != removedId) t,
    ];
    if (heirs.isEmpty) return state.tasks;
    final heir = heirs.first.id;
    return [
      for (final t in state.tasks)
        if (t.id == heir)
          t.copyWith(clearVariant: true)
        else if (t.variantOf == removedId)
          t.copyWith(variantOf: heir)
        else
          t,
    ];
  }

  /// Gli obiettivi quando sparisce [taskId]: se l'abitudine ha altre varianti
  /// il collegamento passa a una di loro, invece di perdersi.
  List<Goal> _goalsWithoutTask(String taskId) {
    final t = state.taskById(taskId);
    final rest = t == null
        ? const <Task>[]
        : [
            for (final x in state.variantGroupOf(t))
              if (x.id != taskId) x,
          ];
    if (rest.isEmpty) return state.goals;
    // Per il valore automatico serve una variante dello stesso tipo.
    final source = rest.firstWhere((x) => x.kind == t!.kind && !x.archived,
        orElse: () => rest.first);
    return [
      for (final g in state.goals)
        if (g.taskIds.contains(taskId) || g.sourceTaskId == taskId)
          g.copyWith(
            taskIds: {
              for (final id in g.taskIds) id == taskId ? rest.first.id : id,
            }.toList(),
            sourceTaskId: g.sourceTaskId == taskId ? source.id : null,
          )
        else
          g,
    ];
  }

  /// Crea una variante di [source] per l'ambiente [placeId] e la mette li'.
  /// Parte dal livello 0 con la configurazione del livello 0 di [source]
  /// (stesso albero di level up, percorso da capo: l'ambiente nuovo e' una
  /// costanza nuova). Orario e requisiti si correggono nel margine
  /// di modifica, come per ogni task appena nata. Ritorna l'id creato.
  String createVariant(Task source, String placeId) {
    final root = state.variantRootId(source);
    final base = source.levelHistory.isEmpty
        ? source
        : source.restoredFrom(source.levelHistory.first);
    final trigger = base.triggerId != null && state.taskById(base.triggerId!) != null
        ? base.triggerId
        : null;
    final variant = Task(
      id: newId(),
      name: base.name,
      iconKey: base.iconKey,
      description: base.description,
      days: [...base.days],
      criteria: [
        for (var i = 0; i < base.criteria.length; i++)
          Criterion(
              id: 'c${DateTime.now().microsecondsSinceEpoch}_$i',
              text: base.criteria[i].text),
      ],
      kind: base.kind,
      reward: base.reward,
      target: base.target,
      startMin: base.startMin,
      endMin: base.endMin,
      period: base.period,
      tau: base.tau,
      level: 0,
      triggerId: trigger,
      windowMinutes: base.windowMinutes,
      windowEndMin: base.windowEndMin,
      variantOf: root,
    );
    _addTask(variant);
    Analytics.track('task variant created');
    addTaskToPlace(placeId, variant.id, alsoTrigger: trigger);
    return variant.id;
  }

  /// Lega [task] (e le sue eventuali varianti) come variante di [main]: per
  /// le task create prima delle varianti, una per ambiente.
  void linkVariant(Task task, Task main) {
    final root = state.variantRootId(main);
    final moving = state.variantRootId(task);
    if (moving == root) return;
    _write(state.copyWith(tasks: [
      for (final t in state.tasks)
        if (t.id == moving || t.variantOf == moving)
          t.copyWith(variantOf: root)
        else
          t,
    ]));
  }

  /// Scioglie [task] dal suo gruppo: torna una task a se'. Se era la
  /// principale, la prima variante prende il suo posto.
  void unlinkVariant(Task task) {
    final promoted = _promoteVariants(task.id);
    final group = state.variantGroupOf(task);
    _write(state.copyWith(
      tasks: [
        for (final t in promoted)
          if (t.id == task.id) t.copyWith(clearVariant: true) else t,
      ],
      // Contribuivano insieme: restano collegate tutte e due.
      goals: [
        for (final g in state.goals)
          if (group.length > 1 && state.goalHasHabit(g, task))
            g.copyWith(taskIds: {
              ...g.taskIds,
              task.id,
              group.firstWhere((t) => t.id != task.id).id,
            }.toList())
          else
            g,
      ],
    ));
  }

  /// Unisce un suggerimento (task gemelle): la prima diventa la principale.
  void mergeVariants(List<Task> group) {
    if (group.length < 2) return;
    for (final t in group.skip(1)) {
      linkVariant(state.taskById(t.id)!, state.taskById(group.first.id)!);
    }
  }

  void dismissVariantHint(String key) => _write(state.copyWith(
      variantHintsDismissed: {...state.variantHintsDismissed, key}));

  // --- Core Session ---------------------------------------------------------

  /// Nel nucleo, come in un ambiente, sta una sola variante per abitudine:
  /// [taskId] prende il posto di quella che c'era.
  void addToCore(String taskId) {
    if (state.coreIds.contains(taskId)) return;
    final out = {for (final t in state.variantsIn(state.coreIds, taskId)) t.id};
    _write(state.copyWith(coreIds: [
      for (final id in state.coreIds)
        if (!out.contains(id)) id,
      taskId,
    ]));
  }

  void removeFromCore(String taskId) => _write(
        state.copyWith(
          coreIds: state.coreIds.where((id) => id != taskId).toList(),
        ),
      );

  void toggleCore(String taskId) => state.coreIds.contains(taskId)
      ? removeFromCore(taskId)
      : addToCore(taskId);

  // --- Ambienti -------------------------------------------------------------

  void addPlace(Place place) {
    _write(state.copyWith(places: [...state.places, place]));
    Analytics.track('place created', {'places': state.places.length});
  }

  /// Aggiunge una task a un ambiente (dedup). Se e' codipendente, trascina
  /// anche il trigger, cosi' la dipendente puo' sbloccarsi davvero (basta una
  /// sua variante gia' li'). In un ambiente sta una sola variante per
  /// abitudine: [taskId] prende il posto di quella che c'era, che resta tra le
  /// task col suo livello e il suo storico.
  void addTaskToPlace(String placeId, String taskId, {String? alsoTrigger}) {
    Set<String> replaced(Place p) =>
        {for (final t in state.variantsIn(p.taskIds, taskId)) t.id};
    _write(state.copyWith(
      places: [
        for (final p in state.places)
          if (p.id == placeId)
            p.copyWith(
              taskIds: <String>{
                ...p.taskIds.toSet().difference(replaced(p)),
                taskId,
                if (alsoTrigger != null &&
                    state.variantsIn(p.taskIds, alsoTrigger).isEmpty &&
                    !(p.useCore && state.isCore(alsoTrigger)))
                  alsoTrigger,
              }.toList(),
            )
          else
            p,
      ],
    ));
  }

  void updatePlace(Place place) => _write(
        state.copyWith(
          places: [
            for (final p in state.places)
              if (p.id == place.id) place else p,
          ],
        ),
      );

  void deletePlace(String placeId) {
    final next = state.copyWith(
      places: state.places.where((p) => p.id != placeId).toList(),
    );
    _write(state.activePlaceId == placeId
        ? next.copyWith(clearActivePlace: true)
        : next);
  }

  void activatePlace(String placeId) {
    if (placeId == state.activePlaceId) return;
    _write(state.copyWith(activePlaceId: placeId));
    Analytics.track('place activated');
  }

  void clearActivePlace() => _write(state.copyWith(clearActivePlace: true));

  // --- Pacchetti (sistemi di task pre-confezionati) -------------------------

  /// Installa un pack: crea le task vere con id freschi, rimappa le
  /// codipendenze interne (triggerKey -> nuovo id) e le marca con packId.
  void applyPack(HabitPack pack) {
    if (state.appliedPackIds.contains(pack.id)) return;
    final lang = ref.read(localeProvider);
    final today = Dates.today();
    final editUntil = Task.newEditDeadline();
    final ids = {for (final s in pack.seeds) s.localKey: newId()};
    // Ancore gia' presenti (portate da un altro pack): si riusano, niente
    // doppioni da scegliere dopo.
    final existingAnchor = <String, String>{
      for (final t in state.tasks)
        if (t.anchorKey != null && !t.archived) t.anchorKey!: t.id,
    };
    final newTasks = <Task>[];
    for (final s in pack.seeds) {
      if (s.anchorKey != null && existingAnchor.containsKey(s.anchorKey)) {
        continue;
      }
      final isCodep = s.triggerAnchorKey != null;
      newTasks.add(Task(
        id: ids[s.localKey]!,
        name: s.name(lang),
        iconKey: s.iconKey,
        description: '',
        days: s.days,
        criteria: _mkCriteria([for (final c in s.criteria) c(lang)]),
        kind: s.kind,
        reward: s.reward,
        target: s.target,
        startMin: isCodep ? 0 : s.start * 60,
        endMin: isCodep ? 23 * 60 : s.end * 60,
        period: DomainPeriod.daily,
        tau: 14,
        // Ancora attesa: linkAnchors la trasforma in triggerId se esiste.
        triggerAnchorKey: s.triggerAnchorKey,
        anchorKey: s.anchorKey,
        windowMinutes: s.windowMinutes,
        packId: pack.id,
        packSeedKey: s.localKey,
        level: 0,
        createdOn: today,
        streakSince: today,
        editableUntil: editUntil,
      ));
    }
    _write(state.copyWith(
      tasks: [...state.tasks, ...newTasks],
      pausedPackIds: state.pausedPackIds.where((id) => id != pack.id).toSet(),
    ).linkAnchors());    Analytics.track('pack applied', {'pack': pack.id});
  }

  /// Rimuove un pack. Un'ancora che serve ancora a un altro pack non sparisce:
  /// passa a quel pack, cosi' le sue dipendenti restano agganciate.
  void removePack(String packId) {
    Analytics.track('pack removed', {'pack': packId});
    final heir = <String, String>{}; // id ancora -> pack che la eredita
    for (final t in state.tasks) {
      if (t.packId == null || t.packId == packId || t.triggerId == null)
        continue;
      final trig = state.taskById(t.triggerId!);
      if (trig != null && trig.packId == packId) heir[trig.id] = t.packId!;
    }
    final remaining = [
      for (final t in state.tasks)
        if (t.packId != packId)
          t
        else if (heir.containsKey(t.id))
          t.copyWith(packId: heir[t.id])
    ];
    _write(state.copyWith(
      tasks: remaining,
      pausedPackIds: state.pausedPackIds.where((id) => id != packId).toSet(),
    ));
  }

  /// Sospende/riattiva un pack senza perderne lo stato (toggle on/off).
  void togglePackPaused(String packId) {
    final paused = {...state.pausedPackIds};
    if (!paused.remove(packId)) paused.add(packId);
    _write(state.copyWith(pausedPackIds: paused));
  }

  /// Upgrade PRE-SCRIPTATO di una task di pack: applica il passo gia' deciso
  /// per il livello attuale. Insegna come evolvere (frequenza/finestra/qualita').
  void applyPackUpgrade(Task t) {
    final seed = packSeed(t.packId ?? '', t.packSeedKey);
    if (seed == null || t.level >= seed.upgrades.length) return;
    final lang = ref.read(localeProvider);
    final step = seed.upgrades[t.level];
    final nextLevel = t.level + 1;
    var up = t.copyWith(
      level: nextLevel,
      peakLevel: nextLevel > t.peakLevel ? nextLevel : t.peakLevel,
      streakSince: Dates.today(),
      editableUntil: Task.newEditDeadline(),
      levelHistory: [
        ...t.levelHistory,
        t.levelSnapshot(until: Dates.today()),
      ],
      criteria: step.requirements != null
          ? _mkCriteria([for (final r in step.requirements!) r(lang)])
          : t.criteria,
      days: step.days ?? t.days,
      startMin: step.start != null ? step.start! * 60 : t.startMin,
      endMin: step.end != null ? step.end! * 60 : t.endMin,
      period: step.period ?? t.period,
      windowMinutes: step.windowMinutes ?? t.windowMinutes,
    );
    if (step.toNumber && t.kind == TaskKind.complete) {
      up = up.copyWith(kind: TaskKind.measure, target: step.target ?? 1);
    } else if (step.target != null) {
      up = up.copyWith(target: step.target);
    }
    updateTask(up);
    // Albero di task (docs/obiettivi.md, 7): il level up fa nascere i rami.
    for (final key in step.unlocks) {
      _unlockBranch(up, key);
    }    Analytics.track('task leveled up', {
      'level': up.level,
      'kind': up.kind.name,
      'from_pack': true,
      'pack': t.packId ?? '',
    });
  }

  /// Fa nascere (o rinascere, se ritirato) il ramo [key] come compagna di
  /// [main], legata al suo nuovo livello. Vive nello scope dell'albero
  /// (packId), non in Core o ambienti.
  void _unlockBranch(Task main, String key) {
    final packId = main.packId;
    if (packId == null) return;
    final seed = packSeed(packId, key);
    if (seed == null) return;
    Task? existing;
    for (final t in state.tasks) {
      if (t.packId == packId && t.packSeedKey == key) existing = t;
    }
    final today = Dates.today();
    final Task branch;
    if (existing != null) {
      if (!existing.archived) return;
      branch = existing.copyWith(
        archived: false,
        companionOf: main.id,
        companionLevel: main.level,
        streakSince: today,
      );
    } else {
      branch = _taskFromSeed(seed, packId).copyWith(
        companionOf: main.id,
        companionLevel: main.level,
      );
    }
    _write(state.copyWith(
      tasks: [
        for (final t in state.tasks)
          if (t.id != branch.id) t,
        branch,
      ],
      badges: {
        ...state.badges,
        'branch:${branch.id}':
            state.badges['branch:${branch.id}'] ?? Dates.key(today),
      },
    ).linkAnchors());
  }

  /// Una task vera da un seed di blueprint (pack o albero obiettivo).
  Task _taskFromSeed(TaskSeed s, String packId, {String? name, int? tau}) {
    final lang = ref.read(localeProvider);
    final today = Dates.today();
    final isCodep = s.triggerAnchorKey != null;
    return Task(
      id: newId(),
      name: name ?? s.name(lang),
      iconKey: s.iconKey,
      description: '',
      days: s.days,
      criteria: _mkCriteria([for (final c in s.criteria) c(lang)]),
      kind: s.kind,
      reward: s.reward,
      target: s.target,
      startMin: isCodep ? 0 : s.start * 60,
      endMin: isCodep ? 23 * 60 : s.end * 60,
      period: s.period,
      tau: tau ?? 14,
      triggerAnchorKey: s.triggerAnchorKey,
      anchorKey: s.anchorKey,
      windowMinutes: s.windowMinutes,
      packId: packId,
      packSeedKey: s.localKey,
      boost: s.boost,
      level: 0,
      createdOn: today,
      streakSince: today,
      editableUntil: Task.newEditDeadline(),
    );
  }

  // --- Obiettivi -----------------------------------------------------------

  /// Crea un obiettivo libero: nome, partenza, arrivo e unita'. Curva e tempi
  /// arrivano dai dati, dopo la raccolta.
  String createGoal({
    required String name,
    required GoalUnit unit,
    required double start,
    required double target,
    String customUnit = '',
    List<String> taskIds = const [],
    String? sourceTaskId,
  }) {
    final goal = Goal(
      id: newId(),
      name: name.trim(),
      unit: unit,
      customUnit: customUnit.trim(),
      start: start,
      target: target,
      createdOn: Dates.today(),
      taskIds: taskIds,
      sourceTaskId: sourceTaskId,
      fitWeek: Dates.key(Dates.mondayOf(Dates.today())),
    );
    _write(state.copyWith(goals: [...state.goals, goal]));
    Analytics.track('goal created',
        {'unit': unit.name, 'linked_tasks': taskIds.length});
    return goal.id;
  }

  void _replaceGoal(Goal g) => _write(state.copyWith(goals: [
        for (final x in state.goals) x.id == g.id ? g : x,
      ]));

  void renameGoal(String goalId, String name) {
    final g = state.goalById(goalId);
    if (g == null || name.trim().isEmpty) return;
    _replaceGoal(g.copyWith(name: name.trim()));
  }

  /// Toglie l'obiettivo. Le task restano: perdono solo il collegamento.
  void removeGoal(String goalId) => _write(
      state.copyWith(goals: state.goals.where((x) => x.id != goalId).toList()));

  /// Rilevazione del tracker (una per giorno: la nuova sostituisce).
  /// Restituisce cosa festeggiare.
  ({bool progress, bool milestone, bool reached}) addGoalReading(
    String goalId,
    double value, {
    bool confirmed = false,
    DateTime? day,
  }) {
    final g = state.goalById(goalId);
    const none = (progress: false, milestone: false, reached: false);
    if (g == null) return none;
    final before = state.goalValue(g);
    final steps = g.reached.length;
    final k = Dates.key(day ?? Dates.today());
    _write(state.withReading(goalId, k,
        GoalReading(day: k, value: value, confirmed: confirmed)));
    final after = state.goalById(goalId)!;
    final v = state.goalValue(after);
    final dir = g.descending ? -1 : 1;
    final reached = after.awaitingChoice && !g.awaitingChoice;
    if (reached) Analytics.track('goal reached', {'unit': g.unit.name});
    return (
      progress: (v - before) * dir > 0,
      milestone: after.reached.length > steps,
      reached: reached,
    );
  }

  /// Corregge la rilevazione di un giorno, o la toglie se [value] e' null.
  /// Restituisce true se l'obiettivo, chiuso per errore, si e' riaperto.
  bool correctGoalReading(String goalId, String dayKey, double? value) {
    final before = state.goalById(goalId);
    if (before == null) return false;
    _write(state.withReading(goalId, dayKey,
        value == null ? null : GoalReading(day: dayKey, value: value)));
    return !before.active && state.goalById(goalId)!.active;
  }

  /// Obiettivo raggiunto: va nella collezione degli obiettivi raggiunti.
  void archiveGoal(String goalId) {
    final g = state.goalById(goalId);
    if (g == null || g.active) return;
    _replaceGoal(g.copyWith(status: GoalStatus.reached));
  }

  /// Obiettivo raggiunto: riparte con un nuovo traguardo e nuove tappe. Se
  /// il traguardo chiede almeno lo sforzo suggerito dall'app, il tratto e' un
  /// livello di maestria e al traguardo vale una stella. Restituisce false
  /// se il traguardo non va oltre il valore attuale.
  bool extendGoal(String goalId, double newTarget) {
    final g = state.goalById(goalId);
    if (g == null || g.active) return false;
    final from = state.goalExtensionBase(g);
    final dir = g.descending ? -1 : 1;
    if ((newTarget - from) * dir <= 0) return false;
    final suggested = state.goalExtensionSuggestion(g);
    _replaceGoal(g.extended(
      from: from,
      newTarget: newTarget,
      on: Dates.today(),
      horizon:
          extensionHorizon(state.goalLegDays(g), from, newTarget, suggested),
      mastery: isMasteryTarget(g, newTarget, suggested),
    ));
    return true;
  }

  void linkTaskToGoal(String goalId, String taskId) {
    final g = state.goalById(goalId);
    if (g == null) return;
    final t = state.taskById(taskId);
    if (t == null || state.goalHasHabit(g, t)) return;
    _replaceGoal(g.copyWith(taskIds: [...g.taskIds, taskId]));
  }

  /// Scollega l'abitudine di [taskId], con tutte le sue varianti.
  void unlinkTaskFromGoal(String goalId, String taskId) {
    final g = state.goalById(goalId);
    if (g == null) return;
    final t = state.taskById(taskId);
    final ids = {
      taskId,
      if (t != null)
        for (final x in state.variantGroupOf(t)) x.id,
    };
    _replaceGoal(g.copyWith(
      taskIds: g.taskIds.where((id) => !ids.contains(id)).toList(),
      clearSource: ids.contains(g.sourceTaskId),
    ));
  }

  /// Task trascinata nel tracker: il valore si aggiorna da solo. null = torna
  /// alle rilevazioni a mano.
  void setGoalSource(String goalId, String? taskId) {
    final g = state.goalById(goalId);
    if (g == null) return;
    _replaceGoal(taskId == null
        ? g.copyWith(clearSource: true)
        : g.copyWith(
            sourceTaskId: taskId,
            taskIds: switch (state.taskById(taskId)) {
              final t? when !state.goalHasHabit(g, t) => [...g.taskIds, taskId],
              _ => g.taskIds,
            },
          ));
  }

  /// Seed consigliata: applica il pack e collega le sue task all'obiettivo.
  void addPackForGoal(HabitPack pack, String goalId) {
    applyPack(pack);
    final g = state.goalById(goalId);
    if (g == null) return;
    final ids = [
      for (final t in state.tasks)
        if (t.packId == pack.id && !g.taskIds.contains(t.id)) t.id,
    ];
    if (ids.isEmpty) return;
    _replaceGoal(g.copyWith(taskIds: [...g.taskIds, ...ids]));
  }

  // --- Congelamento automatico ---------------------------------------------

  void acknowledgePauses() => _write(state.copyWith(pauses: [
        for (final p in state.pauses) p.copyWith(acknowledged: true),
      ]));

  void markRecapSeen() =>
      _write(state.copyWith(recapSeenWeek: Dates.key(state.lastClosedMonday)));

  /// Wrapped aperto: spegne il pallino del profilo per quel periodo.
  void markWrappedSeen(String key) {
    if (state.wrappedSeen.contains(key)) return;
    _write(state.copyWith(wrappedSeen: {...state.wrappedSeen, key}));
    Analytics.track('wrapped viewed');
  }

  // --- Esecuzione giornaliera ----------------------------------------------

  void setValue(Task task, double value, {DateTime? day}) {
    final when = day ?? DateTime.now();
    final key = Dates.key(when);
    final v = value < 0 ? 0.0 : value;
    final log = {
      for (final e in state.log.entries) e.key: {...e.value}
    };
    final entry = log.putIfAbsent(key, () => <String, double>{});
    final old = entry[task.id] ?? 0.0;
    entry[task.id] = v;

    final isTrig =
        task.kind == TaskKind.complete || task.kind == TaskKind.measure;
    bool trigDone(double x) =>
        task.kind == TaskKind.complete ? x > 0 : x >= task.target;
    final wasDone = isTrig && trigDone(old);
    final isDone = isTrig && trigDone(v);

    // Fix: se un trigger passa da fatto -> non fatto, decheck a CASCATA le
    // dipendenti (prima restavano "spuntate ma spente", ambiguo).
    if (wasDone && !isDone) {
      final undone = <String>{task.id};
      final queue = [task.id];
      while (queue.isNotEmpty) {
        final trigId = queue.removeLast();
        for (final dep in state.tasks) {
          if (dep.triggerId == null ||
              state.triggerOn(dep, when)?.id != trigId ||
              !undone.add(dep.id)) {
            continue;
          }
          if ((entry[dep.id] ?? 0) > 0) entry[dep.id] = 0.0;
          queue.add(dep.id);
        }
      }
    }

    // Finestra codipendenti: parte dal PRIMO check e NON si sposta ne' si
    // azzera con uncheck/recheck (niente estensione furba della finestra).
    var doneAt = state.doneAt;
    if (isTrig && isDone) {
      final isToday = key == Dates.key(Dates.today());
      final map = {
        for (final e in state.doneAt.entries) e.key: {...e.value}
      };
      final dayMap = map.putIfAbsent(key, () => <String, int>{});
      dayMap[task.id] ??=
          isToday ? DateTime.now().hour * 60 + DateTime.now().minute : 0;
      doneAt = map;
    }
    _write(state.copyWith(log: log, doneAt: doneAt));
    // Solo la transizione "non fatto -> fatto", e solo per oggi: le
    // correzioni sui giorni passati non sono uso quotidiano.
    if (isTrig && isDone && !wasDone && key == Dates.key(Dates.today())) {
      Analytics.track('task completed', {'kind': task.kind.name});
    }
  }

  /// Risposta data dai pulsanti di una notifica. Vale solo per il giorno
  /// della domanda: toccata il giorno dopo non segna oggi al posto di ieri,
  /// per quello c'e' la review.
  void answerReminder(ReminderReply reply) {
    final t = state.taskById(reply.taskId);
    if (t == null) return;
    final today = Dates.today();
    if (reply.dayKey != null && reply.dayKey != Dates.key(today)) return;
    if (t.kind == TaskKind.maintenance) {
      // Qui 0 = intatta. "Fatto" arriva ancora dalle notifiche programmate
      // prima dell'aggiornamento: voleva dire "rispettata".
      if (reply.answer != ReminderAnswer.broken) {
        setValue(t, 0);
      } else if (state.valueOf(t, today) == 0) {
        setValue(t, 1);
      }
      return;
    }
    if (reply.answer != ReminderAnswer.done) return;
    setValue(t, t.kind == TaskKind.measure ? t.target : 1);
  }

  /// Mantenimento: accende/spegne il bit della condizione i (0 = intatta).
  void toggleMaintenanceCondition(Task task, int index, {DateTime? day}) {
    final cur = state.valueOf(task, day ?? DateTime.now()).toInt();
    final bit = 1 << index;
    final next = (cur & bit) != 0 ? cur & ~bit : cur | bit;
    setValue(task, next.toDouble(), day: day);
  }

  /// Astinenza: alterna pulito (0) / ricaduta (1) per il giorno.
  void toggleAbstinence(Task task, {DateTime? day}) {
    final cur = state.valueOf(task, day ?? DateTime.now());
    setValue(task, cur == 0 ? 1 : 0, day: day);
  }

  void toggleDone(Task task, {DateTime? day}) {
    final current = state.valueOf(task, day ?? DateTime.now());
    setValue(task, current > 0 ? 0 : 1, day: day);
  }

  void bump(Task task, double delta, {DateTime? day}) {
    final current = state.valueOf(task, day ?? DateTime.now());
    final next = ((current + delta) * 2).round() / 2;
    setValue(task, next < 0 ? 0 : next, day: day);
  }

  // --- Livelli e vista ------------------------------------------------------

  /// Aggiorna Today senza cambiare pagina: consolida i giorni chiusi (se e'
  /// passata la mezzanotte) e ricalcola finestre e ruggine dell'ora attuale.
  void refresh() {
    // Rientro in app (resume, mezzanotte): rileva l'inattivita' (spec 16).
    final next =
        _consolidate(state.withInactivityDetected()).withWeekRecordBadges();
    if (!identical(next, state)) {
      _write(next);
    } else {
      state = state.copyWith(); // stesso contenuto, ma ridisegna
    }
  }

  /// Conferma la presenza di oggi senza spuntare task (per chi ha solo
  /// mantenimenti): segna il giorno come presente cosi' lo scoring lo valuta.
  void confirmToday() {
    final k = Dates.key(Dates.today());
    if (state.presentDays.contains(k)) return;
    _write(state.copyWith(presentDays: {...state.presentDays, k}));
  }

  void setRange(TrendRange range) => _write(state.copyWith(range: range));

  // --- Primo utilizzo -------------------------------------------------------

  void setStage(OnboardingStage stage) => _write(
      state.copyWith(onboarding: state.onboarding.copyWith(stage: stage)));

  void finishOnboarding() {
    _write(state.copyWith(onboarding: OnboardingState.finished));
    Analytics.track('onboarding completed', {
      'packs': state.appliedPackIds.toList(),
    });
  }

  /// Debug: rigioca il tutorial da capo (richiede modalita' zero per comparire).
  void restartOnboarding() =>
      _write(state.copyWith(onboarding: OnboardingState.start));
}

/// Palette dell'app: un solo tema (neon), niente piu' cambio tema.
final themeProvider = Provider<WayColors>((ref) => WayColors.dark);

/// Servizio notifiche (istanza inizializzata in main).
final notificationsProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError(
      'notificationsProvider va sovrascritto in main()'),
);

/// Filtro selezionato nella Home (sessione, non persistito).
/// Id delle card attualmente espanse in Home (mostrano la barra upgrade).
final expandedCardsProvider = StateProvider<Set<String>>((ref) => <String>{});

final homeFilterProvider =
    StateProvider<HomeFilter>((ref) => HomeFilter.disponibili);

const _localeKey = 'way.locale';

/// Lingua dell'app: quella scelta in Account, altrimenti quella del telefono.
AppLang startLang(SharedPreferences prefs, {List<Locale>? device}) {
  final saved = prefs.getString(_localeKey);
  for (final l in AppLang.values) {
    if (l.name == saved) return l;
  }
  return AppLang.fromDevice(device ?? PlatformDispatcher.instance.locales);
}

final localeProvider =
    NotifierProvider<LocaleController, AppLang>(LocaleController.new);

class LocaleController extends Notifier<AppLang> {
  @override
  AppLang build() => startLang(ref.read(prefsProvider));

  void set(AppLang lang) {
    final changed = lang != state;
    ref.read(prefsProvider).setString(_localeKey, lang.name);
    state = lang;
    if (changed) Analytics.track('language changed', {'language': lang.name});
  }
}

/// Vibrazione al tocco, ai traguardi e agli avvisi (issue 47). Accesa di
/// default; tiene allineato [WayHaptics.enabled], che i premi leggono senza ref.
final hapticsEnabledProvider = NotifierProvider<_PrefToggle, bool>(
    () => _PrefToggle('way.haptics', onSet: (v) => WayHaptics.enabled = v));

/// Capsule attive su ruggine, bonus e record (issue 47). Accese di default.
final progressAlertsEnabledProvider =
    NotifierProvider<_PrefToggle, bool>(() => _PrefToggle('way.progressAlerts'));

class _PrefToggle extends Notifier<bool> {
  _PrefToggle(this._key, {this.onSet});

  final String _key;
  final void Function(bool)? onSet;

  @override
  bool build() {
    final v = ref.read(prefsProvider).getBool(_key) ?? true;
    onSet?.call(v);
    return v;
  }

  void set(bool v) {
    ref.read(prefsProvider).setBool(_key, v);
    onSet?.call(v);
    state = v;
  }
}

/// Consenso alle statistiche d'uso anonime (PostHog). null = mai chiesto:
/// vale come "no" finche' l'utente non risponde.
const analyticsConsentKey = 'way.analytics.consent';

final analyticsConsentProvider =
    NotifierProvider<AnalyticsConsentController, bool?>(
        AnalyticsConsentController.new);

class AnalyticsConsentController extends Notifier<bool?> {
  @override
  bool? build() => ref.read(prefsProvider).getBool(analyticsConsentKey);

  void set(bool v) {
    ref.read(prefsProvider).setBool(analyticsConsentKey, v);
    state = v;
    Analytics.setEnabled(v);
  }
}

/// Avvisi sui progressi: la base (ultima ruggine/bonus annunciati) vive in
/// SharedPreferences, cosi' sopravvive ai riavvii.
final progressAlertsProvider =
    Provider<ProgressAlerts>((ref) => ProgressAlerts(ref.read(prefsProvider)));

/// Richiesta di recensione dopo una giornata al 100%.
final reviewPromptProvider =
    Provider<ReviewPrompt>((ref) => ReviewPrompt(ref.read(prefsProvider)));
