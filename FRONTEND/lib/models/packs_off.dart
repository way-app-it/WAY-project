import 'app_data.dart';

/// Pack fuori dall'app (vedi packsEnabled in data/packs.dart): le task
/// arrivate da un pack diventano task normali.
extension PacksOff on AppData {
  /// Stacca le task dal loro pack senza cambiare cosa hai davanti ogni giorno:
  /// - quelle attive passano nella Core session e negli ambienti che non la
  ///   usano, perche' un pack valeva ovunque;
  /// - quelle di un pack sospeso restano salvate, fuori dalla Core session.
  /// Id, livelli e storico non si toccano. [Task.packSeedKey] resta: e' unica
  /// tra i pack, quindi dice ancora da dove viene la task.
  AppData withPacksDetached() {
    if (appliedPackIds.isEmpty && pausedPackIds.isEmpty) return this;
    final active = {
      for (final t in tasks)
        if (t.packId != null &&
            !pausedPackIds.contains(t.packId) &&
            !(t.archived && t.isCompanion)) // ramo ritirato da un level down
          t.id,
    };
    // Chi dipende da una task di un pack sospeso la teneva in vista (vedi
    // tasksInScope): il trigger va dove sta la dipendente.
    List<String> withTriggers(Iterable<String> ids) {
      final out = {...ids};
      final queue = [...out];
      while (queue.isNotEmpty) {
        final trig = taskById(taskById(queue.removeLast())?.triggerId ?? '');
        if (trig == null || trig.packId == null || trig.archived) continue;
        if (active.contains(trig.id)) continue; // gia' ovunque
        if (out.add(trig.id)) queue.add(trig.id);
      }
      return out.toList();
    }

    return copyWith(
      tasks: [
        for (final t in tasks)
          t.packId == null ? t : t.copyWith(clearPack: true),
      ],
      coreIds: withTriggers([...coreIds, ...active]),
      places: [
        for (final p in places)
          p.copyWith(
              taskIds: withTriggers([...p.taskIds, if (!p.useCore) ...active])),
      ],
      pausedPackIds: const {},
    );
  }
}
