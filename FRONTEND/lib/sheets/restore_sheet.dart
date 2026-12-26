import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/backup_diff.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import 'sheets.dart';

/// "26 dicembre, 21:03": quando e' stato salvato un backup.
String backupMoment(S s, DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${_day(s, t)}, ${two(t.hour)}:${two(t.minute)}';
}

String _day(S s, DateTime d) {
  final month = s.months[d.month - 1];
  // In inglese il mese resta maiuscolo, nelle altre lingue no.
  final name = s.lang == AppLang.en ? month : month.toLowerCase();
  final year = d.year == Dates.today().year ? '' : ' ${d.year}';
  return '${d.day} $name$year';
}

/// Confronto prima di un ripristino. Se si perde qualcosa e' un avviso di
/// sovrascrizione, con la parola da scrivere; altrimenti basta un tocco.
/// Chiudere il foglio in qualsiasi altro modo vale come annullare.
Future<bool> showRestoreSheet(
  BuildContext context,
  BackupDiff diff, {
  DateTime? savedAt,
}) async =>
    await showAppSheet<bool>(
      context,
      builder: (_) => _RestoreSheet(diff: diff, savedAt: savedAt),
    ) ??
    false;

/// Il backup non si puo' usare: resta a schermo finche' non lo si chiude.
Future<void> showBackupProblemSheet(
        BuildContext context, String title, String body) =>
    showAppSheet<void>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(title, subtitle: body),
          const SizedBox(height: 16),
          PrimaryButton(
            label: ctx.s.ok,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );

class _RestoreSheet extends StatefulWidget {
  const _RestoreSheet({required this.diff, this.savedAt});

  final BackupDiff diff;
  final DateTime? savedAt;

  @override
  State<_RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends State<_RestoreSheet> {
  final _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  void _close(bool replace) => Navigator.of(context).pop(replace);

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final d = widget.diff;
    final warn = d.needsWarning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(
          warn ? s.backupOverwriteTitle : s.backupReplaceTitle,
          subtitle: !warn
              ? s.backupReplaceBody
              : d.backupIsEmpty
                  ? s.backupIsEmpty
                  : d.isOlder
                      ? s.backupIsOlder
                      : s.backupIsConflict,
        ),
        const SizedBox(height: 14),
        _comparison(context),
        if (warn) ..._warning(context) else ..._simple(context),
      ],
    );
  }

  Widget _comparison(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final cur = widget.diff.current;
    final bak = widget.diff.backup;
    String day(String? key) => key == null ? '–' : _day(s, Dates.parse(key));
    final saved = widget.savedAt;

    TableRow row(String label, String here, String there) => TableRow(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(label,
                  style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
            ),
            for (final v in [here, there])
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
                child: Text(v,
                    textAlign: TextAlign.right,
                    style: WayFonts.ui(
                        size: 13.5, weight: FontWeight.w700, color: c.ink)),
              ),
          ],
        );

    Widget head(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 0, 6),
          child: Text(text,
              textAlign: TextAlign.right,
              style: WayFonts.ui(
                  size: 11.5, weight: FontWeight.w600, color: c.accent)),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.15),
              1: FlexColumnWidth(),
              2: FlexColumnWidth(),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(children: [
                const SizedBox.shrink(),
                head(s.backupOnPhone),
                head(s.backupInFile),
              ]),
              row(s.backupRowTasks, '${cur.tasks}', '${bak.tasks}'),
              row(s.backupRowGoals, '${cur.goals}', '${bak.goals}'),
              row(s.backupRowPlaces, '${cur.places}', '${bak.places}'),
              row(s.backupRowDays, '${cur.days}', '${bak.days}'),
              row(s.backupRowLastDay, day(cur.lastDay), day(bak.lastDay)),
            ],
          ),
          if (saved != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(s.backupSavedOn(backupMoment(s, saved)),
                  style: WayFonts.ui(size: 11.5, color: c.inkSoft)),
            ),
        ],
      ),
    );
  }

  List<Widget> _simple(BuildContext context) => [
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: GhostButton(
                label: context.s.cancel, onPressed: () => _close(false)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PrimaryButton(
                label: context.s.restore, onPressed: () => _close(true)),
          ),
        ]),
      ];

  List<Widget> _warning(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final d = widget.diff;
    final losses = [
      if (d.lostTasks > 0) s.backupLostTasks(d.lostTasks),
      if (d.lostGoals > 0) s.backupLostGoals(d.lostGoals),
      if (d.lostPlaces > 0) s.backupLostPlaces(d.lostPlaces),
      if (d.lostDays > 0) s.backupLostDays(d.lostDays),
      if (d.lostReadings > 0) s.backupLostReadings(d.lostReadings),
      if (d.lostBadges > 0) s.backupLostBadges(d.lostBadges),
      if (d.hasOtherEdits) s.backupLostEdits,
    ];
    return [
      if (losses.isNotEmpty) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.hardTint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.backupWouldLose,
                  style: WayFonts.ui(
                      size: 13, weight: FontWeight.w700, color: c.ink)),
              const SizedBox(height: 4),
              for (final l in losses)
                Text('• $l', style: WayFonts.ui(size: 13, color: c.ink)),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      Text(s.backupSafetyNote,
          style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
      const SizedBox(height: 14),
      Text(s.backupConfirmHint,
          style: WayFonts.ui(size: 13, weight: FontWeight.w600, color: c.ink)),
      const SizedBox(height: 6),
      TextField(
        controller: _word,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        style: WayFonts.ui(size: 14.5, color: c.ink),
        decoration: fieldDecoration(context, s.backupConfirmWord),
      ),
      const SizedBox(height: 14),
      PrimaryButton(
          label: s.backupKeepCurrent, onPressed: () => _close(false)),
      const SizedBox(height: 8),
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: _word,
        builder: (_, value, __) {
          final typed = value.text.trim().toUpperCase() == s.backupConfirmWord;
          return PrimaryButton(
            label: s.backupReplaceAction,
            color: c.hard,
            foreground: Colors.white,
            onPressed: typed ? () => _close(true) : null,
          );
        },
      ),
    ];
  }
}
