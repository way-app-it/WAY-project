
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/sabus_scoring.dart';
import '../data/glyphs.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../screens/wizard_scaffold.dart';
import '../screens/task_editor_screen.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';

/// Guscio comune dei fogli: maniglia, angoli e padding sempre identici,
/// piu' lo spazio per la tastiera quando dentro c'e' un campo di testo.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  final c = context.c;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (ctx) {
      final media = MediaQuery.of(ctx);
      // Tetto d'altezza: il foglio non arriva mai alla status bar (la maniglia
      // resta sempre afferrabile). Oltre il tetto scorre internamente.
      final maxH = media.size.height -
          media.padding.top -
          media.viewInsets.bottom -
          16;
      return Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH > 160 ? maxH : 160),
          child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(top: BorderSide(color: c.line)),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  decoration: BoxDecoration(
                    color: c.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
                    child: builder(ctx),
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      );
    },
  );
}

class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key, this.subtitle});

  final String text;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: WayFonts.display(size: 18, color: c.ink)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
        ],
      ],
    );
  }
}

class SheetAction extends StatelessWidget {
  const SheetAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = danger ? c.hard : c.ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: c.surface2,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            decoration: BoxDecoration(
              border: Border.all(color: c.line),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                Icon(icon, size: 19, color: danger ? c.hard : c.inkFaint),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    style: WayFonts.ui(size: 13.5, weight: FontWeight.w600, color: fg),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Riga selezionabile usata per scegliere task dentro nucleo e ambienti.
class PickRow extends ConsumerWidget {
  const PickRow({
    super.key,
    required this.task,
    required this.selected,
    this.locked = false,
    this.lockedLabel = 'implicita',
    this.onTap,
  });

  final Task task;
  final bool selected;
  final bool locked;
  final String lockedLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final colors = difficultyColors(
        context, ref.watch(appProvider).difficultyOf(task));
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Opacity(
        opacity: locked ? 0.66 : 1,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: selected ? c.accentTint : c.surface2,
              border: Border.all(color: selected ? c.accent : c.line),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(taskIcon(task.iconKey), size: 17, color: colors.fg),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    task.name,
                    style: WayFonts.ui(size: 13.5, weight: FontWeight.w600, color: c.ink),
                  ),
                ),
                if (locked)
                  Pill(lockedLabel, bg: c.surface, fg: c.inkFaint)
                else
                  Container(
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      color: selected ? c.accent : Colors.transparent,
                      border: Border.all(color: selected ? c.accent : c.line, width: 1.5),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: selected
                        ? Icon(Icons.check, size: 14, color: c.accentInk)
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// --- Fogli delle task -------------------------------------------------------

/// Menu contestuale della pressione prolungata.
Future<void> showTaskContextSheet(
  BuildContext context,
  WidgetRef ref,
  Task task,
) async {
  final data = ref.read(appProvider);
  final inCore = data.isCore(task.id);
  final place = data.activePlace;
  final colors = difficultyColors(context, data.difficultyOf(task));
  final c = context.c;

  await showAppSheet<void>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.bg,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(taskIcon(task.iconKey), size: 20, color: colors.fg),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task.name, style: WayFonts.display(size: 18, color: c.ink)),
                  Text(
                    [
                      if (task.shownLevel case final level?) 'LV$level',
                      inCore ? context.s.inCore : context.s.outOfCore,
                    ].join(' · '),
                    style: WayFonts.ui(size: 12.5, color: c.inkSoft),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SheetAction(
          icon: Icons.visibility_outlined,
          label: context.s.openDetails,
          onTap: () {
            Navigator.of(ctx).pop();
            showTaskDetailSheet(context, ref, task);
          },
        ),
        if (!task.isPackTask)
          SheetAction(
            icon: inCore ? Icons.remove_circle_outline : Icons.auto_awesome,
            label: inCore ? context.s.removeFromCore : context.s.addToCore,
            onTap: () {
              final old = inCore
                  ? const <Task>[]
                  : data.variantsIn(data.coreIds, task.id);
              ref.read(appProvider.notifier).toggleCore(task.id);
              Navigator.of(ctx).pop();
              if (old.isNotEmpty) {
                _toastReplaced(context, task, old);
                return;
              }
              showToast(
                context,
                inCore
                    ? context.s.outOfCoreToast(task.name)
                    : context.s.inCoreToast(task.name),
              );
            },
          ),
        SheetAction(
          icon: Icons.edit_outlined,
          label: context.s.renameTask,
          onTap: () {
            Navigator.of(ctx).pop();
            showRenameTaskSheet(context, ref, task);
          },
        ),
        if (task.canEditRequirements)
          SheetAction(
            icon: Icons.tune_rounded,
            label: context.s.editTask,
            onTap: () {
              Navigator.of(ctx).pop();
              showEditTaskSheet(context, ref, task);
            },
          ),
        // Una task del nucleo che vale anche qui: una variante per l'ambiente
        // attivo ne prende il posto solo li'.
        if (place != null &&
            place.useCore &&
            inCore &&
            !task.archived &&
            AppStats.variantEligible(task) &&
            !place.taskIds.contains(task.id) &&
            // Anche se oggi non e' prevista: li' ce n'e' gia' una.
            data.variantsIn(place.taskIds, task.id).isEmpty)
          SheetAction(
            icon: Icons.call_split_rounded,
            label: context.s.createVariantFor(place.name),
            onTap: () {
              Navigator.of(ctx).pop();
              _createVariantIn(context, ref, task, place);
            },
          ),
        if (AppStats.variantEligible(task) && !task.archived)
          SheetAction(
            icon: Icons.call_merge_rounded,
            label: context.s.linkAsVariant,
            onTap: () {
              Navigator.of(ctx).pop();
              showLinkVariantSheet(context, ref, task);
            },
          ),
        if (data.variantGroupOf(task).length > 1)
          SheetAction(
            icon: Icons.call_split_rounded,
            label: context.s.unlinkVariant,
            onTap: () {
              ref.read(appProvider.notifier).unlinkVariant(task);
              Navigator.of(ctx).pop();
              showToast(context, context.s.variantUnlinked);
            },
          ),
        if (!task.isPackTask)
          SheetAction(
            icon: Icons.delete_outline,
            label: context.s.deleteTask,
            danger: true,
            onTap: () {
              Navigator.of(ctx).pop();
              showDeleteTaskSheet(context, ref, task);
            },
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(context.s.packTaskLocked,
                style: WayFonts.mono(size: 10.5, color: c.inkFaint)),
          ),
      ],
    ),
  );
}

