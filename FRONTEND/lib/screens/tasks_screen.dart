import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:way/l10n/strings.dart';

import '../data/glyphs.dart';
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
  /// Abitudini con le varianti aperte (id della principale). Sta qui e non
  /// nella card, che la lista smonta quando esce dallo schermo.
  final _open = <String>{};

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
              for (final group in data.taskListGroups())
                Padding(
                  // La lista si riordina: la chiave tiene lo stato della card.
                  key: ValueKey(group.first.id),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _TaskGroup(
                    group: group,
                    expanded: _open.contains(group.first.id),
                    onToggle: () => setState(() {
                      final id = group.first.id;
                      if (!_open.remove(id)) _open.add(id);
                    }),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Un'abitudine nella lista: la task (o la sua variante per l'ambiente
/// attivo, col SUO livello). Se ha varianti la card resta alta come le altre
/// e mostra un contatore: toccandolo si aprono dentro la card, una riga l'una.
/// Fuori dall'ambiente attivo e' spenta: il tocco propone di aggiungerla qui
/// o di crearne una variante. Pressione prolungata = opzioni.
class _TaskGroup extends ConsumerWidget {
  const _TaskGroup({
    required this.group,
    required this.expanded,
    required this.onToggle,
  });

  final List<Task> group;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final shown = data.variantShown(group);
    final outside = data.groupOutsidePlace(group);
    final hasVariants = group.length > 1;
    final open = hasVariants && expanded;
    return Opacity(
      opacity: data.groupOff(group) ? 0.45 : 1.0,
      child: GestureDetector(
        onTap: () => outside
            ? showNotInPlaceSheet(context, ref, group)
            : showTaskDetailSheet(context, ref, shown),
        onLongPress: () => showTaskContextSheet(context, ref, shown),
        child: TaskStrip(
          task: shown,
          inCore: data.isCore(shown.id),
          progress: data.upgradeProgress(shown),
          variantCount: group.length,
          expanded: open,
          onToggleVariants: hasVariants ? onToggle : null,
          footer: hasVariants
              ? AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: open
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final v in group)
                              _VariantRow(
                                task: v,
                                here: data.activePlace != null &&
                                    !outside &&
                                    v.id == shown.id,
                              ),
                          ],
                        )
                      : const SizedBox(width: double.infinity),
                )
              : null,
        ),
      ),
    );
  }
}

/// Una variante dentro la card aperta: ambienti, nome, progresso e livello.
/// Tocco = dettaglio, pressione prolungata = opzioni, come per la card.
class _VariantRow extends ConsumerWidget {
  const _VariantRow({required this.task, required this.here});

  final Task task;

  /// Vero per la variante che vale nell'ambiente attivo.
  final bool here;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    final data = ref.watch(appProvider);
    final places = data.placesOf(task);
    final where = places.isEmpty
        ? s.noPlaceShort
        : places.map((p) => p.name).join(', ');
    final active = data.activePlace;
    final icon = here && active != null
        ? placeGlyph(active.glyphKey)
        : places.isEmpty
            ? Icons.location_off_outlined
            : placeGlyph(places.first.glyphKey);
    final colors = difficultyColors(context, data.difficultyOf(task));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showTaskDetailSheet(context, ref, task),
      onLongPress: () => showTaskContextSheet(context, ref, task),
      child: Opacity(
        opacity: task.archived ? 0.5 : 1,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.fromLTRB(22, 5, 13, 5),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: here ? c.accent : c.inkFaint),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            where,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WayFonts.ui(
                              size: 13,
                              weight: FontWeight.w600,
                              color: c.ink,
                              height: 1.3,
                            ),
                          ),
                        ),
                        if (here) ...[
                          const SizedBox(width: 7),
                          Text(
                            s.hereShort,
                            style: WayFonts.ui(
                              size: 11,
                              weight: FontWeight.w600,
                              color: c.accent,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      task.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WayFonts.ui(
                          size: 11.5, color: c.inkFaint, height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 64,
                child: switch (data.upgradeProgress(task)) {
                  final p? => ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: p,
                        minHeight: 4,
                        backgroundColor: c.surface3,
                        valueColor: AlwaysStoppedAnimation(colors.fg),
                      ),
                    ),
                  // Upgrade finiti: la streak, allineata a destra.
                  null => Align(
                      alignment: Alignment.centerRight,
                      child: StreakTag(task: task),
                    ),
                },
              ),
              if (task.shownLevel case final level?) ...[
                const SizedBox(width: 10),
                LevelTag(level: level, colors: colors),
              ],
            ],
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
