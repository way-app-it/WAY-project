import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../models/models.dart';
import '../l10n/strings.dart';
import '../theme/way_theme.dart';
import 'common.dart';
import 'time_window_picker.dart';

/// Editor del dominio di una task, in stile Sabus mobile: giorni della
/// settimana, tipologia (giornaliera / settimanale) e finestra oraria.
class DomainEditor extends StatelessWidget {
  const DomainEditor({
    super.key,
    required this.days,
    required this.period,
    required this.startMin,
    required this.endMin,
    required this.onToggleDay,
    required this.onPeriod,
    required this.onWindow,
    this.allowAllDay = false,
  });

  final List<int> days;
  final DomainPeriod period;
  /// Finestra oraria in minuti dal mezzanotte (passi di 5 minuti).
  final int startMin;
  final int endMin;
  final void Function(int index) onToggleDay;
  final void Function(DomainPeriod period) onPeriod;
  final void Function(int startMin, int endMin) onWindow;

  /// Mostra il pulsante "Tutto il giorno" ([kindAllowsAllDay]).
  final bool allowAllDay;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.s.codepDaysLabel, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: GestureDetector(
                    onTap: () => onToggleDay(i),
                    child: Container(
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: days.contains(i) ? c.accent : c.surface2,
                        border: Border.all(color: days.contains(i) ? c.accent : c.line),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        Dates.dayShort[i],
                        style: WayFonts.mono(
                          size: 12,
                          weight: FontWeight.w700,
                          color: days.contains(i) ? c.onSolid : c.inkSoft,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text(context.s.frequencyCaps, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 8),
        Segmented<DomainPeriod>(
          values: DomainPeriod.values,
          labels: [context.s.periodDaily, context.s.periodWeekly],
          selected: period,
          onChanged: onPeriod,
        ),
        const SizedBox(height: 6),
        Text(
          period == DomainPeriod.daily
              ? context.s.periodDailyNote
              : context.s.periodWeeklyNote,
          style: WayFonts.mono(size: 10, color: c.inkFaint),
        ),
        const SizedBox(height: 18),
        Text(context.s.hoursCaps, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 8),
        TimeWindowEditor(
          startMin: startMin,
          endMin: endMin,
          onChanged: onWindow,
          allowAllDay: allowAllDay,
        ),
      ],
    );
  }
}
