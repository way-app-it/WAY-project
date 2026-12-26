import 'package:flutter/material.dart';

import '../data/glyphs.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';

/// Ambiente di ogni giorno per [buildDayPoints]: la chiave e' l'id
/// dell'ambiente ('' = nessun ambiente), poi il nome e l'icona da mostrare
/// sul grafico. Null per i giorni senza registrazione.
({String key, String label, IconData icon})? Function(DateTime) envOfDay(
    BuildContext context, AppData data) {
  final s = context.s;
  return (d) {
    final m = data.placeMarkOn(d);
    if (m == null) return null;
    final label =
        m.name ?? (m.id.isEmpty ? s.noPlaceShort : s.envRemoved);
    // Senza ambiente vale l'icona del Core, come in Home.
    var icon = m.id.isEmpty ? Icons.hub_outlined : Icons.place_outlined;
    for (final p in data.places) {
      if (p.id == m.id) icon = placeGlyph(p.glyphKey);
    }
    return (key: m.id, label: label, icon: icon);
  };
}
