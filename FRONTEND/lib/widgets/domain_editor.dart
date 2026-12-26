import 'package:flutter/material.dart';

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
    this.onPeriod,
    required this.onWindow,
    this.allowAllDay = false,
  });

  final List<int> days;
  final DomainPeriod period;
  /// Finestra oraria in minuti dal mezzanotte (passi di 5 minuti).
  final int startMin;
  final int endMin;
  final void Function(int index) onToggleDay;

  /// null = la frequenza non si cambia da qui e non si mostra.
  final void Function(DomainPeriod period)? onPeriod;
  final void Function(int startMin, int endMin) onWindow;

  /// Mostra il pulsante "Tutto il giorno" ([kindAllowsAllDay]).
  final bool allowAllDay;

  /// Accende i giorni mancanti; se ci sono gia' tutti li spegne.
  void _toggleEveryDay() {
    final missing = [
      for (var i = 0; i < 7; i++)
        if (!days.contains(i)) i,
    ];
    for (final i in missing.isEmpty ? [0, 1, 2, 3, 4, 5, 6] : missing) {
      onToggleDay(i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(context.s.codepDaysLabel,
                  style: WayFonts.label(color: c.inkFaint, size: 9.5)),
            ),
            _EveryDayButton(
              selected: days.toSet().length == 7,
              onTap: _toggleEveryDay,
            ),
          ],
        ),
        const SizedBox(height: 4),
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
                        context.s.dayShort[i],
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
        if (onPeriod != null) ...[
          const SizedBox(height: 18),
          Text(context.s.frequencyCaps,
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 8),
          Segmented<DomainPeriod>(
            values: DomainPeriod.values,
            labels: [context.s.periodDaily, context.s.periodWeekly],
            selected: period,
            onChanged: onPeriod!,
          ),
          const SizedBox(height: 6),
          Text(
            period == DomainPeriod.daily
                ? context.s.periodDailyNote
                : context.s.periodWeeklyNote,
            style: WayFonts.mono(size: 10, color: c.inkFaint),
          ),
        ],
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

class _EveryDayButton extends StatelessWidget {
  const _EveryDayButton({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: const ValueKey('days-every'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 2, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(selected ? Icons.check_circle : Icons.radio_button_off,
                  size: 17, color: selected ? c.accent : c.inkFaint),
              const SizedBox(width: 6),
              Text(
                context.s.everyDay,
                style: WayFonts.ui(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: selected ? c.accent : c.inkSoft),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
