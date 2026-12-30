import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/dates.dart';
import '../fx/haptics.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/backup_diff.dart';
import '../models/sabus_scoring.dart';
import '../models/wrapped.dart';
import '../services/analytics.dart';
import '../services/backup_file.dart';
import '../services/share_origin.dart';
import '../sheets/restore_sheet.dart';
import '../state/providers.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/contact_card.dart';
import 'wrapped_screen.dart';

const _appVersion = '0.2.0';
const _kNameKey = 'way.profile.name';
const _kDebugKey = 'way.debug.unlocked';

/// Schermata Account: profilo locale (offline), spazio per l'account remoto
/// (in arrivo col server), aspetto, lingua, backup, e strumenti sviluppatore
/// nascosti dietro 7 tap sulla versione.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  int _taps = 0;
  bool _debug = false;

  /// Data della copia di sicurezza, letta una volta sola: il testo puo' pesare
  /// qualche MB e non va riletto a ogni ridisegno.
  String? _safetyRaw;
  DateTime? _safetySavedAt;
  late String _name;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(prefsProvider);
    _debug = prefs.getBool(_kDebugKey) ?? false;
    _name = prefs.getString(_kNameKey) ?? '';
  }

  void _onVersionTap() {
    if (_debug) return;
    setState(() => _taps++);
    if (_taps >= 7) {
      ref.read(prefsProvider).setBool(_kDebugKey, true);
      setState(() {
        _debug = true;
        _taps = 0;
      });
      showToast(context, context.s.devUnlocked);
    } else if (_taps >= 4) {
      showToast(context, context.s.devMissing(7 - _taps));
    }
  }

  void _hideDebug() {
    ref.read(prefsProvider).setBool(_kDebugKey, false);
    setState(() => _debug = false);
    showToast(context, context.s.devHidden);
  }

  Future<void> _editName() async {
    final ctrl = TextEditingController(text: _name);
    final c = context.c;
    final s = context.s;
    final newName = await showDialog<String>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: c.surface2,
        title: Text(s.yourName, style: WayFonts.display(size: 16, color: c.ink)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: WayFonts.ui(size: 14.5, color: c.ink),
          decoration: fieldDecoration(dctx, s.whatsYourName),
          onSubmitted: (v) => Navigator.of(dctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(),
            child: Text(s.cancel, style: WayFonts.ui(size: 13, color: c.inkFaint)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(ctrl.text.trim()),
            child: Text(s.save, style: WayFonts.ui(size: 13, color: c.accent)),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      ref.read(prefsProvider).setString(_kNameKey, newName);
      setState(() => _name = newName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 18, 6),
              child: Row(children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: Icon(Icons.chevron_left, color: c.inkSoft),
                ),
                const SizedBox(width: 2),
                Text(s.account, style: WayFonts.display(size: 20, color: c.ink)),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                children: [
                  _header(c, s),
                  const SizedBox(height: 20),
                  const WrappedProfileSection(),
                  const SizedBox(height: 22),
                  _accountCard(c, s),
                  const SizedBox(height: 22),
                  SectionLabel(s.language),
                  const SizedBox(height: 10),
                  OptionList<AppLang>(
                    values: AppLang.values,
                    labelOf: (l) => l.nativeName,
                    selected: ref.watch(localeProvider),
                    onChanged: (l) => ref.read(localeProvider.notifier).set(l),
                  ),
                  const SizedBox(height: 22),
                  SectionLabel(s.feedbackSection),
                  const SizedBox(height: 10),
                  _feedbackToggles(c, s),
                  const SizedBox(height: 22),
                  SectionLabel(s.contactSection),
                  const SizedBox(height: 10),
                  const ContactCard(),
                  if (Analytics.available) ...[
                    const SizedBox(height: 22),
                    SectionLabel(s.privacySection),
                    const SizedBox(height: 10),
                    _analyticsToggle(c, s),
                  ],
                  const SizedBox(height: 22),
                  SectionLabel(s.backupAndData),
                  const SizedBox(height: 10),
                  _backupButtons(c, s),
                  if (_debug) ...[
                    const SizedBox(height: 24),
                    SectionLabel(s.developer),
                    const SizedBox(height: 10),
                    _debugTools(c, s),
                  ],
                  const SizedBox(height: 26),
                  Center(
                    child: GestureDetector(
                      onTap: _onVersionTap,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text('WAY $_appVersion',
                            style: WayFonts.mono(size: 10, color: c.inkFaint)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(WayColors c, S s) {
    final initial = _name.isEmpty ? '?' : _name.substring(0, 1).toUpperCase();
    return Row(children: [
      Container(
        width: 52,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surface2,
          shape: BoxShape.circle,
          border: Border.all(color: c.line),
        ),
        child: Text(initial, style: WayFonts.display(size: 18, color: c.ink)),
      ),
      const SizedBox(width: 13),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_name, style: WayFonts.display(size: 19, color: c.ink)),
            Text(s.localProfile,
                style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
          ],
        ),
      ),
      IconButton(
        onPressed: _editName,
        tooltip: s.editName,
        icon: Icon(Icons.edit_outlined, size: 18, color: c.inkFaint),
      ),
    ]);
  }

  /// Vibrazione e avvisi sui progressi (issue 47): accesi di default,
  /// spegnibili per chi li trova invadenti.
  Widget _feedbackToggles(WayColors c, S s) {
    Widget row(String title, String sub, bool on, ValueChanged<bool> set) =>
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: WayFonts.ui(
                            size: 14, weight: FontWeight.w600, color: c.ink)),
                    const SizedBox(height: 2),
                    Text(sub,
                        style: WayFonts.ui(size: 11.5, color: c.inkFaint)),
                  ],
                ),
              ),
              Switch.adaptive(
                value: on,
                activeTrackColor: c.accent,
                onChanged: set,
              ),
            ]),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        row(s.hapticsLabel, s.hapticsSub, ref.watch(hapticsEnabledProvider),
            (v) {
          ref.read(hapticsEnabledProvider.notifier).set(v);
          // Accendendola si sente subito com'e'.
          WayHaptics.tap();
        }),
        Divider(height: 1, thickness: 1, color: c.lineSoft),
        row(
            s.progressAlertsLabel,
            s.progressAlertsSub,
            ref.watch(progressAlertsEnabledProvider),
            (v) => ref.read(progressAlertsEnabledProvider.notifier).set(v)),
      ]),
    );
  }

  /// Statistiche d'uso anonime (PostHog): spente finche' l'utente non dice
  /// si', qui si accendono e spengono in qualsiasi momento.
  Widget _analyticsToggle(WayColors c, S s) {
    return Container(
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.analyticsLabel,
                      style: WayFonts.ui(
                          size: 14, weight: FontWeight.w600, color: c.ink)),
                  const SizedBox(height: 2),
                  Text(s.analyticsSub,
                      style: WayFonts.ui(size: 11.5, color: c.inkFaint)),
                ],
              ),
            ),
            Switch.adaptive(
              value: ref.watch(analyticsConsentProvider) ?? false,
              activeTrackColor: c.accent,
              onChanged: (v) =>
                  ref.read(analyticsConsentProvider.notifier).set(v),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _accountCard(WayColors c, S s) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(children: [
        Icon(Icons.phone_android_outlined, size: 22, color: c.accent),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.localOnlyTitle,
                  style: WayFonts.ui(
                      size: 14, weight: FontWeight.w700, color: c.ink)),
              const SizedBox(height: 2),
              Text(s.localOnlyBody,
                  style: WayFonts.ui(size: 12, color: c.inkSoft)),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _backupButtons(WayColors c, S s) {
    // Il ripristino cambia lo stato: la riga per tornare indietro compare (o
    // sparisce) insieme ai dati.
    ref.watch(appProvider);
    final safety = ref.read(appProvider.notifier).safetyCopy;
    return Column(children: [
      GhostButton(
        label: s.saveBackupFile,
        onPressed: () async {
          try {
            final json = ref.read(appProvider.notifier).exportState();
            final saved = await saveBackupFile(json, DateTime.now());
            if (saved) Analytics.track('backup exported', {'via': 'file'});
            if (saved && mounted) showToast(context, context.s.backupSaved);
          } catch (_) {
            if (mounted) showToast(context, context.s.backupSaveFailed);
          }
        },
      ),
      const SizedBox(height: 8),
      Builder(builder: (btnCtx) => GhostButton(
        label: s.shareBackup,
        onPressed: () async {
          final origin = shareOrigin(btnCtx);
          try {
            final json = ref.read(appProvider.notifier).exportState();
            final dir = await getTemporaryDirectory();
            final f = File('${dir.path}/${backupFileName(DateTime.now())}');
            await f.writeAsString(json);
            await Share.shareXFiles([XFile(f.path)],
                subject: 'Backup WAY', sharePositionOrigin: origin);
            Analytics.track('backup exported', {'via': 'share'});
          } catch (_) {
            if (mounted) showToast(context, context.s.shareFailed);
          }
        },
      )),
      const SizedBox(height: 8),
      GhostButton(
        label: s.importBackupFile,
        onPressed: () async {
          BackupPick pick;
          try {
            pick = await pickBackupFile();
          } catch (_) {
            pick = const BackupPick(BackupPickStatus.unreadable);
          }
          if (!mounted || pick.status == BackupPickStatus.cancelled) return;
          if (pick.status == BackupPickStatus.unreadable) {
            await showBackupProblemSheet(
                context, context.s.backupFileUnreadable, context.s.backupInvalidBody);
            return;
          }
          await _restoreBackup(pick.text!);
        },
      ),
      const SizedBox(height: 8),
      GhostButton(
        label: s.importBackup,
        onPressed: () async {
          final d = await Clipboard.getData('text/plain');
          if (!mounted) return;
          await _restoreBackup(d?.text ?? '');
        },
      ),
      if (safety != null) ...[
        const SizedBox(height: 8),
        _undoRestoreRow(c, s, safety),
      ],
    ]);
  }

  /// Torna ai dati di prima dell'ultimo ripristino. Passa dallo stesso
  /// confronto: se nel frattempo si e' registrato altro, l'avviso lo dice.
  Widget _undoRestoreRow(WayColors c, S s, String safety) {
    if (!identical(safety, _safetyRaw)) {
      _safetyRaw = safety;
      _safetySavedAt = readBackup(safety).savedAt;
    }
    final savedAt = _safetySavedAt;
    return Semantics(
      button: true,
      child: Material(
        color: c.surface2,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _restoreBackup(safety),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: BoxDecoration(
              border: Border.all(color: c.accentSoft),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              Icon(Icons.history, size: 20, color: c.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.backupUndoRestore,
                        style: WayFonts.ui(
                            size: 13.5,
                            weight: FontWeight.w600,
                            color: c.ink)),
                    if (savedAt != null)
                      Text(s.backupUndoSub(backupMoment(s, savedAt)),
                          style: WayFonts.ui(size: 11.5, color: c.inkSoft)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Legge il backup, mostra il confronto con i dati attuali e lo importa solo
  /// dopo la conferma. Usato dal file, dagli appunti e dal ritorno indietro.
  Future<void> _restoreBackup(String raw) async {
    final text = normalizeBackupText(raw);
    final app = ref.read(appProvider.notifier);
    final read = app.previewBackup(text);
    if (read.status != BackupReadStatus.ok) {
      final tooNew = read.status == BackupReadStatus.tooNew;
      final s = context.s;
      await showBackupProblemSheet(
          context,
          tooNew ? s.backupTooNewTitle : s.backupInvalid,
          tooNew ? s.backupTooNewBody : s.backupInvalidBody);
      return;
    }
    final diff = BackupDiff.between(ref.read(appProvider), read.data!);
    final ok = await showRestoreSheet(context, diff);
    if (!ok || !mounted) return;
    final restored = await app.restoreBackup(text);
    if (!mounted) return;
    if (restored) {
      showToast(context, context.s.backupRestored);
    } else {
      await showBackupProblemSheet(
          context, context.s.backupInvalid, context.s.backupRestoreFailed);
    }
  }

  Widget _debugTools(WayColors c, S s) {
    final mode = ref.watch(modeProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(s.prototypeMode, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
      const SizedBox(height: 8),
      Segmented<PrototypeMode>(
        values: PrototypeMode.values,
        labels: [s.modeProxy, s.modeFromZero],
        selected: mode,
        onChanged: (m) => ref.read(modeProvider.notifier).set(m),
      ),
      const SizedBox(height: 14),
      GhostButton(
        label: s.wrappedPreview,
        onPressed: () {
          final now = Dates.today();
          openWrapped(context, WrappedPeriod.month(now.year, now.month),
              preview: true);
        },
      ),
      const SizedBox(height: 8),
      GhostButton(
        label: s.sendTestNotif,
        onPressed: () async {
          await ref.read(notificationsProvider).sendTest();
          if (mounted) showToast(context, context.s.testNotifSent);
        },
      ),
      const SizedBox(height: 8),
      GhostButton(
        label: s.rescheduleReminders,
        onPressed: () async {
          final n = ref.read(notificationsProvider);
          await n.scheduleFor(ref.read(appProvider));
          final count = await n.pendingCount();
          if (mounted) showToast(context, context.s.remindersScheduled(count));
        },
      ),
      const SizedBox(height: 8),
      GhostButton(
        label: s.notifIn1Min,
        onPressed: () async {
          final n = ref.read(notificationsProvider);
          if (!await n.canExact()) await n.requestExact();
          final diag = await n.sendDelayedTest();
          if (!mounted) return;
          showDialog<void>(
            context: context,
            builder: (dctx) => AlertDialog(
              title: Text(context.s.scheduledNotifTest),
              content: Text(diag),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(dctx).pop(),
                    child: Text(context.s.ok)),
              ],
            ),
          );
        },
      ),
      const SizedBox(height: 8),
      GhostButton(
        label: s.exportBackupClipboard,
        onPressed: () async {
          await Clipboard.setData(
              ClipboardData(text: ref.read(appProvider.notifier).exportState()));
          if (mounted) showToast(context, context.s.backupCopied);
        },
      ),
      const SizedBox(height: 8),
      GhostButton(
        label: s.bonusReport,
        onPressed: () {
          final report = ref.read(appProvider).bonusReport(Dates.today());
          showDialog<void>(
            context: context,
            builder: (dctx) => AlertDialog(
              title: Text(context.s.bonusComposition),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: SelectableText(report,
                      style: WayFonts.mono(size: 11, color: c.ink)),
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(dctx).pop(),
                    child: Text(context.s.ok)),
              ],
            ),
          );
        },
      ),
      const SizedBox(height: 14),
      GhostButton(
        label: s.resetThisMode,
        foreground: c.hard,
        onPressed: () {
          ref.read(appProvider.notifier).resetCurrentMode();
          if (mounted) showToast(context, context.s.archiveReset);
        },
      ),
      const SizedBox(height: 8),
      GhostButton(label: s.hideDevTools, onPressed: _hideDebug),
    ]);
  }
}
