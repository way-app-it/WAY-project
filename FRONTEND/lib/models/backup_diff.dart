import 'dart:convert';

import 'app_data.dart';
import 'models.dart';

/// Confronto fra i dati sul telefono e quelli di un backup: decide se serve
/// l'avviso di sovrascrizione PRIMA di sostituire tutto. Solo calcoli, niente
/// UI e niente scritture.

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
    required this.currentDays,
    required this.backupDays,
    required this.currentIsEmpty,
    required this.backupIsEmpty,
    required this.isOlder,
    required this.isConflict,
  });

  factory BackupDiff.between(AppData current, AppData backup) {
    final curLog = _loggedDays(current);
    final bakLog = _loggedDays(backup);
    final lastDays = _lastDay(backup).compareTo(_lastDay(current));
    return BackupDiff(
      currentDays: curLog.length,
      backupDays: bakLog.length,
      currentIsEmpty: isEmptyData(current),
      backupIsEmpty: isEmptyData(backup),
      isOlder: lastDays < 0,
      // Una definizione diversa e' un conflitto solo se il backup non e' piu'
      // recente: altrimenti e' semplicemente la versione aggiornata.
      isConflict: _losesData(current, backup, curLog, bakLog) ||
          (lastDays <= 0 && _hasOtherEdits(current, backup)),
    );
  }

  /// Giorni con almeno una registrazione.
  final int currentDays;
  final int backupDays;

  final bool currentIsEmpty;
  final bool backupIsEmpty;

  /// L'ultimo giorno d'uso nel backup viene prima di quello sul telefono.
  final bool isOlder;

  /// Sul telefono c'e' qualcosa che nel backup manca o e' diverso.
  final bool isConflict;

  /// Serve l'avviso di sovrascrizione. Su un telefono senza dati non si perde
  /// niente: basta la domanda semplice.
  bool get needsWarning =>
      !currentIsEmpty && (backupIsEmpty || isOlder || isConflict);
}

/// dataKey dell'ultimo giorno d'uso, '' se non ce n'e' nessuno. Le dataKey
/// (yyyy-mm-dd) si ordinano come testo.
String _lastDay(AppData d) => [
      ..._loggedDays(d).keys,
      ...d.presentDays,
      for (final g in d.goals) ...g.readings.map((r) => r.day),
    ].fold('', (a, b) => a.compareTo(b) >= 0 ? a : b);

bool _losesData(
  AppData current,
  AppData backup,
  Map<String, Map<String, double>> curLog,
  Map<String, Map<String, double>> bakLog,
) {
  final tasks = {for (final t in backup.tasks) t.id};
  final places = {for (final p in backup.places) p.id};
  final readings = {
    for (final g in backup.goals)
      g.id: {for (final r in g.readings) (r.day, r.value)},
  };
  return current.tasks.any((t) => !tasks.contains(t.id)) ||
      current.places.any((p) => !places.contains(p.id)) ||
      current.badges.keys.any((b) => !backup.badges.containsKey(b)) ||
      current.goals.any((g) {
        final kept = readings[g.id];
        return kept == null ||
            g.readings.any((r) => !kept.contains((r.day, r.value)));
      }) ||
      curLog.entries.any((day) => day.value.entries
          .any((v) => bakLog[day.key]?[v.key] != v.value));
}

/// Task, obiettivi, ambienti o Core presenti in entrambi ma modificati.
bool _hasOtherEdits(AppData current, AppData backup) {
  final tasks = {for (final t in backup.tasks) t.id: t};
  final goals = {for (final g in backup.goals) g.id: g};
  final places = {for (final p in backup.places) p.id: p};
  return current.tasks.any((t) {
        final o = tasks[t.id];
        return o != null && _taskConfig(o) != _taskConfig(t);
      }) ||
      current.goals.any((g) {
        final o = goals[g.id];
        return o != null &&
            (o.name != g.name ||
                o.start != g.start ||
                o.target != g.target ||
                !_sameItems(o.taskIds, g.taskIds));
      }) ||
      current.places.any((p) {
        final o = places[p.id];
        return o != null &&
            (o.name != p.name ||
                o.glyphKey != p.glyphKey ||
                o.description != p.description ||
                o.useCore != p.useCore ||
                !_sameItems(o.taskIds, p.taskIds));
      }) ||
      !_sameItems(backup.coreIds, current.coreIds);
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
    'triggerId', 'windowMinutes', 'windowEndMin', 'companionOf',
    'companionLevel', 'boost', 'variantOf',
  ];
  final j = t.toJson();
  return jsonEncode([for (final k in keys) j[k]]);
}