/// Tocco su un'abitudine spenta (nessuna sua variante e' nell'ambiente
/// attivo): aggiungerla qui cosi' com'e', oppure crearne una variante.
Future<void> showNotInPlaceSheet(
  BuildContext context,
  WidgetRef ref,
  List<Task> group,
) async {
  final data = ref.read(appProvider);
  final place = data.activePlace;
  if (place == null) return showTaskDetailSheet(context, ref, group.first);
  final addable = group.where((t) => !t.archived).toList();
  final root = group.first;

  await showAppSheet<void>(
    context,
    builder: (ctx) {
      final s = context.s;
      void add(Task t) {
        ref
            .read(appProvider.notifier)
            .addTaskToPlace(place.id, t.id, alsoTrigger: t.triggerId);
        Navigator.of(ctx).pop();
        showToast(context, s.addedToPlace(t.name, place.name));
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(
            s.notInPlace(root.name, place.name),
            subtitle: s.notInPlaceBody,
          ),
          const SizedBox(height: 14),
          for (final t in addable)
            SheetAction(
              icon: Icons.add_rounded,
              label: addable.length == 1
                  ? s.addToPlace(place.name)
                  : s.addVariantToPlace(t.name, t.shownLevel, place.name),
              onTap: () => add(t),
            ),
          if (AppStats.variantEligible(root))
            SheetAction(
              icon: Icons.call_split_rounded,
              label: s.createVariantFor(place.name),
              onTap: () {
                Navigator.of(ctx).pop();
                _createVariantIn(context, ref, root, place);
              },
            ),
          SheetAction(
            icon: Icons.visibility_outlined,
            label: s.openDetails,
            onTap: () {
              Navigator.of(ctx).pop();
              showTaskDetailSheet(context, ref, root);
            },
          ),
        ],
      );
    },
  );
}

/// Crea la variante di [task] per [place] e ne apre la modifica.
void _createVariantIn(
    BuildContext context, WidgetRef ref, Task task, Place place) {
  final id = ref.read(appProvider.notifier).createVariant(task, place.id);
  showToast(context, context.s.variantCreated);
  final created = ref.read(appProvider).taskById(id);
  if (created != null) showEditTaskSheet(context, ref, created);
}

