import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../sheets/sheets.dart';
import '../theme/way_theme.dart';
import 'common.dart';

/// Passo minimo della finestra oraria (minuti).
const int windowStepMin = 5;

/// Passo dei tasti +/- (minuti): rapido per gli aggiustamenti grossi, il
/// dettaglio a 5 minuti si sceglie dalla rotella.
const int windowQuickStepMin = 15;

/// Arrotonda [m] al passo di [windowStepMin] e lo tiene nella giornata.
int snapMinute(int m) {
  final s = (m / windowStepMin).round() * windowStepMin;
  return s.clamp(0, dayEndMin);
}

/// Nuova finestra dopo aver cambiato l'inizio: se supera la fine, la fine
/// scorre in avanti (almeno un passo di finestra).
({int start, int end}) withStart(int start, int end) {
  final s = snapMinute(start).clamp(0, dayEndMin - windowStepMin);
  final e = end <= s ? s + windowStepMin : end;
  return (start: s, end: e);
}

/// Nuova finestra dopo aver cambiato la fine: se scende sotto l'inizio,
/// l'inizio scorre indietro.
({int start, int end}) withEnd(int start, int end) {
  final e = snapMinute(end).clamp(windowStepMin, dayEndMin);
  final s = start >= e ? e - windowStepMin : start;
  return (start: s, end: e);
}

/// Durata leggibile di una finestra: "45 min", "2 h", "2 h 30".
String windowLength(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
}

/// Editor della finestra oraria a passi di 5 minuti: due caselle (dalle /
/// alle). Tocco sull'orario = rotella ore + minuti; +/- = 15 minuti.
/// Con [allowAllDay] il pulsante "Tutto il giorno" imposta 00:00-24:00; ritoccarlo riporta
/// all'orario di prima.
class TimeWindowEditor extends StatefulWidget {
  const TimeWindowEditor({
    super.key,
    required this.startMin,
    required this.endMin,
    required this.onChanged,
    this.allowAllDay = false,
  });

  final bool allowAllDay;
  final int startMin;
  final int endMin;
  final void Function(int startMin, int endMin) onChanged;

  @override
  State<TimeWindowEditor> createState() => _TimeWindowEditorState();
}

class _TimeWindowEditorState extends State<TimeWindowEditor> {
  // Orario da ripristinare quando si spegne "Tutto il giorno" (di partenza
  // quello di default di una task nuova).
  ({int start, int end}) _previous =
      (start: defaultStartMin, end: defaultEndMin);

  int get startMin => widget.startMin;
  int get endMin => widget.endMin;
  bool get _allDay => isAllDayWindow(startMin, endMin);

  void onChanged(int start, int end) => widget.onChanged(start, end);

  void _toggleAllDay() {
    if (_allDay) {
      onChanged(_previous.start, _previous.end);
    } else {
      _previous = (start: startMin, end: endMin);
      onChanged(0, dayEndMin);
    }
  }

  void _setStart(int v) {
    final w = withStart(v, endMin);
    onChanged(w.start, w.end);
  }

