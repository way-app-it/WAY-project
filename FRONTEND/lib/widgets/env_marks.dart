import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models/app_data.dart';

/// Ambiente di ogni giorno per [buildDayPoints]: la chiave e' l'id
/// dell'ambiente ('' = nessun ambiente), l'etichetta il nome da mostrare sul
/// grafico. Null per i giorni senza registrazione.
({String key, String label})? Function(DateTime) envOfDay(
    BuildContext context, AppData data) {
  final s = context.s;
  return (d) {
    final m = data.placeMarkOn(d);
    if (m == null) return null;
    final label =
        m.name ?? (m.id.isEmpty ? s.noPlaceShort : s.envRemoved);
    return (key: m.id, label: label);
  };
}