/// Collega [task] come variante di un'altra task (per le varianti create a
/// mano prima che esistessero, anche con nomi diversi: "Pulizie mattina" e
/// "Pulizie sera").
Future<void> showLinkVariantSheet(
  BuildContext context,
  WidgetRef ref,
  Task task,
) {
  return showAppSheet<void>(context, builder: (ctx) {
    final c = context.c;
    final s = context.s;
    final data = ref.read(appProvider);
    final mine = data.variantRootId(task);
    final targets = [
      for (final g in data.variantGroups())
        if (data.variantRootId(g.first) != mine &&
            AppStats.variantEligible(g.first) &&
            !g.first.archived)
          g.first,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(s.linkAsVariantTitle, subtitle: s.linkAsVariantBody),
        const SizedBox(height: 12),
        if (targets.isEmpty)
          Text(s.noVariantTargets, style: WayFonts.ui(size: 13, color: c.inkFaint))
        else
          for (final t in targets)
            InkWell(
              onTap: () {
                ref.read(appProvider.notifier).linkVariant(task, t);
                final d = ref.read(appProvider);
                Navigator.of(ctx).pop();
                showToast(
                    context,
                    d.variantGroupOf(t).any(d.variantsOverlap)
                        ? s.variantLinkedOverlap
                        : s.variantLinked);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(taskIcon(t.iconKey), size: 20, color: c.inkSoft),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(t.name,
                          style: WayFonts.ui(size: 14, color: c.ink)),
                    ),
                    if (t.shownLevel case final level?)
                      Text('LV$level',
                          style: WayFonts.mono(size: 11, color: c.inkFaint)),
                    const SizedBox(width: 10),
                    Icon(Icons.call_merge_rounded, size: 20, color: c.accent),
                  ],
                ),
              ),
            ),
      ],
    );
  });
}