  void _setEnd(int v) {
    final w = withEnd(startMin, v);
    onChanged(w.start, w.end);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final len = endMin - startMin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.allowAllDay) ...[
          _AllDayButton(selected: _allDay, onTap: _toggleAllDay),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: _TimeTile(
                key: const ValueKey('time-start'),
                label: context.s.fromHour,
                minute: startMin,
                onPick: () async {
                  final v = await showMinuteWheelSheet(context,
                      title: context.s.fromHour,
                      initial: startMin,
                      max: dayEndMin - windowStepMin);
                  if (v != null) _setStart(v);
                },
                onStep: (d) => _setStart(startMin + d),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TimeTile(
                key: const ValueKey('time-end'),
                label: context.s.toHour,
                minute: endMin,
                onPick: () async {
                  final v = await showMinuteWheelSheet(context,
                      title: context.s.toHour,
                      initial: endMin,
                      min: windowStepMin);
                  if (v != null) _setEnd(v);
                },
                onStep: (d) => _setEnd(endMin + d),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.schedule_rounded, size: 13, color: c.inkFaint),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                context.s.windowLengthNote(windowLength(len)),
                style: WayFonts.mono(size: 10, color: c.inkFaint),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Prima scadenza fissa possibile dopo [trigger]: un passo oltre l'inizio della
/// sua finestra (prima non lo si puo' completare). Se anche il trigger dipende
/// da un'altra task il suo inizio non si conosce.
int minDeadlineAfter(Task? trigger) =>
    trigger == null || trigger.isCodependent
        ? windowStepMin
        : (trigger.startMin + windowStepMin)
            .clamp(windowStepMin, dayEndMin - windowStepMin);

/// Scadenza proposta quando si sceglie "Entro un orario".
const int defaultDeadlineMin = 12 * 60;

/// Tiene la scadenza [m] tra la prima possibile e le 23:55 (la mezzanotte e'
/// gia' "nessun limite").
int clampDeadline(int m, Task? trigger) =>
    snapMinute(m).clamp(minDeadlineAfter(trigger), dayEndMin - windowStepMin);

/// Scadenza fissa della finestra di una task collegata: stessa casella e
/// stessa rotella dell'orario fisso.
class DeadlineEditor extends StatelessWidget {
  const DeadlineEditor({
    super.key,
    required this.endMin,
    required this.trigger,
    required this.onChanged,
  });

  final int endMin;
  final Task? trigger;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void set(int v) => onChanged(clampDeadline(v, trigger));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TimeTile(
          key: const ValueKey('time-deadline'),
          label: context.s.winDeadline,
          minute: endMin,
          onPick: () async {
            final v = await showMinuteWheelSheet(context,
                title: context.s.winDeadline,
                initial: endMin,
                min: minDeadlineAfter(trigger),
                max: dayEndMin - windowStepMin);
            if (v != null) set(v);
          },
          onStep: (d) => set(endMin + d),
        ),
        const SizedBox(height: 8),
        Text(
          context.s.winDeadlineNote(trigger?.name ?? '', hhmm(endMin)),
          style: WayFonts.ui(size: 11, color: c.inkFaint),
        ),
      ],
    );
  }
}

class _AllDayButton extends StatelessWidget {
  const _AllDayButton({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: const ValueKey('time-all-day'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            color: selected ? c.accentTint : c.surface2,
            border: Border.all(color: selected ? c.accent : c.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.s.allDay,
                  style: WayFonts.ui(
                      size: 13.5,
                      weight: FontWeight.w600,
                      color: selected ? c.accent : c.ink),
                ),
              ),
              Icon(selected ? Icons.check_circle : Icons.radio_button_off,
                  size: 20, color: selected ? c.accent : c.inkFaint),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    super.key,
    required this.label,
    required this.minute,
    required this.onPick,
    required this.onStep,
  });

  final String label;
  final int minute;
  final VoidCallback onPick;
  final void Function(int delta) onStep;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: onPick,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label.toUpperCase(),
                        style: WayFonts.label(color: c.inkFaint, size: 8.5)),
                    Row(
                      children: [
                        Text(hhmm(minute),
                            style: WayFonts.display(size: 16, color: c.ink)),
                        const SizedBox(width: 3),
                        Icon(Icons.expand_more_rounded,
                            size: 16, color: c.inkFaint),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          _key(context, Icons.remove_rounded, () => onStep(-windowQuickStepMin)),
          const SizedBox(width: 6),
          _key(context, Icons.add_rounded, () => onStep(windowQuickStepMin)),
        ],
      ),
    );
  }

  Widget _key(BuildContext context, IconData icon, VoidCallback onTap) {
    final c = context.c;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surface3,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 16, color: c.inkSoft),
      ),
    );
  }
}

