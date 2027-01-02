import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:way/l10n/strings.dart';

import '../data/glyphs.dart';
import '../models/goal_engine.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import 'common.dart';
import 'no_goal_mark.dart';
import 'rust_dot.dart';

/// Mini-card a striscia: icona, nome, livello, costanza verso il livello
/// successivo e badge di difficolta'. E' la stessa in lista e sotto il dito
/// mentre la si trascina.
class TaskStrip extends ConsumerWidget {
  const TaskStrip({
    super.key,
    required this.task,
    required this.progress,
    this.inCore = false,
    this.onTap,
    this.elevated = false,
    this.faded = false,
    this.variantCount = 0,
    this.expanded = false,
    this.onToggleVariants,
    this.footer,
  });

  final Task task;

  /// Avanzamento verso il prossimo upgrade [0,1], calcolato dal chiamante
  /// con [SabusScoring.upgradeProgress] (stessa regola della Home).
  /// null = upgrade finiti: al posto della barra c'e' la streak.
  final double? progress;
  final bool inCore;
  final VoidCallback? onTap;

  /// Vero mentre la striscia e' sollevata dal drag.
  final bool elevated;

  /// Vero per il posto lasciato vuoto in lista durante il drag.
  final bool faded;

  /// Quante varianti ha l'abitudine: con [onToggleVariants] compare il
  /// contatore sotto la difficolta', che le apre e le chiude.
  final int variantCount;
  final bool expanded;
  final VoidCallback? onToggleVariants;

  /// Contenuto in coda alla card (le righe delle varianti, se aperte).
  final Widget? footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final difficulty = data.difficultyOf(task);
    final c = context.c;
    final colors = difficultyColors(context, difficulty);

    final content = Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: elevated ? c.accentSoft : c.line),
        borderRadius: BorderRadius.circular(16),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: c.ink.withValues(alpha: 0.22),
                  blurRadius: 26,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: c.surface2,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(taskIcon(task.iconKey), size: 20, color: colors.fg),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            task.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: WayFonts.ui(
                                              size: 14,
                                              weight: FontWeight.w600,
                                              color: c.ink,
                                              height: 1.2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        RustDot(task: task),
                                        if (inCore) ...[
                                          const SizedBox(width: 6),
                                          Icon(Icons.auto_awesome, size: 13, color: c.accent),
                                        ],
                                        if (data.taskWithoutGoal(task))
                                          NoGoalMark(task: task),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        if (task.shownLevel case final level?) ...[
                                          LevelTag(level: level, colors: colors),
                                          const SizedBox(width: 7),
                                        ],
                                        if (progress case final p?) ...[
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(3),
                                              child: LinearProgressIndicator(
                                                value: p,
                                                minHeight: 4,
                                                backgroundColor: c.surface3,
                                                valueColor: AlwaysStoppedAnimation(colors.fg),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 7),
                                          Text(
                                            '${(p * 100).round()}%',
                                            style: WayFonts.mono(size: 11, color: c.inkFaint),
                                          ),
                                        ] else
                                          StreakTag(task: task),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _trailing(context, difficulty),
                    ],
                  ),
                ),
                if (footer != null) footer!,
              ],
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 3, color: colors.fg),
            ),
          ],
        ),
      ),
    );

    final wrapped = faded ? Opacity(opacity: 0.25, child: content) : content;

    if (onTap == null) return wrapped;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: wrapped,
    );
  }

  /// Difficolta' e, se ci sono varianti, il contatore che le apre. Si tocca
  /// tutta la colonna a destra, non solo il numero.
  Widget _trailing(BuildContext context, Difficulty difficulty) {
    final pill = DifficultyPill(difficulty);
    if (onToggleVariants == null) {
      return Padding(
        padding: const EdgeInsets.only(right: 13),
        child: Center(widthFactor: 1, child: pill),
      );
    }
    final c = context.c;
    return Semantics(
      button: true,
      expanded: expanded,
      label: context.s.variantCount(variantCount),
      excludeSemantics: true,
      onTap: onToggleVariants,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggleVariants,
        child: Padding(
          padding: const EdgeInsets.only(right: 13),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              pill,
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.call_split_rounded, size: 13, color: c.inkSoft),
                  const SizedBox(width: 3),
                  Text(
                    '$variantCount',
                    style: WayFonts.ui(
                      size: 11,
                      weight: FontWeight.w600,
                      color: c.inkSoft,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(Icons.expand_more_rounded,
                        size: 15, color: c.inkSoft),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Etichetta "LV3" nel colore della difficolta'.
class LevelTag extends StatelessWidget {
  const LevelTag({super.key, required this.level, required this.colors});

  final int level;
  final ({Color fg, Color bg}) colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        'LV$level',
        style: WayFonts.mono(
          size: 9.5,
          weight: FontWeight.w600,
          color: colors.fg,
        ),
      ),
    );
  }
}

/// Fiamma e streak: prende il posto della barra quando gli upgrade sono
/// finiti. Riparte da zero se la serie si spezza.
class StreakTag extends ConsumerWidget {
  const StreakTag({super.key, required this.task});

  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streak = ref.watch(appProvider).derivedStreak(task);
    final c = context.c;
    return Semantics(
      label: '${context.s.factStreak}: $streak',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.local_fire_department,
            size: 13, color: streak > 0 ? c.accent : c.inkFaint),
        const SizedBox(width: 3),
        Text('$streak', style: WayFonts.mono(size: 11, color: c.inkSoft)),
      ]),
    );
  }
}