Future<void> showDeleteTaskSheet(
  BuildContext context,
  WidgetRef ref,
  Task task,
) async {
  final data = ref.read(appProvider);
  final usedByPlaces = data.places.where((p) => p.taskIds.contains(task.id)).length;
  final alsoCore = data.isCore(task.id);

  await showAppSheet<void>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(
          context.s.deleteConfirm(task.name),
          subtitle: usedByPlaces > 0 || alsoCore
              ? context.s.deleteBodyCore
              : context.s.deleteBodyPlain,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: GhostButton(
                label: context.s.cancel,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PrimaryButton(
                label: context.s.delete,
                color: context.c.hard,
                foreground: Colors.white,
                onPressed: () {
                  ref.read(appProvider.notifier).deleteTask(task.id);
                  Navigator.of(ctx).pop();
                  showToast(context, context.s.taskDeleted);
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

String _fixedWindow(S s, int startMin, int endMin) =>
    isAllDayWindow(startMin, endMin)
        ? s.allDay
        : '${hhmm(startMin)} – ${hhmm(endMin)}';

/// Finestra di una task collegata a un'altra: durata o scadenza fissa.
String _linkedWindow(S s, int minutes, int endMin) => endMin > 0
    ? s.winUntil(hhmm(endMin))
    : minutes <= 0
        ? s.winUntilEod
        : (minutes < 60 ? s.winMinutes(minutes) : s.winHours(minutes ~/ 60));

/// "Lun, Mer · 08:00 – 10:00": i giorni e gli orari in arrivo di [t].
String _scheduleSummary(S s, Task t, DatedSchedule next) {
  final days = next.days.length == 7
      ? s.everyDay
      : [for (final d in next.days) s.daysShort[d]].join(', ');
  final window = t.isCodependent
      ? _linkedWindow(s, next.windowMinutes, next.windowEndMin)
      : _fixedWindow(s, next.startMin, next.endMin);
  return '$days · $window';
}

Future<void> showTaskDetailSheet(
  BuildContext context,
  WidgetRef ref,
  Task task,
) async {
  final c = context.c;
  final data = ref.read(appProvider);
  final colors = difficultyColors(context, data.difficultyOf(task));
  final places = data.places
      .where((p) => p.taskIds.contains(task.id) || (p.useCore && data.isCore(task.id)))
      .map((p) => p.name)
      .toList();

  await showAppSheet<void>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: colors.bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(taskIcon(task.iconKey), size: 23, color: colors.fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task.name, style: WayFonts.display(size: 18, color: c.ink)),
                  Text(
                    [
                      if (task.shownLevel case final level?) 'LV$level',
                      switch (task.kind) {
                        TaskKind.measure => context.s.kindMeasure,
                        TaskKind.maintenance => context.s.kindMaintain,
                        TaskKind.abstinence => context.s.kindAbstinence,
                        TaskKind.complete => context.s.kindComplete,
                      },
                      if (task.kind == TaskKind.measure)
                        task.reward == RewardCurve.exponential
                            ? context.s.rewardExp
                            : context.s.rewardLinear,
                    ].join(' · '),
                    style: WayFonts.ui(size: 12.5, color: c.inkSoft),
                  ),
                ],
              ),
            ),
            DifficultyPill(data.difficultyOf(task)),
          ],
        ),
        const SizedBox(height: 16),
        Text(context.s.codepDaysLabel, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 7),
        Row(
          children: [
            for (var i = 0; i < 7; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: task.days.contains(i) ? c.accent : c.surface2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    context.s.dayShort[i],
                    style: WayFonts.mono(
                      size: 11,
                      weight: FontWeight.w600,
                      color: task.days.contains(i) ? c.accentInk : c.inkFaint,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        if (task.isCodependent) ...[
          Text(context.s.whenLabel.toUpperCase(),
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 6),
          Builder(builder: (_) {
            final data = ref.read(appProvider);
            final trigName = data.triggerOn(task, Dates.today())?.name ?? '';
            final win = _linkedWindow(
                context.s, task.windowMinutes, task.windowEndMin);
            return Text(context.s.codepDesc(trigName, win),
                style: WayFonts.ui(size: 12.5, color: c.inkSoft));
          }),
        ] else ...[
          Text(context.s.hoursCaps, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 6),
          Text(
            '${_fixedWindow(context.s, task.startMin, task.endMin)} · ${task.period == DomainPeriod.daily ? context.s.periodDaily : context.s.periodWeekly}',
            style: WayFonts.ui(size: 12.5, color: c.inkSoft),
          ),
        ],
        if (task.nextSchedule != null) ...[
          const SizedBox(height: 16),
          Text(context.s.fromTomorrowCaps,
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 6),
          Text(_scheduleSummary(context.s, task, task.nextSchedule!),
              style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
        ],
        // Ruggine: se la task è trascurata, lo diciamo e come si ripara.
        Builder(builder: (_) {
          final d = ref.read(appProvider);
          final rust = d.derivedRust(task);
          if (rust <= 0.05) return const SizedBox.shrink();
          final health = (100 * (1 - rust)).round();
          final left = d.rustRepairsLeft(task);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              Text(context.s.healthCaps, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
              const SizedBox(height: 6),
              Text(
                context.s.rustingNote(health, left),
                style: WayFonts.ui(size: 12.5, color: c.hard),
              ),
            ],
          );
        }),
        if (task.kind == TaskKind.measure) ...[
          const SizedBox(height: 16),
          Text(context.s.targetCaps, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 6),
          Text(
            context.s.objective(_num(task.target)),
            style: WayFonts.ui(size: 12.5, color: c.inkSoft),
          ),
          if (task.reward == RewardCurve.exponential) ...[
            const SizedBox(height: 16),
            Text(context.s.growthCurve,
                style: WayFonts.label(color: c.inkFaint, size: 9.5)),
            const SizedBox(height: 10),
            _GrowthCurveChart(task: task),
          ],
        ],
        const SizedBox(height: 16),
        Text(
          context.s.criteriaCaps(task.criteria.length),
          style: WayFonts.label(color: c.inkFaint, size: 9.5),
        ),
        const SizedBox(height: 6),
        if (task.criteria.isEmpty)
          Text(context.s.noCriterion, style: WayFonts.ui(size: 12.5, color: c.inkFaint))
        else
          for (var i = 0; i < task.criteria.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 20,
                    child: Text(
                      '${i + 1}',
                      style: WayFonts.mono(
                        size: 11,
                        weight: FontWeight.w600,
                        color: colors.fg,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      task.criteria[i].text,
                      style: WayFonts.ui(size: 13, color: c.ink),
                    ),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 16),
        Text(context.s.presentInCaps, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 6),
        Text(
          places.isEmpty ? context.s.noEnvironments : places.join(' · '),
          style: WayFonts.ui(size: 12.5, color: c.inkSoft),
        ),
        const SizedBox(height: 18),
        // Nome e icona sempre; requisiti, tipo e orari solo nel margine.
        GhostButton(
          label: context.s.renameTask,
          onPressed: () {
            Navigator.of(ctx).pop();
            showRenameTaskSheet(context, ref, task);
          },
        ),
        const SizedBox(height: 8),
        if (task.canEditRequirements) ...[
          GhostButton(
            label: context.s.editTask,
            onPressed: () {
              Navigator.of(ctx).pop();
              showEditTaskSheet(context, ref, task);
            },
          ),
          const SizedBox(height: 8),
        ],
        if (task.archived) ...[
          GhostButton(
            label: context.s.reactivateTask,
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(appProvider.notifier).unarchiveTask(task);
              showToast(context, context.s.taskReactivated);
            },
          ),
          const SizedBox(height: 8),
        ],
        GhostButton(
          label: context.s.deleteTask,
          foreground: c.hard,
          onPressed: () {
            Navigator.of(ctx).pop();
            showDeleteTaskSheet(context, ref, task);
          },
        ),
      ],
    ),
  );
}

/// Gestione della Core Session con la stessa sheet degli ambienti: header con
/// icona, task del nucleo rimovibili, "Aggiungi task" in fondo. Niente
/// attiva/elimina: il nucleo vale in ogni ambiente che lo tiene acceso.
Future<void> showCorePickerSheet(BuildContext context, WidgetRef ref) =>
    showAppSheet<void>(context, builder: (ctx) => const _CoreDetailSheet());

class _CoreDetailSheet extends ConsumerWidget {
  const _CoreDetailSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    final data = ref.watch(appProvider);
    final ctrl = ref.read(appProvider.notifier);
    final core = [
      for (final id in data.coreIds)
        if (data.taskById(id) != null) data.taskById(id)!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: c.accentTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child:
                  Icon(Icons.all_inclusive_rounded, size: 23, color: c.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(s.myCoreSession,
                  style: WayFonts.display(size: 18, color: c.ink)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(s.coreNote,
            style: WayFonts.ui(size: 12.5, color: c.inkFaint, height: 1.4)),
        const SizedBox(height: 16),
        Text('${s.tasksInCore} (${core.length})',
            style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 8),
        if (core.isEmpty)
          Text(s.noTasks, style: WayFonts.ui(size: 12.5, color: c.inkFaint))
        else
          for (final t in core)
            _PlaceTaskRow(
              task: t,
              note: _coreVariantNote(s, data, t),
              onOpen: () => showTaskDetailSheet(context, ref, t),
              removeLabel: s.removeFromCore,
              onRemove: t.isPackTask ? null : () => ctrl.toggleCore(t.id),
            ),
        const SizedBox(height: 8),
        GhostButton(
          label: s.addTaskToEnv,
          onPressed: () => _showAddTaskToCore(context, ref),
        ),
      ],
    );
  }
}

/// Dice quale variante e' uscita quando [t] ne ha preso il posto.
void _toastReplaced(BuildContext context, Task t, List<Task> old) {
  if (old.isEmpty) return;
  final o = old.first;
  showToast(context, context.s.variantReplaced(t.name, t.shownLevel, o.name, o.shownLevel));
}

/// Picker delle task aggiungibili al nucleo (non gia' dentro, niente pack).
Future<void> _showAddTaskToCore(BuildContext context, WidgetRef ref) {
  return showAppSheet<void>(context, builder: (ctx) {
    final c = context.c;
    final s = context.s;
    final data = ref.read(appProvider);
    final addable = data.tasks
        .where((t) => !t.isPackTask && !t.archived && !data.isCore(t.id))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(s.addToCore),
        const SizedBox(height: 12),
        if (addable.isEmpty)
          Text(s.allInCore, style: WayFonts.ui(size: 13, color: c.inkFaint))
        else
          for (final t in addable)
            InkWell(
              onTap: () {
                final old = data.variantsIn(data.coreIds, t.id);
                ref.read(appProvider.notifier).toggleCore(t.id);
                Navigator.of(ctx).pop();
                _toastReplaced(context, t, old);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(taskIcon(t.iconKey), size: 20, color: c.inkSoft),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(t.name,
                          style: WayFonts.ui(size: 14, color: c.ink)),
                    ),
                    Icon(Icons.add_rounded, size: 20, color: c.accent),
                  ],
                ),
              ),
            ),
      ],
    );
  });
}

