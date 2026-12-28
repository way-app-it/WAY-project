import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/strings.dart';
import '../services/analytics.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';

/// Pezzi comuni della richiesta di consenso alle statistiche d'uso, usati
/// dal passo dell'onboarding e dal foglio una tantum per chi ha gia' WAY.
///
/// Regola: "no" e "si'" hanno lo stesso peso visivo (stessa forma, stesso
/// colore, affiancati). Un consenso spinto da un pulsante piu' vistoso non
/// e' un consenso libero.

/// Chi ha finito l'onboarding prima del passo sul consenso viene interpellato
/// una volta sola: questo flag ricorda che la domanda e' gia' stata fatta,
/// anche se il foglio e' stato chiuso senza rispondere.
const analyticsAskedKey = 'way.analytics.asked';

/// I due pulsanti, affiancati e identici.
class ConsentChoice extends StatelessWidget {
  const ConsentChoice({super.key, required this.onAnswer});

  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Row(children: [
      Expanded(child: _EqualButton(s.obStatsNo, () => onAnswer(false))),
      const SizedBox(width: 10),
      Expanded(child: _EqualButton(s.obStatsYes, () => onAnswer(true))),
    ]);
  }
}

class _EqualButton extends StatelessWidget {
  const _EqualButton(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.surface2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(color: c.line),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: WayFonts.ui(
                  size: 15, weight: FontWeight.w800, color: c.ink)),
        ),
      ),
    );
  }
}

/// Riquadro "inviato / mai": cosa parte e cosa no, a colpo d'occhio.
class ConsentSummary extends StatelessWidget {
  const ConsentSummary({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    Widget row(bool ok, String head, String body) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ok ? Icons.check_rounded : Icons.close_rounded,
                size: 17, color: ok ? c.accent : c.inkFaint),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: '$head ',
                      style: WayFonts.ui(
                          size: 13, weight: FontWeight.w700, color: c.ink)),
                  TextSpan(text: body),
                ]),
                style: WayFonts.ui(size: 13, color: c.inkSoft, height: 1.35),
              ),
            ),
          ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(children: [
        row(true, s.statsSentHead, s.statsSentBody),
        row(false, s.statsNeverHead, s.statsNeverBody),
      ]),
    );
  }
}

/// Link "Cosa raccogliamo nel dettaglio": apre il foglio con i dettagli.
class ConsentDetailsLink extends StatelessWidget {
  const ConsentDetailsLink({super.key, this.align = TextAlign.center});

  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return TextButton(
      onPressed: () => showConsentDetails(context),
      style: TextButton.styleFrom(
        foregroundColor: c.accent,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 0),
        alignment: align == TextAlign.left
            ? Alignment.centerLeft
            : Alignment.center,
      ),
      child: Text(context.s.statsDetailsLink,
          textAlign: align,
          style: WayFonts.ui(
              size: 13, weight: FontWeight.w600, color: c.accent)),
    );
  }
}

/// I dettagli, offline: gli stessi punti della privacy policy del sito.
Future<void> showConsentDetails(BuildContext context) {
  return showAppSheet<void>(
    context,
    builder: (ctx) {
      final c = ctx.c;
      final s = ctx.s;
      Widget item(String head, String body) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(head,
                    style: WayFonts.ui(
                        size: 13.5, weight: FontWeight.w700, color: c.ink)),
                const SizedBox(height: 3),
                Text(body,
                    style: WayFonts.ui(
                        size: 13, color: c.inkSoft, height: 1.45)),
              ],
            ),
          );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.statsDetailsTitle,
                style: WayFonts.display(size: 20, color: c.ink)),
            const SizedBox(height: 16),
            item(s.statsDetailsWhatHead, s.statsDetailsWhatBody),
            item(s.statsDetailsNeverHead, s.statsDetailsNeverBody),
            item(s.statsDetailsWhoHead, s.statsDetailsWhoBody),
            item(s.statsDetailsStopHead, s.statsDetailsStopBody),
            Text(s.statsDetailsPolicy,
                style: WayFonts.ui(size: 12, color: c.inkFaint, height: 1.4)),
          ],
        ),
      );
    },
  );
}

/// Chi ha finito l'onboarding prima che esistesse il passo sul consenso:
/// glielo si chiede una volta, in un foglio. Chiuderlo senza rispondere
/// lascia le statistiche spente e non lo fa ricomparire.
Future<void> maybeAskAnalyticsConsent(
    BuildContext context, WidgetRef ref) async {
  if (!Analytics.available) return;
  if (ref.read(tutorialActiveProvider)) return;
  if (ref.read(analyticsConsentProvider) != null) return;
  final prefs = ref.read(prefsProvider);
  if (prefs.getBool(analyticsAskedKey) ?? false) return;
  await prefs.setBool(analyticsAskedKey, true);
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    builder: (ctx) {
      final c = ctx.c;
      final s = ctx.s;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.obStatsTitle,
                style: WayFonts.display(size: 20, color: c.ink)),
            const SizedBox(height: 10),
            Text(s.statsSheetBody,
                style: WayFonts.ui(size: 14, color: c.inkSoft, height: 1.45)),
            const SizedBox(height: 4),
            const ConsentDetailsLink(align: TextAlign.left),
            const SizedBox(height: 10),
            ConsentChoice(onAnswer: (yes) {
              ref.read(analyticsConsentProvider.notifier).set(yes);
              Navigator.of(ctx).pop();
            }),
          ],
        ),
      );
    },
  );
}
