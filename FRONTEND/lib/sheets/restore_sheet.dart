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

/// Domanda prima di un ripristino, con i giorni registrati a confronto. Se si
/// perde qualcosa e' un avviso di sovrascrizione. Chiudere il foglio in
/// qualsiasi altro modo vale come annullare.
Future<bool> showRestoreSheet(BuildContext context, BackupDiff diff) async =>
    await showAppSheet<bool>(
      context,
      builder: (_) => _RestoreSheet(diff: diff),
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

class _RestoreSheet extends StatelessWidget {
  const _RestoreSheet({required this.diff});

  final BackupDiff diff;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final warn = diff.needsWarning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(
          warn ? s.backupOverwriteTitle : s.backupReplaceTitle,
          subtitle: !warn
              ? s.backupReplaceBody
              : diff.backupIsEmpty
                  ? s.backupIsEmpty
                  : diff.isOlder
                      ? s.backupIsOlder
                      : s.backupIsConflict,
        ),
        const SizedBox(height: 16),
        SectionLabel(s.backupRowDays),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                  child: _DaysCard(
                      label: s.backupOnPhone, days: diff.currentDays)),
              const SizedBox(width: 8),
              Expanded(
                  child:
                      _DaysCard(label: s.backupInFile, days: diff.backupDays)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: GhostButton(
                label: s.cancel,
                onPressed: () => Navigator.of(context).pop(false)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PrimaryButton(
                label: warn ? s.backupReplaceAction : s.restore,
                color: warn ? c.hard : null,
                foreground: warn ? Colors.white : null,
                onPressed: () => Navigator.of(context).pop(true)),
          ),
        ]),
      ],
    );
  }
}

class _DaysCard extends StatelessWidget {
  const _DaysCard({required this.label, required this.days});

  final String label;
  final int days;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.line),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$days', style: WayFonts.display(size: 28, color: c.ink)),
            const SizedBox(height: 4),
            Text(label, style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
          ],
        ),
      ),
    );
  }
}