/// Editor del singolo criterio. Torna il testo, o null se si annulla.
Future<String?> showCriterionSheet(
  BuildContext context, {
  String? initial,
  VoidCallback? onDelete,
}) {
  final controller = TextEditingController(text: initial ?? '');
  return showAppSheet<String>(
    context,
    builder: (ctx) {
      final c = ctx.c;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(
            initial == null ? context.s.newCriterion : context.s.editCriterion,
            subtitle:
                context.s.criterionHelp,
          ),
          const SizedBox(height: 13),
          TextField(
            controller: controller,
            autofocus: true,
            maxLines: 3,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            style: WayFonts.ui(size: 13.5, color: c.ink),
            decoration: InputDecoration(
              hintText: context.s.criterionExample,
              hintStyle: WayFonts.ui(size: 13.5, color: c.inkFaint),
              filled: true,
              fillColor: c.surface2,
              contentPadding: const EdgeInsets.all(13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.accent),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (onDelete != null) ...[
                Expanded(
                  child: GhostButton(
                    label: context.s.delete,
                    foreground: c.hard,
                    onPressed: () {
                      onDelete();
                      Navigator.of(ctx).pop();
                    },
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                flex: 2,
                child: PrimaryButton(
                  label: context.s.save,
                  onPressed: () {
                    final text = controller.text.trim();
                    if (text.isEmpty) return;
                    Navigator.of(ctx).pop(text);
                  },
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

// --- Fogli degli ambienti ---------------------------------------------------

/// Schermata unica di gestione dell'ambiente: niente piu' vista in sola
/// lettura + wizard separato. Nome/icona inline, task dell'ambiente gestibili
/// qui, task del core mostrate come ereditate (sola lettura).
Future<void> showPlaceDetailSheet(
  BuildContext context,
  WidgetRef ref,
  Place place,
) =>
    showAppSheet<void>(context,
        builder: (ctx) => _PlaceDetailSheet(placeId: place.id));

class _PlaceDetailSheet extends ConsumerWidget {
  const _PlaceDetailSheet({required this.placeId});
  final String placeId;

  Task? _byId(AppData data, String id) {
    for (final t in data.tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    final data = ref.watch(appProvider);
    final place = () {
      for (final p in data.places) {
        if (p.id == placeId) return p;
      }
      return null;
    }();
    if (place == null) return const SizedBox.shrink(); // eliminato

    final ctrl = ref.read(appProvider.notifier);
    // Le task del core valgono ovunque: non le ripetiamo qui (niente switch,
    // niente elenco "dal core"). Mostriamo solo le task proprie dell'ambiente.
    final coreSet = data.coreIds.toSet();
    final own = [
      for (final id in place.taskIds)
        if (!coreSet.contains(id))
          if (_byId(data, id) != null) _byId(data, id)!,
    ];
    final isActive = data.activePlaceId == place.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // --- header con rename/icona inline ---
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: c.accentTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(placeGlyph(place.glyphKey), size: 23, color: c.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child:
                  Text(place.name, style: WayFonts.display(size: 18, color: c.ink)),
            ),
            IconButton(
              icon: Icon(Icons.edit_outlined, size: 20, color: c.inkFaint),
              onPressed: () => _showPlaceRename(context, ref, place),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (!isActive) ...[
          PrimaryButton(
            label: s.activate,
            onPressed: () {
              ctrl.activatePlace(place.id);
              Navigator.of(context).pop();
              showToast(context, s.activeEnv(place.name));
            },
          ),
          const SizedBox(height: 16),
        ],
        // --- task dell'ambiente (gestibili) ---
        Text('${s.tasksInEnv} (${own.length})',
            style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 8),
        if (own.isEmpty)
          Text(s.noTasks, style: WayFonts.ui(size: 12.5, color: c.inkFaint))
        else
          for (final t in own)
            _PlaceTaskRow(
              task: t,
              note: _placeVariantNote(s, data, t, place),
              onOpen: () => showTaskDetailSheet(context, ref, t),
              removeLabel: s.removeFromEnv,
              onRemove: () => ctrl.updatePlace(place.copyWith(
                  taskIds: place.taskIds.where((x) => x != t.id).toList())),
            ),
        const SizedBox(height: 8),
        // Aggiungi task ed elimina ambiente, vicini (niente core in mezzo).
        GhostButton(
          label: s.addTaskToEnv,
          onPressed: () => _showAddTaskToPlace(context, ref, place),
        ),
        const SizedBox(height: 8),
        GhostButton(
          label: s.deleteEnvironment,
          foreground: c.hard,
          onPressed: () {
            ctrl.deletePlace(place.id);
            Navigator.of(context).pop();
            showToast(context, s.environmentDeleted);
          },
        ),
      ],
    );
  }
}

/// Nel nucleo: la variante e' coperta da un'altra del nucleo, o da quella
/// dell'ambiente attivo, o e' gia' stata svolta oggi con un'altra.
String? _coreVariantNote(S s, AppData data, Task t) {
  final inCore = data.coveredBy(t, null);
  if (inCore != null) return s.variantCovered(inCore.name, inCore.shownLevel);
  final place = data.activePlace;
  if (place != null && place.useCore) {
    final here = data.coveredBy(t, place);
    if (here != null) {
      return s.variantCoveredIn(here.name, here.shownLevel, place.name);
    }
  }
  final done = data.doneInsteadOf(t);
  return done == null ? null : s.variantDoneToday(done.name, done.shownLevel);
}

/// In un ambiente: la variante e' coperta da un'altra dello stesso ambiente,
/// oppure e' lei a prendere il posto di quella del nucleo.
String? _placeVariantNote(S s, AppData data, Task t, Place place) {
  if (t.archived) return null;
  final by = data.coveredBy(t, place);
  if (by != null) return s.variantCovered(by.name, by.shownLevel);
  if (!place.useCore) return null;
  final core = data.variantsIn(data.coreIds, t.id);
  return core.isEmpty
      ? null
      : s.variantCoversCore(core.first.name, core.first.shownLevel);
}

/// Riga task compatta dentro la gestione ambiente o core: il tocco apre il
/// dettaglio (con Rinomina e Modifica), la X la toglie da qui senza eliminarla.
class _PlaceTaskRow extends StatelessWidget {
  const _PlaceTaskRow(
      {required this.task,
      this.note,
      required this.onOpen,
      required this.removeLabel,
      required this.onRemove});
  final Task task;

  /// Riga piccola sotto il nome: quale variante vale qui.
  final String? note;
  final VoidCallback onOpen;
  final String removeLabel;

  /// null = da qui non si toglie (task di un pack).
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(taskIcon(task.iconKey), size: 19, color: c.inkSoft),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WayFonts.ui(size: 13.5, color: c.ink)),
                  if (note != null)
                    Text(note!,
                        style: WayFonts.ui(size: 11.5, color: c.inkSoft)),
                ],
              ),
            ),
            IconButton(
              tooltip: s.openDetails,
              icon: Icon(Icons.chevron_right_rounded,
                  size: 20, color: c.inkSoft),
              onPressed: onOpen,
            ),
            if (onRemove == null)
              const SizedBox(width: 48)
            else
              IconButton(
                tooltip: removeLabel,
                icon: Icon(Icons.close_rounded, size: 18, color: c.inkFaint),
                onPressed: onRemove,
              ),
          ],
        ),
      ),
    );
  }
}

