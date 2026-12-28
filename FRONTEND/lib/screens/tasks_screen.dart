import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:way/l10n/strings.dart';

import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../theme/way_theme.dart';
import '../widgets/task_strip.dart';
import 'task_wizard.dart';

/// Tasks: qui si configura, non si esegue.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appProvider);
    final hasTasks = data.tasks.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
            children: [
              SectionLabel(context.s.yourTasks),
              PrimaryButton(
                label: context.s.createNewTask,
                icon: Icons.add_rounded,
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: 'task_wizard'),
                      builder: (_) => const TaskWizard()),
                  );
                },
              ),
              const SizedBox(height: 10),
              if (!hasTasks)
                EmptyStateBox(
                  icon: Icons.add,
                  title: context.s.nothingYet,
                  body: context.s.noTasksBody,
                ),
              for (final hint in data.variantSuggestions())
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _VariantHintCard(group: hint),
                ),
              for (final group in data.variantGroups())
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _TaskGroup(group: group),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Un'abitudine nella lista: la task (o la sua variante per l'ambiente
/// attivo, col SUO livello) e, se ha varianti, la fila delle varianti sotto.
/// Fuori dall'ambiente attivo e' spenta: il tocco propone di aggiungerla qui
/// o di crearne una variante. Pressione prolungata = opzioni.
class _TaskGroup extends ConsumerWidget {
  const _TaskGroup({required this.group});

  final List<Task> group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final shown = data.variantShown(group);
    final outside = data.groupOutsidePlace(group);
    final progress = data.upgradeProgress(shown);
    final c = context.c;
    return Opacity(
      opacity: shown.archived || outside ? 0.45 : 1.0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: () => outside
                ? showNotInPlaceSheet(context, ref, group)
                : showTaskDetailSheet(context, ref, shown),
            onLongPress: () => showTaskContextSheet(context, ref, shown),
            child: TaskStrip(
              task: shown,
              inCore: data.isCore(shown.id),
              progress: progress,
            ),
          ),
          if (group.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 4, 0),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(context.s.variantsCaps,
                      style: WayFonts.mono(size: 9.5, color: c.inkFaint)),
                  for (final v in group)
                    _VariantChip(task: v, selected: v.id == shown.id),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Una variante nella fila: nome, ambienti e livello. Tocco = dettaglio.
class _VariantChip extends ConsumerWidget {
  const _VariantChip({required this.task, required this.selected});

  final Task task;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final places = data.placesOf(task).map((p) => p.name).toList();
    final where = places.isEmpty ? context.s.noPlaceShort : places.join(', ');
    return GestureDetector(
      onTap: () => showTaskDetailSheet(context, ref, task),
      onLongPress: () => showTaskContextSheet(context, ref, task),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? c.accentSoft : c.surface2,
          border: Border.all(color: selected ? c.accent : c.line),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          [
            task.name,
            where,
            if (task.shownLevel case final level?) 'LV$level',
          ].join(' · '),
          style: WayFonts.ui(
            size: 11.5,
            weight: selected ? FontWeight.w600 : FontWeight.w400,
            color: task.archived ? c.inkFaint : c.ink,
          ),
        ),
      ),
    );
  }
}

/// Suggerimento per le varianti nate prima di questa funzione: task con lo
/// stesso nome e la stessa icona, create a mano una per ambiente.
class _VariantHintCard extends ConsumerWidget {
  const _VariantHintCard({required this.group});

  final List<Task> group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.accentSoft),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.call_merge_rounded, size: 18, color: c.accent),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  s.variantHint(group.first.name, group.length),
                  style: WayFonts.ui(size: 12.5, color: c.ink, height: 1.3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GhostButton(
                  label: s.variantKeepApart,
                  onPressed: () => ref
                      .read(appProvider.notifier)
                      .dismissVariantHint(AppStats.variantHintKey(group.first)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PrimaryButton(
                  label: s.variantMerge,
                  onPressed: () {
                    ref.read(appProvider.notifier).mergeVariants(group);
                    final d = ref.read(appProvider);
                    showToast(
                        context,
                        group.any(d.variantsOverlap)
                            ? s.variantLinkedOverlap
                            : s.variantsMerged);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
