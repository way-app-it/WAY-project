import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../theme/way_theme.dart';
import 'day_chart.dart';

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

/// I cambi d'ambiente fra i punti [start]..[end] (inclusi) di [pts].
List<DayPoint> envChangesIn(List<DayPoint> pts, int start, int end) => [
      for (var i = start.clamp(0, pts.length); i <= end && i < pts.length; i++)
        if (pts[i].envChange != null) pts[i],
    ];

/// Legenda sotto un grafico: i cambi d'ambiente nella finestra visibile,
/// con la data e l'ambiente in cui si entra. Vuota se non ce ne sono.
class EnvChangeLegend extends StatelessWidget {
  const EnvChangeLegend({super.key, required this.changes});
  final List<DayPoint> changes;

  @override
  Widget build(BuildContext context) {
    if (changes.isEmpty) return const SizedBox.shrink();
    final c = context.c;
    final s = context.s;
    String dm(DateTime d) => '${d.day}/${d.month}';
    final shown = changes.length > 3
        ? changes.sublist(changes.length - 3)
        : changes;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 2,
          height: 12,
          margin: const EdgeInsets.only(top: 1, right: 6),
          color: c.advice,
        ),
        Expanded(
          child: Text(
            '${s.envChangeCaps} · '
            '${shown.map((p) => '${dm(p.day)} ▸ ${p.envChange}').join('  ·  ')}'
            '${changes.length > shown.length ? '  (+${changes.length - shown.length})' : ''}',
            style: WayFonts.mono(size: 9, color: c.inkSoft),
          ),
        ),
      ]),
    );
  }
}

/// Media dei valori dall'ultimo cambio d'ambiente in [pts] (fino all'ultimo
/// punto); null se non c'e' nessun cambio.
({DateTime since, String env, double avg})? avgSinceLastEnvChange(
    List<DayPoint> pts) {
  for (var i = pts.length - 1; i >= 1; i--) {
    final e = pts[i].envChange;
    if (e == null) continue;
    var sum = 0.0;
    for (var k = i; k < pts.length; k++) {
      sum += pts[k].value;
    }
    return (
      since: Dates.dayOf(pts[i].day),
      env: e,
      avg: sum / (pts.length - i),
    );
  }
  return null;
}