/// Picker delle task aggiungibili all'ambiente (non gia' presenti, non core).
Future<void> _showAddTaskToPlace(
    BuildContext context, WidgetRef ref, Place place) {
  return showAppSheet<void>(context, builder: (ctx) {
    final c = context.c;
    final s = context.s;
    final data = ref.read(appProvider);
    final coreSet = data.coreIds.toSet(); // le task del core non si ri-aggiungono
    final addable = data.tasks
        .where((t) =>
            !t.archived &&
            !place.taskIds.contains(t.id) &&
            !coreSet.contains(t.id))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(s.addTaskToEnv),
        const SizedBox(height: 12),
        if (addable.isEmpty)
          Text(s.noAddableTasks, style: WayFonts.ui(size: 13, color: c.inkFaint))
        else
          for (final t in addable)
            InkWell(
              onTap: () {
                final old = data.variantsIn(place.taskIds, t.id);
                ref
                    .read(appProvider.notifier)
                    .addTaskToPlace(place.id, t.id, alsoTrigger: t.triggerId);
                Navigator.of(ctx).pop();
                _toastReplaced(context, t, old);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(taskIcon(t.iconKey), size: 20, color: c.inkSoft),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(t.name,
                          style: WayFonts.ui(size: 14, color: c.ink)),
                    ),
                    Icon(Icons.add_rounded, size: 20, color: c.accent),
                  ],
                ),
              ),
            ),
      ],
    );
  });
}