/// Foglio con la rotella ore + minuti (a passi di 5). Ritorna il minuto del
/// giorno scelto, null se chiuso senza confermare. Le 24 valgono solo 24:00.
Future<int?> showMinuteWheelSheet(
  BuildContext context, {
  required String title,
  required int initial,
  int min = 0,
  int max = dayEndMin,
}) =>
    showAppSheet<int>(
      context,
      builder: (ctx) => _MinuteWheel(
          title: title, initial: snapMinute(initial), min: min, max: max),
    );

class _MinuteWheel extends StatefulWidget {
  const _MinuteWheel({
    required this.title,
    required this.initial,
    required this.min,
    required this.max,
  });

  final String title;
  final int initial;
  final int min;
  final int max;

  @override
  State<_MinuteWheel> createState() => _MinuteWheelState();
}

class _MinuteWheelState extends State<_MinuteWheel> {
  static const int _slots = 60 ~/ windowStepMin;

  late int _h = widget.initial ~/ 60;
  late int _m = widget.initial % 60;
  late final _hCtrl = FixedExtentScrollController(initialItem: _h);
  late final _mCtrl =
      FixedExtentScrollController(initialItem: _m ~/ windowStepMin);

  int get _value => (_h * 60 + _m).clamp(widget.min, widget.max);

  @override
  void dispose() {
    _hCtrl.dispose();
    _mCtrl.dispose();
    super.dispose();
  }

  void _setHour(int h) {
    setState(() => _h = h);
    // Alle 24 esiste solo :00 (mezzanotte).
    if (h == 24 && _m != 0) {
      _mCtrl.animateToItem(0,
          duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    }
  }

  Widget _wheel({
    required FixedExtentScrollController ctrl,
    required int count,
    required String Function(int) label,
    required bool Function(int) enabled,
    required ValueChanged<int> onChanged,
    required Key key,
  }) {
    final c = context.c;
    return SizedBox(
      width: 86,
      child: CupertinoPicker.builder(
        key: key,
        scrollController: ctrl,
        itemExtent: 40,
        diameterRatio: 1.4,
        squeeze: 1.1,
        selectionOverlay: const SizedBox.shrink(),
        onSelectedItemChanged: onChanged,
        childCount: count,
        itemBuilder: (_, i) => Center(
          child: Text(
            label(i),
            style: WayFonts.display(
              size: 24,
              color: enabled(i) ? c.ink : c.inkFaint.withValues(alpha: 0.5),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final value = _value;
    final adjusted = value != _h * 60 + _m;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title.toUpperCase(),
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 4),
          Text(hhmm(value), style: WayFonts.display(size: 30, color: c.ink)),
          const SizedBox(height: 10),
          SizedBox(
            height: 200,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Banda di selezione, nei colori dell'app.
                Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: c.accentTint,
                    border: Border.all(color: c.accentSoft),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _wheel(
                      key: const ValueKey('wheel-hours'),
                      ctrl: _hCtrl,
                      count: 25,
                      label: (i) => i.toString().padLeft(2, '0'),
                      enabled: (i) =>
                          i * 60 <= widget.max && i * 60 + 55 >= widget.min,
                      onChanged: _setHour,
                    ),
                    Text(':',
                        style: WayFonts.display(size: 24, color: c.inkSoft)),
                    _wheel(
                      key: const ValueKey('wheel-minutes'),
                      ctrl: _mCtrl,
                      count: _slots,
                      label: (i) =>
                          (i * windowStepMin).toString().padLeft(2, '0'),
                      enabled: (i) => _h < 24 || i == 0,
                      onChanged: (i) =>
                          setState(() => _m = i * windowStepMin),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            adjusted ? context.s.timeAdjustedNote : context.s.timeStepNote,
            textAlign: TextAlign.center,
            style: WayFonts.mono(size: 10, color: c.inkFaint),
          ),
          const SizedBox(height: 14),
          PrimaryButton(
            label: context.s.confirm,
            onPressed: () => Navigator.of(context).pop(value),
          ),
        ],
      ),
    );
  }
}
