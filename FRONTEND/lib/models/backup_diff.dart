import 'dart:convert';

import 'app_data.dart';
import 'models.dart';

/// Confronto fra i dati sul telefono e quelli di un backup: serve a dire
/// all'utente che cosa perderebbe PRIMA di sostituire tutto. Solo calcoli,
/// niente UI e niente scritture.

/// Riepilogo di un archivio, per la colonna "telefono" e la colonna "backup".
class DataSummary {
  const DataSummary({
    required this.tasks,
    required this.goals,
    required this.places,
    required this.days,
    required this.lastDay,
  });

  factory DataSummary.of(AppData d) {
    final logged = _loggedDays(d);
    final all = [
      ...logged.keys,
      ...d.presentDays,
      for (final g in d.goals) ...g.readings.map((r) => r.day),
    ];
    return DataSummary(
      tasks: d.tasks.where((t) => !t.archived).length,
      goals: d.goals.length,
      places: d.places.length,
      days: logged.length,
      // Le dataKey (yyyy-mm-dd) si ordinano come testo.
      lastDay: all.isEmpty
          ? null
          : all.reduce((a, b) => a.compareTo(b) >= 0 ? a : b),
    );
  }

  final int tasks;
  final int goals;
  final int places;

  /// Giorni con almeno una registrazione.
  final int days;

  /// dataKey dell'ultimo giorno d'uso, null se non ce n'e' nessuno.
  final String? lastDay;
}

/// Vero se non c'e' niente da perdere: nessuna task, obiettivo, ambiente,
/// registrazione o badge. Le presenze da sole non contano.
bool isEmptyData(AppData d) =>
    d.tasks.isEmpty &&
    d.goals.isEmpty &&
    d.places.isEmpty &&
    d.badges.isEmpty &&
    _loggedDays(d).isEmpty;

class BackupDiff {
  const BackupDiff({
    required this.current,
    required this.backup,
    required this.currentIsEmpty,
    required this.backupIsEmpty,
    required this.isOlder,
    required this.lostTasks,
    required this.lostGoals,
    required this.lostPlaces,
    required this.lostDays,
    required this.lostReadings,
    required this.lostBadges,
    required this.hasOtherEdits,
  });

  factory BackupDiff.between(AppData current, AppData backup) {
    final cur = DataSummary.of(current);
    final bak = DataSummary.of(backup);
    final curLast = cur.lastDay ?? '';
    final bakLast = bak.lastDay ?? '';

    final bakTasks = {for (final t in backup.tasks) t.id: t};
    final bakGoals = {for (final g in backup.goals) g.id: g};
    final bakPlaces = {for (final p in backup.places) p.id: p};
    final bakLog = _loggedDays(backup);

    var lostDays = 0;
    for (final e in _loggedDays(current).entries) {
      final other = bakLog[e.key] ?? const <String, double>{};
      if (e.value.entries.any((v) => other[v.key] != v.value)) lostDays++;
    }

    var lostReadings = 0;
    for (final g in current.goals) {
      final other = bakGoals[g.id];
      if (other == null) continue; // gia' contato fra gli obiettivi persi
      final kept = {for (final r in other.readings) (r.day, r.value)};
      lostReadings +=
          g.readings.where((r) => !kept.contains((r.day, r.value))).length;
    }

    // Le task che mancano nel backup sono gia' contate: la loro assenza da
    // Core, ambienti e obiettivi non e' una modifica in piu'.
    List<String> kept(List<String> ids) =>
        ids.where(bakTasks.containsKey).toList();

    // Una definizione diversa e' un conflitto solo se il backup non e' piu'
    // recente: altrimenti e' semplicemente la versione aggiornata.
    final hasOtherEdits = bakLast.compareTo(curLast) <= 0 &&
        (current.tasks.any((t) {
              final o = bakTasks[t.id];
              return o != null && _taskConfig(o) != _taskConfig(t);
            }) ||
            current.goals.any((g) {
              final o = bakGoals[g.id];
              return o != null &&
                  (o.name != g.name ||
                      o.start != g.start ||
                      o.target != g.target ||
                      !_sameItems(o.taskIds, kept(g.taskIds)));
            }) ||
            current.places.any((p) {
              final o = bakPlaces[p.id];
              return o != null &&
                  (o.name != p.name ||
                      o.glyphKey != p.glyphKey ||
                      o.description != p.description ||
                      o.useCore != p.useCore ||
                      !_sameItems(o.taskIds, kept(p.taskIds)));
            }) ||
            !_sameItems(backup.coreIds, kept(current.coreIds)));

    return BackupDiff(
      current: cur,
      backup: bak,
      currentIsEmpty: isEmptyData(current),
      backupIsEmpty: isEmptyData(backup),
      isOlder: bakLast.compareTo(curLast) < 0,
      lostTasks: current.tasks.where((t) => !bakTasks.containsKey(t.id)).length,
      lostGoals: current.goals.where((g) => !bakGoals.containsKey(g.id)).length,
      lostPlaces:
          current.places.where((p) => !bakPlaces.containsKey(p.id)).length,
      lostDays: lostDays,
      lostReadings: lostReadings,
      lostBadges:
          current.badges.keys.where((b) => !backup.badges.containsKey(b)).length,
      hasOtherEdits: hasOtherEdits,
    );
  }

  final DataSummary current;
  final DataSummary backup;
  final bool currentIsEmpty;
  final bool backupIsEmpty;

  /// L'ultimo giorno d'uso nel backup viene prima di quello sul telefono.
  final bool isOlder;

  final int lostTasks;
  final int lostGoals;
  final int lostPlaces;

  /// Giorni registrati qui che nel backup mancano o hanno valori diversi.
  final int lostDays;
  final int lostReadings;
  final int lostBadges;

  /// Task, obiettivi, ambienti o Core presenti in entrambi ma modificati.
  final bool hasOtherEdits;

  bool get isConflict =>
      lostTasks > 0 ||
      lostGoals > 0 ||
      lostPlaces > 0 ||
      lostDays > 0 ||
      lostReadings > 0 ||
      lostBadges > 0 ||
      hasOtherEdits;

  /// Serve l'avviso di sovrascrizione con conferma esplicita. Su un telefono
  /// senza dati non si perde niente: basta la conferma semplice.
  bool get needsWarning =>
      !currentIsEmpty && (backupIsEmpty || isOlder || isConflict);
}

/// Registrazioni diverse da zero, per giorno: uno zero e' una spunta tolta.
Map<String, Map<String, double>> _loggedDays(AppData d) {
  final out = <String, Map<String, double>>{};
  for (final e in d.log.entries) {
    final values = {
      for (final v in e.value.entries)
        if (v.value != 0) v.key: v.value,
    };
    if (values.isNotEmpty) out[e.key] = values;
  }
  return out;
}

bool _sameItems(List<String> a, List<String> b) =>
    a.toSet().containsAll(b) && b.toSet().containsAll(a);

/// Le scelte dell'utente su una task. Restano fuori i contatori che l'app
/// aggiorna da sola (ruggine, fallimenti, dormienza...): cambiano senza che
/// nessuno abbia toccato niente e farebbero scattare falsi conflitti.
String _taskConfig(Task t) {
  const keys = [
    'name', 'iconKey', 'description', 'days', 'criteria', 'kind', 'reward', //
    'target', 'startMin', 'endMin', 'period', 'archived', 'level',
    'triggerId', 'windowMinutes', 'companionOf', 'companionLevel', 'boost',
    'variantOf',
  ];
  final j = t.toJson();
  return jsonEncode([for (final k in keys) j[k]]);
}