/// Rinomina ambiente + cambio icona (inline, sempre disponibile).
Future<void> _showPlaceRename(
    BuildContext context, WidgetRef ref, Place place) {
  return showAppSheet<void>(context, builder: (ctx) {
    final name = TextEditingController(text: place.name);
    var glyph = place.glyphKey;
    return StatefulBuilder(builder: (ctx, setLocal) {
      final c = context.c;
      final s = context.s;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(s.editEnvironment),
          const SizedBox(height: 16),
          LabeledField(label: s.name, controller: name, hint: s.nameHint),
          const SizedBox(height: 16),
          Text(s.icon, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 7),
          IconPicker(
            icons: placeGlyphs,
            selected: glyph,
            onSelect: (k) => setLocal(() => glyph = k),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: s.save,
            onPressed: () {
              final n = name.text.trim();
              if (n.isEmpty) return;
              ref
                  .read(appProvider.notifier)
                  .updatePlace(place.copyWith(name: n, glyphKey: glyph));
              Navigator.of(ctx).pop();
            },
          ),
        ],
      );
    });
  });
}

String _num(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// Profilo e controlli del prototipo.
///
/// Le due modalita' non sono un interruttore da prodotto finito: servono
/// a mostrare l'app popolata oppure il primo utilizzo. Ognuna ha il suo
/// archivio, quindi passare dall'una all'altra non distrugge il lavoro.

/// Rinomina task + cambio icona: sempre disponibile, separato dai requisiti.
Future<void> showRenameTaskSheet(
        BuildContext context, WidgetRef ref, Task task) =>
    showAppSheet<void>(context, builder: (ctx) => _RenameTaskSheet(task: task));

class _RenameTaskSheet extends ConsumerStatefulWidget {
  const _RenameTaskSheet({required this.task});
  final Task task;

  @override
  ConsumerState<_RenameTaskSheet> createState() => _RenameTaskSheetState();
}

class _RenameTaskSheetState extends ConsumerState<_RenameTaskSheet> {
  late final _name = TextEditingController(text: widget.task.name);
  late String _iconKey = widget.task.iconKey;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    // Sulla versione aggiornata della task, mai su una copia vecchia.
    final cur = ref.read(appProvider).taskById(widget.task.id);
    if (cur != null) {
      ref
          .read(appProvider.notifier)
          .renameTask(cur, name: name, iconKey: _iconKey);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(s.renameTask),
        const SizedBox(height: 16),
        LabeledField(label: s.name, controller: _name, hint: s.nameHint),
        const SizedBox(height: 16),
        Text(s.icon, style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 7),
        // Le icone sono tante: scorrono qui dentro, cosi' Salva resta in vista.
        SizedBox(
          height: 230,
          child: SingleChildScrollView(
            child: IconPicker(
              icons: taskIcons,
              selected: _iconKey,
              onSelect: (k) => setState(() => _iconKey = k),
            ),
          ),
        ),
        const SizedBox(height: 16),
        PrimaryButton(label: s.save, onPressed: _save),
      ],
    );
  }
}

