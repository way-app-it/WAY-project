import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/strings.dart';
import '../models/goal_engine.dart';
import '../models/models.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import 'common.dart';
import 'rust_dot.dart';

/// Triangolino sulle task che non contribuiscono a nessun obiettivo aperto
/// (vedi [GoalEngine.taskWithoutGoal]). Toccandolo si apre la spiegazione,
/// da cui la task si collega a un obiettivo.
class NoGoalMark extends ConsumerWidget {
  const NoGoalMark({super.key, required this.task});

  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Semantics(
      button: true,
      label: context.s.noGoalTitle,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showNoGoalSheet(context, ref, task),
        child: const Padding(
          // Solo ai lati: la card resta alta come le altre.
          padding: EdgeInsets.symmetric(horizontal: 7),
          child: Icon(Icons.warning_amber_rounded,
              size: 16, color: RustDot.amber),
        ),
      ),
    );
  }
}

/// Perche' la task e' segnalata, e gli obiettivi a cui collegarla.
Future<void> showNoGoalSheet(BuildContext context, WidgetRef ref, Task task) {
  final s = context.s;
  // Presi ora: dopo il collegamento il triangolino non c'e' piu'.
  final goals = ref.read(appProvider).openGoals;
  final notifier = ref.read(appProvider.notifier);
  return showAppSheet<void>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(s.noGoalTitle, subtitle: s.noGoalBody(task.name)),
        const SizedBox(height: 14),
        for (final g in goals)
          SheetAction(
            icon: Icons.flag_outlined,
            label: s.linkToGoal(g.name),
            onTap: () {
              showToast(ctx, s.linkedToGoal(g.name));
              Navigator.of(ctx).pop();
              notifier.linkTaskToGoal(g.id, task.id);
            },
          ),
      ],
    ),
  );
}
