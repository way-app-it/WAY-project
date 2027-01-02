import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../state/providers.dart';
import '../l10n/strings.dart';
import '../theme/way_theme.dart';

/// Spia di "salute" dell'abitudine: un pallino che va dal verde (in forma) al
/// rosso (arrugginita), in base alla ruggine derivata. Si legge da sola dallo
/// stato; toccandola apre i dettagli (salute, quanto manca a ripulirla).
class RustDot extends ConsumerWidget {
  const RustDot({super.key, required this.task, this.size = 9});

  final Task task;
  final double size;

  /// Ambra a meta' strada (il lilla e' il colore del bonus).
  static const amber = Color(0xFFF2C46B);

  /// Verde -> giallo -> rosso. 0 = sana, 1 = al massimo della ruggine.
  static Color colorFor(BuildContext context, double rust) {
    final c = context.c;
    final r = rust.clamp(0.0, 1.0);
    return r < 0.5
        ? Color.lerp(c.easy, amber, r * 2)!
        : Color.lerp(amber, c.hard, (r - 0.5) * 2)!;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final rust = data.derivedRust(task).clamp(0.0, 1.0);
    // Il valore scorre fino al nuovo invece di scattare: ogni completamento
    // si vede. Al primo disegno e' gia' fermo.
    return TweenAnimationBuilder<double>(
      key: ValueKey(task.id),
      tween: Tween(end: rust),
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, shown, _) => _spy(context, data, rust, shown),
    );
  }

  /// La spia col valore [shown] in movimento verso [target], la ruggine vera.
  Widget _spy(BuildContext context, AppData data, double target, double shown) {
    final rust = shown.clamp(0.0, 1.0);
    final col = colorFor(context, rust);
    final dot = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: col,
        boxShadow: rust > 0.4
            ? [BoxShadow(color: col.withValues(alpha: 0.55), blurRadius: 5)]
            : null,
      ),
    );
    // Peso della ruggine: una task trascurata oggi vale di piu' (fino a 2x).
    final weight = 1 + SabusScoring.rustWeightK * rust;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showDetails(context, data, target),
      child: rust > 0.05
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              dot,
              const SizedBox(width: 4),
              Text('×${weight.toStringAsFixed(2)}',
                  style: WayFonts.mono(
                      size: 10, weight: FontWeight.w700, color: col)),
            ])
          : dot,
    );
  }

  void _showDetails(BuildContext context, AppData data, double rust) {
    final c = context.c;
    final health = ((1 - rust) * 100).round();
    final left = data.rustRepairsLeft(task);
    showDialog<void>(
      context: context,
      barrierColor: c.ink.withValues(alpha: 0.4),
      builder: (_) => Dialog(
        backgroundColor: c.surface,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colorFor(context, rust)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(task.name,
                      style: WayFonts.display(size: 17, color: c.ink)),
                ),
              ]),
              const SizedBox(height: 14),
              _bar(c, 1 - rust, data.reviewable(task)),
              const SizedBox(height: 8),
              Text(context.s.healthPct(health),
                  style: WayFonts.ui(
                      size: 13, weight: FontWeight.w700, color: c.ink)),
              const SizedBox(height: 10),
              Text(
                rust <= 0.05
                    ? context.s.healthFine
                    : context.s.healthRusty(
                        (1 + SabusScoring.rustWeightK * rust).toStringAsFixed(2),
                        left),
                style: WayFonts.mono(size: 11, color: c.inkSoft, height: 1.5),
              ),
              if (data.reviewable(task)) ...[
                const SizedBox(height: 10),
                Text(
                  data.reconfigReady(task)
                      ? context.s.reviewOpen(SabusScoring.reviewHealthPct)
                      : context.s.reviewAt(SabusScoring.reviewHealthPct),
                  style:
                      WayFonts.mono(size: 11, color: c.inkSoft, height: 1.5),
                ),
              ],
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: Text(context.s.close,
                      style: WayFonts.ui(
                          size: 13,
                          weight: FontWeight.w700,
                          color: c.accent)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Barra della salute; [threshold] = tacca dove si sblocca la review.
  Widget _bar(dynamic c, double health, bool threshold) {
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: health.clamp(0.0, 1.0),
        minHeight: 7,
        backgroundColor: c.surface3,
        valueColor: AlwaysStoppedAnimation(
            health > 0.5 ? c.easy : (health > 0.25 ? c.media : c.hard)),
      ),
    );
    if (!threshold) return bar;
    return SizedBox(
      height: 13,
      child: Stack(alignment: Alignment.center, children: [
        bar,
        Align(
          alignment: const Alignment(1 - 2 * SabusScoring.reviewRust, 0),
          child: Container(width: 2, height: 13, color: c.ink),
        ),
      ]),
    );
  }
}