/// Modifica dei requisiti (con tipo, giorni e orari), solo nel margine
/// ([Task.canEditRequirements]). Nome e icona: [showRenameTaskSheet].
void showEditTaskSheet(BuildContext context, WidgetRef ref, Task task) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'task_edit'),
      builder: (_) => TaskEditorScreen(taskId: task.id, mode: TaskEditMode.edit),
    ),
  );
}

/// Curva di crescita del number esponenziale: punti in funzione del progresso
/// (0 -> target) al livello attuale (pieno) e al successivo (trasparente).
class _GrowthCurveChart extends StatelessWidget {
  const _GrowthCurveChart({required this.task});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 118,
        child: CustomPaint(
          painter: _GrowthCurvePainter(
            task: task,
            current: c.accent,
            next: c.accent.withValues(alpha: 0.28),
            grid: c.lineSoft,
          ),
          child: const SizedBox.expand(),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        _dot(c.accent),
        const SizedBox(width: 5),
        Text('LV${task.level}',
            style: WayFonts.mono(size: 9.5, color: c.inkSoft)),
        const SizedBox(width: 14),
        _dot(c.accent.withValues(alpha: 0.4)),
        const SizedBox(width: 5),
        Text('LV${task.level + 1}',
            style: WayFonts.mono(size: 9.5, color: c.inkFaint)),
        const Spacer(),
        Text('0 → target',
            style: WayFonts.mono(size: 9, color: c.inkFaint)),
      ]),
    ]);
  }

  Widget _dot(Color col) => Container(
      width: 8, height: 8,
      decoration: BoxDecoration(color: col, shape: BoxShape.circle));
}

class _GrowthCurvePainter extends CustomPainter {
  _GrowthCurvePainter(
      {required this.task,
      required this.current,
      required this.next,
      required this.grid});
  final Task task;
  final Color current, next, grid;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 3.0, n = 48;
    final w = size.width - pad * 2;
    final h = size.height - pad * 2;
    final cur = <double>[];
    final nxt = <double>[];
    for (var i = 0; i <= n; i++) {
      final p = i / n;
      cur.add(numberCurvePoint(task, p, task.level));
      nxt.add(numberCurvePoint(task, p, task.level + 1));
    }
    final maxY = [...cur, ...nxt].reduce((a, b) => a > b ? a : b);
    if (maxY <= 0) return;
    Offset at(int i, List<double> v) =>
        Offset(pad + (i / n) * w, pad + h - (v[i] / maxY) * h);

    canvas.drawLine(Offset(pad, pad + h), Offset(pad + w, pad + h),
        Paint()..color = grid..strokeWidth = 1);

    Path pathOf(List<double> v) {
      final path = Path()..moveTo(at(0, v).dx, at(0, v).dy);
      for (var i = 1; i <= n; i++) {
        path.lineTo(at(i, v).dx, at(i, v).dy);
      }
      return path;
    }

    canvas.drawPath(
        pathOf(nxt),
        Paint()
          ..color = next
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
    canvas.drawPath(
        pathOf(cur),
        Paint()
          ..color = current
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_GrowthCurvePainter old) =>
      old.task.level != task.level || old.task.reward != task.reward;
}
