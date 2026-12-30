
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../data/glyphs.dart';
import '../l10n/strings.dart';
import '../models/goal_engine.dart';
import 'goals_screen.dart' show TrackingCard;
import '../models/sabus_scoring.dart';
import '../models/share_moment.dart';
import '../models/wrapped.dart';
import 'account_screen.dart';
import 'review_screen.dart';
import '../sheets/sheets.dart' show showAppSheet, SheetTitle;
import 'task_editor_screen.dart';
import 'pack_upgrade_screen.dart';
import 'share_screen.dart';
import '../fx/anchors.dart';
import '../fx/fx_controller.dart';
import '../fx/haptics.dart';
import '../fx/reward.dart';
import '../models/app_data.dart';
import '../models/day_rating.dart';
import '../models/models.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/progress_ring.dart';
import '../widgets/rust_bonus_card.dart';
import '../widgets/rust_dot.dart';
import '../widgets/trend_parts.dart' show scoreColor;
import '../widgets/week_glance.dart';

/// Home: dove si esegue. Le task non si creano qui, si registrano.
class HomeScreen extends ConsumerWidget {
  const HomeScreen(
      {super.key, required this.onOpenPlaces, required this.onOpenTrend});

  final VoidCallback onOpenPlaces;
  final VoidCallback onOpenTrend;

  /// Un solo punto di scrittura per l'esecuzione: calcola il prima e il
  /// dopo, aggiorna, e decide quanto festeggiare.
  Widget _taskCard(BuildContext context, WidgetRef ref, AppData data,
      Task task, DateTime today) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _lockedWrap(
        // L'uscita dalla finestra blocca solo il check-in, non review/upgrade.
        !data.evolvePending(task) && !data.inWindowNow(task),
        switch (task.kind) {
          TaskKind.maintenance => _MaintenanceRow(task: task, day: today),
          TaskKind.abstinence => _AbstinenceRow(task: task, day: today),
          _ => _ExecutionRow(
              key: ValueKey(task.id),
              task: task,
              day: today,
              onCommit: (v) => _commit(ref, task, v),
            ),
        },
      ),
    );
  }

  void _commit(WidgetRef ref, Task task, double value) {
    final data = ref.read(appProvider);
    final fx = ref.read(fxProvider);
    final today = Dates.today();

    final beforeTask = data.percentOf(task, today);
    final beforeDay = data.dayPercentSabus(today) ?? 0;

    // Ogni check-in si sente; il completamento aggiunge il suo colpo sopra.
    WayHaptics.light();
    ref.read(appProvider.notifier).setValue(task, value, day: today);

    final after = ref.read(appProvider);
    final afterTask = after.percentOf(task, today);
    final afterDay = after.dayPercentSabus(today) ?? 0;

    final taskWon = beforeTask < 100 && afterTask >= 100;
    final dayWon = beforeDay < 100 && afterDay >= 100;
    if (taskWon && !dayWon) {
      Reward.taskDone(S(ref.read(localeProvider)), fx, task, anchorOf(taskAnchorKey(task.id)));
    }

    if (dayWon) {
      final list = after.tasksFor(today);
      final place = after.activePlace;
      Reward.dayDone(
        S(ref.read(localeProvider)),
        fx,
        origin: anchorOf(ringKey),
        percent: afterDay,
        done: list.where((t) => after.percentOf(t, today) >= 100).length,
        total: list.length,
        streak: after.dayWinStreak(),
        placeName: place?.name ?? 'Core Session',
        // Nel tutorial la giornata e' finta: niente da condividere.
        share: ref.read(tutorialActiveProvider)
            ? null
            : after.shareDay(S(ref.read(localeProvider))),
      );
      _maybeAskReview(ref, after);
    }
  }

  /// La recensione si chiede a festa finita, mai sopra un altro foglio.
  /// Niente richiesta nel tutorial ne' nella modalita' con dati demo.
  void _maybeAskReview(WidgetRef ref, AppData after) {
    if (ref.read(tutorialActiveProvider) ||
        ref.read(modeProvider) == PrototypeMode.proxy) {
      return;
    }
    final review = ref.read(reviewPromptProvider);
    if (!review.eligible(after)) return;
    final fx = ref.read(fxProvider);
    final context = ref.context;
    review.afterFullDay(
      idle: () =>
          fx.card == null &&
          fx.notification == null &&
          context.mounted &&
          (ModalRoute.of(context)?.isCurrent ?? false) &&
          // null = nessun cambio di stato dall'avvio: l'app e' davanti.
          (WidgetsBinding.instance.lifecycleState ??
                  AppLifecycleState.resumed) ==
              AppLifecycleState.resumed,
      // Nel frattempo la spunta puo' essere stata tolta.
      valid: () => context.mounted && review.eligible(ref.read(appProvider)),
    );
  }

  /// Vista "tutte": invece di un flat mix di stati, raggruppa le task per
  /// stato (disponibili / in attesa / mantenimento / completate / fallite) con la stessa card. Mostra solo i gruppi non vuoti.
  List<Widget> _groupedAll(BuildContext context, WidgetRef ref, AppData data,
      List<Task> tasks, DateTime today) {
    final avail = <Task>[],
        waiting = <Task>[],
        maint = <Task>[],
        doneL = <Task>[],
        failed = <Task>[];
    for (final t in tasks) {
      // tasksForFilter parte da tasksFor(today): sono tutte previste oggi.
      if (data.percentOf(t, today) >= 100) {
        doneL.add(t);
      } else if (data.windowPassedToday(t)) {
        failed.add(t);
      } else if (t.kind == TaskKind.maintenance ||
          t.kind == TaskKind.abstinence) {
        maint.add(t);
      } else if (!data.inWindowNow(t)) {
        // Non disponibile ADESSO: fuori dalla fascia oraria (es. Pranzo 12-14)
        // o codipendente col trigger non ancora fatto. Stesso criterio del tab
        // "Disponibili", cosi' i due gruppi restano coerenti.
        waiting.add(t);
      } else {
        avail.add(t);
      }
    }
    final s = context.s;
    final out = <Widget>[];
    void section(String label, List<Task> list) {
      if (list.isEmpty) return;
      if (out.isNotEmpty) out.add(const SizedBox(height: 18));
      out.add(SectionLabel(label));
      out.add(const SizedBox(height: 8));
      for (final t in list) {
        out.add(_taskCard(context, ref, data, t, today));
      }
    }

    section(s.filterAvailable, avail);
    section(s.groupWaiting, waiting);
    section(s.maintenance, maint);
    section(s.groupDone, doneL);
    section(s.groupFailed, failed);
    return out;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(clockProvider); // ridisegna al passare dei minuti
    final c = context.c;
    final data = ref.watch(appProvider);
    final today = Dates.today();
    final filter = ref.watch(homeFilterProvider);
    final tasks = [...data.tasksForFilter(filter)]
      ..sort((a, b) {
        // 1) raggruppa per tipo; 2) dentro il gruppo, le piu' vicine all'upgrade
        final k = _kindOrder(a.kind).compareTo(_kindOrder(b.kind));
        if (k != 0) return k;
        return data.upgradeRemaining(a).compareTo(data.upgradeRemaining(b));
      });
    final scheduled = data.tasksFor(today);
    final hiddenCount = data.hiddenDay == Dates.key(today)
        ? scheduled.where((t) => data.hidden.contains(t.id)).length
        : 0;
    final score = data.dayPercentSabus(today) ?? 0; // allineato al Sabus (come i grafici e il Trend)
    // Quota dell'anello che viene dal bonus (colore reward).
    final basePct = data.dayBasePct(today) ?? score.toDouble();
    final bonusPts = (score - basePct).round().clamp(0, score);
    final done =
        scheduled.where((t) => data.percentOf(t, today) >= 100).length;
    final place = data.activePlace;
    final hour = DateTime.now().hour;
    final greeting = context.s.greeting(hour);
    // Nome profilo (stessa chiave di account_screen). Vuoto -> saluto generico.
    final name =
        ref.read(prefsProvider).getString('way.profile.name')?.trim() ?? '';

    return RefreshIndicator(
      onRefresh: () async => ref.read(appProvider.notifier).refresh(),
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? greeting : '$greeting,',
                    style: WayFonts.display(size: 24, color: c.ink),
                  ),
                  if (name.isNotEmpty)
                    Text(
                      name,
                      style: WayFonts.display(size: 24, color: c.accent),
                    ),
                ],
              ),
            ),
            Semantics(
              button: true,
              label: context.s.refreshToday,
              excludeSemantics: true,
              onTap: () => ref.read(appProvider.notifier).refresh(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  ref.read(appProvider.notifier).refresh();
                  showToast(context, context.s.todayRefreshed);
                },
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(Icons.refresh_rounded,
                      size: 22, color: c.inkSoft),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Semantics(
              button: true,
              label: data.wrappedNew
                  ? '${context.s.account}, ${context.s.wrappedReady}'
                  : context.s.account,
              excludeSemantics: true,
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                      settings: const RouteSettings(name: 'account'),
                      builder: (_) => const AccountScreen())),
              child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                      settings: const RouteSettings(name: 'account'),
                      builder: (_) => const AccountScreen())),
              child: Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.surface2,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.line),
                  ),
                  // Iniziale del profilo; senza nome un'icona neutra
                  // (prima era una 'M' fissa per tutti).
                  child: name.isEmpty
                      ? Icon(Icons.person_outline, size: 20, color: c.inkSoft)
                      : Text(
                          name.characters.first.toUpperCase(),
                          style: WayFonts.display(size: 15, color: c.ink),
                        ),
                ),
                // Pallino: c'e' un Wrapped nuovo da aprire nel profilo.
                if (data.wrappedNew)
                  Positioned(
                    right: -1,
                    top: -1,
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        color: c.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.canvas, width: 2),
                      ),
                    ),
                  ),
              ]),
            ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _TodayCard(
          data: data,
          score: score,
          bonus: bonusPts,
          done: done,
          total: scheduled.length,
          place: place,
          onOpenPlaces: onOpenPlaces,
          onOpenTrend: onOpenTrend,
          share: data.shareDay(context.s),
        ),
        const SizedBox(height: 16),
        if (data.reviewAvailable) ...[
          _ReviewBanner(
            onOpen: () => Navigator.of(context).push(
              MaterialPageRoute(
              settings: const RouteSettings(name: 'review'),
              builder: (_) => const ReviewScreen()),
            ),
          ),
          const SizedBox(height: 16),
        ],
        // Task Tracking della domenica (obiettivi).
        if (data.trackingDueOn(today)) ...[
          TrackingCard(pending: data.goalsToTrack.length),
          const SizedBox(height: 16),
        ],
        SectionLabel(context.s.todayExecution),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Segmented<HomeFilter>(
                values: HomeFilter.values,
                labels: [context.s.filterAvailable, context.s.filterAll],
                selected: filter,
                onChanged: (f) =>
                    ref.read(homeFilterProvider.notifier).state = f,
              ),
            ),
            if (hiddenCount > 0) ...[
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () =>
                    ref.read(appProvider.notifier).showHiddenToday(),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.visibility_outlined, size: 15, color: c.inkFaint),
                  const SizedBox(width: 4),
                  Text('$hiddenCount',
                      style: WayFonts.mono(size: 11, color: c.inkFaint)),
                ]),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (tasks.isEmpty)
          scheduled.isEmpty
              ? EmptyStateBox(
                  icon: Icons.checklist_outlined,
                  title: context.s.freeDay,
                  body: context.s.emptyEnvBody,
                )
              : _emptyAvailable(context, data)
        else if (filter == HomeFilter.disponibili)
          for (final task in tasks)
            Dismissible(
              key: ValueKey('hide-${task.id}'),
              direction: DismissDirection.horizontal,
              onDismissed: (_) =>
                  ref.read(appProvider.notifier).hideTaskToday(task.id),
              background: _hideBackground(context, Alignment.centerLeft),
              secondaryBackground:
                  _hideBackground(context, Alignment.centerRight),
              child: _taskCard(context, ref, data, task, today),
            )
        else
          ..._groupedAll(context, ref, data, tasks, today),
        const SizedBox(height: 22),
      ],
    ),
    );
  }
}

/// "Disponibili" vuota: dice il motivo e, se c'e', quando si riparte.
Widget _emptyAvailable(BuildContext context, AppData data) {
  final s = context.s;
  final why = data.emptyAvailableReason();
  final (icon, title, body) = switch (why.reason) {
    EmptyAvailable.allDone => (
        Icons.check_rounded,
        s.emptyAllDoneTitle,
        s.emptyAllDoneBody
      ),
    EmptyAvailable.later => (
        Icons.schedule_rounded,
        s.emptyLaterTitle,
        s.emptyLaterBody(hhmm(why.opensAt!))
      ),
    EmptyAvailable.hidden => (
        Icons.visibility_outlined,
        s.emptyHiddenTitle,
        s.emptyHiddenBody
      ),
    EmptyAvailable.closed => (
        Icons.bedtime_outlined,
        s.emptyClosedTitle,
        s.emptyClosedBody
      ),
  };
  return EmptyStateBox(icon: icon, title: title, body: body);
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.data,
    required this.score,
    required this.bonus,
    required this.done,
    required this.total,
    required this.place,
    required this.onOpenPlaces,
    required this.onOpenTrend,
    this.share,
  });

  /// C'e' solo a giornata completata.
  final ShareMoment? share;

  final AppData data;
  final int score;
  final int bonus;
  final int done;
  final int total;
  final Place? place;
  final VoidCallback onOpenPlaces;
  final VoidCallback onOpenTrend;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final today = Dates.today();
    final recent = glancePoints(data);
    final goal = data.averageGoal();
    // Se oggi alla media non si puo' arrivare, un voto sarebbe ingiusto.
    final pace = goal == null ? null : data.todayPace();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
        children: [
          ProgressRing(
            key: ringKey,
            percent: score,
            bonus: bonus,
            mark: goal?.percent?.round(),
            markColor: c.ink,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${context.s.daysLong[Dates.weekdayIndex(today)]}, '
                  '${today.day} ${context.s.months[today.month - 1]}',
                  style: WayFonts.ui(size: 11.5, color: c.inkFaint),
                ),
                const SizedBox(height: 3),
                Text(
                  context.s.doneOfTotal(done, total),
                  style: WayFonts.display(size: 16, color: c.ink),
                ),
                if (pace != null) ...[
                  const SizedBox(height: 4),
                  _DayVerdict(score: pace.score),
                ],
                const SizedBox(height: 9),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: onOpenPlaces,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 14, 9),
                        decoration: BoxDecoration(
                          color: c.surface3,
                          border: Border.all(color: c.line),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              place == null
                                  ? Icons.hub_outlined
                                  : placeGlyph(place!.glyphKey),
                              size: 14,
                              color: c.accent,
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                place?.name ?? 'Core Session',
                                overflow: TextOverflow.ellipsis,
                                style: WayFonts.ui(
                                  size: 12,
                                  weight: FontWeight.w700,
                                  color: c.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const BonusPill(),
                    if (share != null) SharePill(moment: share!),
                  ],
                ),
              ],
            ),
          ),
        ],
          ),
          if (recent.length > 1) ...[
            const SizedBox(height: 14),
            Container(height: 1, color: c.line),
            const SizedBox(height: 6),
            WeekGlance(points: recent, onTap: onOpenTrend),
          ],
        ],
      ),
    );
  }
}

/// Come sta andando la giornata, in due parole.
class _DayVerdict extends StatelessWidget {
  const _DayVerdict({required this.score});
  final double score;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final rating = ratingOf(score);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(
          switch (rating) {
            DayRating.farBelow || DayRating.below => Icons.trending_down_rounded,
            DayRating.usual => Icons.trending_flat_rounded,
            DayRating.above || DayRating.farAbove => Icons.trending_up_rounded,
          },
          size: 17,
          color: scoreColor(c, score)),
      const SizedBox(width: 6),
      Flexible(
        child: Text(context.s.dayVerdict(rating),
            style: WayFonts.ui(
                size: 13, weight: FontWeight.w700, color: c.ink)),
      ),
    ]);
  }
}

class _ReviewBanner extends StatelessWidget {
  const _ReviewBanner({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.accentTint,
          border: Border.all(color: c.accentSoft),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Icon(Icons.history_toggle_off, color: c.accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.s.yesterdayReview,
                  style: WayFonts.ui(size: 14, weight: FontWeight.w700, color: c.ink)),
              Text(context.s.reviewSubtitle,
                  style: WayFonts.mono(size: 10.5, color: c.inkSoft)),
            ]),
          ),
          Icon(Icons.chevron_right, color: c.inkFaint),
        ]),
      ),
    );
  }
}

class _MaintenanceRow extends ConsumerWidget {
  const _MaintenanceRow({required this.task, required this.day});
  final Task task;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final mask = data.valueOf(task, day).toInt();
    final compromised = mask != 0;
    final evolve = evolveControl(context, ref, task, data);
    bool broken(int i) => (mask & (1 << i)) != 0;
    final expanded = ref.watch(expandedCardsProvider).contains(task.id);
    // Il level up anticipato si vede sempre, non solo a card aperta.
    final up = expanded ||
            (data.earlyUpgradeAvailable(task) && data.inWindowNow(task))
        ? _upgradeLine(context, data, task)
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleExpanded(ref, task.id),
      child: Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: compromised ? c.hardTint : c.surface2,
        border: Border.all(color: compromised ? c.hard : c.line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _cardIcon(context, data, task, fg: compromised ? c.hard : null),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _nameRow(context, task),
                  const SizedBox(height: 7),
                  _compressedLine(context, data, task, day),
                  AnimatedSize(
                    duration: MediaQuery.of(context).disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: up == null
                        ? const SizedBox(height: 0)
                        : Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: up,
                          ),
                  ),
                ]),
          ),
          const SizedBox(width: 10),
          Icon(compromised ? Icons.cancel : Icons.verified,
              color: compromised ? c.hard : c.easy, size: 22),
        ]),
        if (task.criteria.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (var i = 0; i < task.criteria.length; i++)
              GestureDetector(
                onTap: () {
                  // Infrangere una condizione e' un passo indietro: si sente
                  // diverso da un tocco qualsiasi.
                  broken(i) ? WayHaptics.light() : WayHaptics.warning();
                  ref
                      .read(appProvider.notifier)
                      .toggleMaintenanceCondition(task, i, day: day);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: broken(i) ? c.hardTint : c.surface,
                    border: Border.all(color: broken(i) ? c.hard : c.line),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(broken(i) ? Icons.close : Icons.check,
                        size: 14, color: broken(i) ? c.hard : c.easy),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(task.criteria[i].text,
                          style: WayFonts.ui(
                              size: 12,
                              color: broken(i) ? c.hard : c.inkSoft,
                              decoration: broken(i)
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none)),
                    ),
                  ]),
                ),
              ),
          ]),
        ],
        if (evolve != null) _evolveLine(evolve),
      ]),
    ),
    );
  }
}

class _AbstinenceRow extends ConsumerWidget {
  const _AbstinenceRow({required this.task, required this.day});
  final Task task;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final relapsed = data.valueOf(task, day) != 0;
    final streak = data.derivedStreak(task);
    final evolve = evolveControl(context, ref, task, data);

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: relapsed ? c.hardTint : c.surface2,
        border: Border.all(color: relapsed ? c.hard : c.line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
        _cardIcon(context, data, task, fg: relapsed ? c.hard : null),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _nameRow(context, task),
                const SizedBox(height: 6),
                Row(children: [
                  Icon(Icons.local_fire_department,
                      size: 12, color: relapsed ? c.inkFaint : c.easy),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      relapsed
                          ? context.s.relapseToday
                          : context.s.cleanStreak(streak,
                              data.abstinenceRewardOn(task, day)
                                  .toStringAsFixed(1)),
                      style: WayFonts.mono(
                          size: 10.5, color: relapsed ? c.hard : c.easy)),
                  ),
                ]),
              ]),
        ),
        const SizedBox(width: 10),
        // "Ricaduta" resta sempre: concludere e' una proposta a parte.
        _lockedWrap(
            evolve != null && !data.inWindowNow(task),
            GestureDetector(
              onTap: () {
                relapsed ? WayHaptics.light() : WayHaptics.warning();
                ref.read(appProvider.notifier).toggleAbstinence(task, day: day);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: relapsed ? c.surface : c.hardTint,
                  border: Border.all(color: relapsed ? c.line : c.hard),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(relapsed ? context.s.cancel : context.s.relapse,
                    style: WayFonts.mono(
                        size: 11,
                        weight: FontWeight.w700,
                        color: relapsed ? c.inkSoft : c.hard)),
              ),
            )),
        ]),
        if (evolve != null) _evolveLine(evolve),
      ]),
    );
  }
}

class _ExecutionRow extends ConsumerWidget {
  const _ExecutionRow({
    super.key,
    required this.task,
    required this.day,
    required this.onCommit,
  });

  final Task task;
  final DateTime day;
  final ValueChanged<double> onCommit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final value = data.valueOf(task, day);
    final percent = data.percentOf(task, day);
    final complete = percent >= 100;
    final step = task.target >= 20 ? 5.0 : (task.target >= 8 ? 1.0 : 0.5);
    final evolve = evolveControl(context, ref, task, data);
    final measure = task.kind == TaskKind.measure;
    final earned = measure
        ? data.pointsAtValue(task, value + step) -
            data.pointsAtValue(task, value)
        : 0.0;
    final expanded = ref.watch(expandedCardsProvider).contains(task.id);
    // Il level up anticipato si vede sempre, non solo a card aperta.
    final up = expanded ||
            (data.earlyUpgradeAvailable(task) && data.inWindowNow(task))
        ? _upgradeLine(context, data, task)
        : null;

    // Codipendenza: la riga di stato spiega la finestra. Il blocco effettivo
    // del controllo lo gestisce _lockedWrap tramite inWindowNow().
    final win = data.windowNow(task);
    final alreadyDone = measure ? value >= task.target : value > 0;
    final gated = task.isCodependent && !win.open && !alreadyDone;
    final failed = data.windowPassedToday(task); // finestra chiusa, non completata
    final trigName = task.isCodependent
        ? (data.triggerOn(task, Dates.today())?.name ?? '')
        : '';
    String two(int n) => n.toString().padLeft(2, '0');
    // Finestra aperta: timer compatto ("21m · 08:46") che entra anche nelle
    // card strette delle number; diventa rosso negli ultimi 15 minuti.
    final nowMin = DateTime.now().hour * 60 + DateTime.now().minute;
    final left = win.open && win.closesAt != null
        ? (win.closesAt! - nowMin).clamp(0, 24 * 60)
        : null;
    final closeTime = win.closesAt == null
        ? ''
        : '${two((win.closesAt! ~/ 60) % 24)}:${two(win.closesAt! % 60)}';
    final urgent = left != null && left <= 15;
    final codepStatus = !task.isCodependent || alreadyDone
        ? null
        : (!win.open
            ? context.s.codepWaiting(trigName)
            : (left != null
                ? context.s.codepTimer(fmtLeft(left), closeTime)
                : context.s.codepUnlocked));
    final codepSemantics = left != null
        ? context.s.codepOpenUntil(closeTime)
        : codepStatus;
    final codepColor = gated ? c.inkFaint : (urgent ? c.hard : c.accent);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleExpanded(ref, task.id),
      child: Container(
      key: taskAnchorKey(task.id),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(
            color: failed ? c.hard : (complete ? c.accentSoft : c.line)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
        _cardIcon(context, data, task),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _nameRow(context, task,
                    trailing: measure
                        ? '${fmtNum(value)}/${fmtNum(task.target)}'
                        : null,
                    dim: complete),
                const SizedBox(height: 7),
                _compressedLine(context, data, task, day),
                if (failed) ...[
                  const SizedBox(height: 5),
                  Row(children: [
                    Icon(Icons.error_outline_rounded, size: 11, color: c.hard),
                    const SizedBox(width: 4),
                    Text(context.s.windowFailed,
                        style: WayFonts.mono(size: 9.5, color: c.hard)),
                  ]),
                ] else if (codepStatus != null) ...[
                  const SizedBox(height: 5),
                  Semantics(
                    label: codepSemantics,
                    excludeSemantics: true,
                    child: Row(children: [
                      Icon(gated ? Icons.lock_clock : Icons.hourglass_bottom,
                          size: 11, color: codepColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(codepStatus,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WayFonts.mono(
                                size: 9.5,
                                weight: urgent ? FontWeight.w700 : FontWeight.w400,
                                color: codepColor)),
                      ),
                    ]),
                  ),
                ],
                AnimatedSize(
                  duration: MediaQuery.of(context).disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: up == null
                      ? const SizedBox(height: 0)
                      : Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: up,
                        ),
                ),
              ]),
        ),
        const SizedBox(width: 10),
        // Il controllo del giorno resta sempre al suo posto: level up e review
        // stanno nella riga sotto. Fuori orario si blocca solo lui.
        _lockedWrap(
          evolve != null && !data.inWindowNow(task),
          !measure
          ? CheckButton(
              on: value > 0,
              label: task.name,
              onTap: () => onCommit(value > 0 ? 0 : 1))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                StepperControl(
                  value: value,
                  onMinus: () =>
                      onCommit((value - step).clamp(0, double.infinity)),
                  onPlus: () => onCommit(value + step),
                ),
                if (earned > 0) ...[
                  const SizedBox(height: 3),
                  Text('+${earned.toStringAsFixed(1)}',
                      style: WayFonts.mono(size: 9, color: c.accent)),
                ],
              ]),
        ),
        ]),
        if (evolve != null) _evolveLine(evolve),
      ]),
    ),
    );
  }
}

/// Riga sotto la card con l'azione di [evolveControl]: non toglie mai il posto
/// al comando con cui si segna la giornata.
Widget _evolveLine(Widget evolve) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Align(alignment: Alignment.centerRight, child: evolve),
    );

/// Pulsante d'azione (Level up / Rivedi / Archivia) da mostrare nella card,
/// sotto i controlli, quando la task e' in stato di evoluzione. null altrimenti.
Widget? evolveControl(
    BuildContext context, WidgetRef ref, Task task, AppData data) {
  final c = context.c;
  if (data.archiveSuggested(task)) {
    return _EvolvePill(
      label: context.s.archive,
      icon: Icons.emoji_events_outlined,
      color: c.easy,
      onTap: () => ref.read(appProvider.notifier).archiveTask(task),
    );
  }
  if (data.reconfigReady(task)) {
    return _EvolvePill(
      label: context.s.reconfigure,
      icon: Icons.build_outlined,
      color: c.hard,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          settings: const RouteSettings(name: 'task_reconfig'),
          builder: (_) =>
              TaskEditorScreen(taskId: task.id, mode: TaskEditMode.reconfig))),
    );
  }
  if (data.upgradeReady(task)) {
    return _EvolvePill(
      label: context.s.levelUp,
      icon: Icons.trending_up,
      color: c.accent,
      onTap: () => openLevelUp(context, task),
    );
  }
  // Fuori orario il check-in e' chiuso: il level up anticipato passa qui,
  // cosi' resta raggiungibile.
  if (data.earlyUpgradeAvailable(task) && !data.inWindowNow(task)) {
    return _EvolvePill(
      label: context.s.levelUpEarly,
      icon: Icons.bolt_rounded,
      color: c.easy,
      onTap: () => openLevelUp(context, task),
    );
  }
  return null;
}

/// Apre il level up giusto per la task (pack: passo pre-scriptato).
void openLevelUp(BuildContext context, Task task) {
  Navigator.of(context).push(MaterialPageRoute(
      settings: const RouteSettings(name: 'task_level_up'),
      builder: (_) => task.isPackTask
          ? PackUpgradeScreen(taskId: task.id)
          : TaskEditorScreen(taskId: task.id, mode: TaskEditMode.upgrade)));
}

class _EvolvePill extends StatelessWidget {
  const _EvolvePill({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pill = GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          border: Border.all(color: color.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(label,
              style:
                  WayFonts.mono(size: 11, weight: FontWeight.w700, color: color)),
        ]),
      ),
    );
    if (MediaQuery.of(context).disableAnimations) return pill;
    // Entra con un piccolo "pop" quando l'upgrade/reconfig diventa disponibile.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutBack,
      builder: (ctx, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
      ),
      child: pill,
    );
  }
}

/// Sfondo mostrato durante lo swipe di una card per nasconderla.
Widget _hideBackground(BuildContext context, Alignment align) {
  final c = context.c;
  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 22),
    alignment: align,
    decoration: BoxDecoration(
      color: c.surface3,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.visibility_off_outlined, size: 18, color: c.inkFaint),
        const SizedBox(width: 6),
        Text(context.s.hide,
            style: WayFonts.mono(
                size: 11, weight: FontWeight.w700, color: c.inkFaint)),
      ],
    ),
  );
}


/// Task fuori dalla finestra oraria: mostrata ma "bloccata" (attenuata e non toccabile).
Widget _lockedWrap(bool locked, Widget child) => locked
    ? Opacity(opacity: 0.45, child: IgnorePointer(child: child))
    : child;


/// Bonus costanza di oggi, ben visibile: e' il rinforzo della costanza.
/// Mostra il bonus attivo e, se la ruggine ne mette in pausa una parte,
/// quanto e quale task curare per sbloccarlo.
/// Icona quadrata arrotondata, stile unico per tutte le card.
Widget _cardIcon(BuildContext context, AppData data, Task task, {Color? fg}) {
  final colors = difficultyColors(context, data.difficultyOf(task));
  return Container(
    width: 38,
    height: 38,
    alignment: Alignment.center,
    decoration:
        BoxDecoration(color: colors.bg, borderRadius: BorderRadius.circular(12)),
    child: Icon(taskIcon(task.iconKey), size: 19, color: fg ?? colors.fg),
  );
}

/// Riga identita': nome prominente + livello, se ne ha uno (+ eventuale valore/target).
Widget _nameRow(BuildContext context, Task task, {String? trailing, bool dim = false}) {
  final c = context.c;
  return Row(children: [
    Flexible(
      child: Text(task.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: WayFonts.ui(
              size: 14,
              weight: FontWeight.w800,
              color: dim ? c.inkSoft : c.ink,
              height: 1.2)),
    ),
    const SizedBox(width: 7),
    RustDot(task: task),
    if (task.shownLevel case final level?) ...[
      const SizedBox(width: 7),
      Text('LV$level', style: WayFonts.mono(size: 10, color: c.inkFaint)),
    ],
    if (trailing != null) ...[
      const SizedBox(width: 7),
      Text(trailing, style: WayFonts.mono(size: 10, color: c.inkFaint)),
    ],
  ]);
}

/// Riga progressione: streak + barra-regalo verso l'upgrade + quanto manca + regalo.
void _toggleExpanded(WidgetRef ref, String id) {
  final n = ref.read(expandedCardsProvider.notifier);
  final s = {...n.state};
  if (!s.remove(id)) s.add(id);
  n.state = s;
}

/// Barra di completamento (progresso verso il target) per i number.
/// Il riempimento si anima fino al nuovo valore.
class _CompletionBar extends StatelessWidget {
  const _CompletionBar({required this.fraction, required this.color});
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final f = fraction.clamp(0.0, 1.0);
    final noAnim = MediaQuery.of(context).disableAnimations;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth;
          return Stack(children: [
            Positioned.fill(
                child: ColoredBox(color: c.inkFaint.withValues(alpha: 0.18))),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: f),
                duration:
                    noAnim ? Duration.zero : const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                builder: (ctx, val, _) =>
                    SizedBox(width: w * val, child: ColoredBox(color: color)),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}

/// Riga COMPRESSA (breve termine): streak + barra di completamento per i
/// number; per le altre solo lo streak.
Widget _compressedLine(
    BuildContext context, AppData data, Task task, DateTime day) {
  final c = context.c;
  final streak = data.derivedStreak(task);
  final measure = task.kind == TaskKind.measure;
  return Row(children: [
    Icon(Icons.local_fire_department,
        size: 12, color: streak > 0 ? c.accent : c.inkFaint),
    const SizedBox(width: 3),
    Text('$streak', style: WayFonts.mono(size: 10.5, color: c.inkSoft)),
    const SizedBox(width: 9),
    if (measure)
      Expanded(
        child: _CompletionBar(
            fraction: data.percentOf(task, day) / 100, color: c.accent),
      )
    else
      const Spacer(),
  ]);
}

Widget? _upgradeLine(BuildContext context, AppData data, Task task) {
  final c = context.c;
  final upgradeable =
      task.kind != TaskKind.abstinence &&
      !task.archived &&
      !data.upgradesFinished(task);
  if (!upgradeable || data.upgradeReady(task)) return null;
  final rem = data.upgradeRemaining(task);
  final early = data.earlyUpgradeAvailable(task);
  // Fuori orario il "Sali prima" sta gia' nella riga sotto i controlli.
  final chip = early && data.inWindowNow(task);
  final prog = data.earlyUpgradeProgress(task);
  final base = data.upgradeThreshold(task);
  final f = base <= 0 ? 0.0 : ((base - rem) / base).clamp(0.0, 1.0);
  // Barra verso il prossimo livello, con le riuscite che mancano.
  final bar = Row(children: [
    Expanded(
      child: Semantics(
        label: context.s.upgradeIn(task.level + 1, rem),
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: f,
            minHeight: 6,
            backgroundColor: c.inkFaint.withValues(alpha: 0.18),
            valueColor: AlwaysStoppedAnimation(c.accent),
          ),
        ),
      ),
    ),
    const SizedBox(width: 8),
    Text('\u2191$rem',
        style:
            WayFonts.mono(size: 10, weight: FontWeight.w700, color: c.accent)),
  ]);
  // Il "Sali prima" sotto la barra, a destra: non la schiaccia.
  final barRow = !chip
      ? bar
      : Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          bar,
          _EarlyUpgradeChip(task: task),
        ]);
  // Una compagna in cattiva salute tiene fermo il prossimo level up.
  final blockers = data.upgradeBlockedBy(task);
  if (blockers.isNotEmpty) {
    final w = blockers.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      barRow,
      const SizedBox(height: 5),
      Text(
          context.s.upgradeWaitsFor(
              w.name, (data.taskHealth(w) * 100).round()),
          style: WayFonts.mono(size: 10, color: c.hard)),
    ]);
  }
  // Verso il level up anticipato: i giorni di fila che lo sbloccano, con il
  // margine richiesto. Mostrato solo se anticipare ha senso (soglia lunga).
  final showEarly = !early && prog.days > 0 && base > prog.need;
  if (!showEarly) return barRow;
  // Pallini + conteggio; la regola completa sta dietro la (i), non in riga.
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    bar,
    const SizedBox(height: 4),
    GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showEarlyInfo(context, prog.need, prog.margin),
      child: Semantics(
        button: true,
        label: context.s.earlyShort(prog.days, prog.need),
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Icon(Icons.bolt_rounded, size: 12, color: c.easy),
            const SizedBox(width: 3),
            for (var i = 0; i < prog.need; i++)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < prog.days ? c.easy : Colors.transparent,
                  border: Border.all(
                      color: i < prog.days
                          ? c.easy
                          : c.inkFaint.withValues(alpha: 0.5)),
                ),
              ),
            const SizedBox(width: 4),
            Flexible(
              child: Text('${prog.days}/${prog.need}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WayFonts.mono(size: 9.5, color: c.inkSoft)),
            ),
            const SizedBox(width: 4),
            Icon(Icons.info_outline_rounded, size: 13, color: c.inkFaint),
          ]),
        ),
      ),
    ),
  ]);
}

/// La regola del level up anticipato, spiegata a righe con un'icona per
/// condizione invece che come formula in una riga sola.
void _showEarlyInfo(BuildContext context, int need, EarlyMargin margin) {
  showAppSheet<void>(context, builder: (ctx) {
    final c = context.c;
    final s = context.s;
    Widget row(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: c.easyTint, shape: BoxShape.circle),
              child: Icon(icon, size: 16, color: c.easy),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Text(text,
                    style: WayFonts.ui(size: 13.5, color: c.ink))),
          ]),
        );
    final marginRow = switch (margin) {
      EarlyMargin.none => null,
      EarlyMargin.overTarget => row(Icons.trending_up_rounded, s.reasonOverTarget),
      EarlyMargin.window => row(Icons.schedule_rounded, s.reasonWindow),
      EarlyMargin.overOrWindow => row(Icons.trending_up_rounded, s.reasonEither),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(s.unlockEyebrowEarly),
        const SizedBox(height: 14),
        row(Icons.favorite_rounded, s.reasonHealthDays(need)),
        if (marginRow != null) marginRow,
        const SizedBox(height: 2),
        Text(s.earlyInfoFoot,
            style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
        const SizedBox(height: 8),
      ],
    );
  });
}

/// "Sali prima": il level up anticipato e' sbloccato. Pillola piena che
/// respira piano, cosi' non passa inosservata. Apre l'editor di upgrade.
class _EarlyUpgradeChip extends StatefulWidget {
  const _EarlyUpgradeChip({required this.task});
  final Task task;

  @override
  State<_EarlyUpgradeChip> createState() => _EarlyUpgradeChipState();
}

class _EarlyUpgradeChipState extends State<_EarlyUpgradeChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final task = widget.task;
    void open() => openLevelUp(context, task);
    return Semantics(
      button: true,
      label: context.s.levelUpNowFor(task.name),
      hint: context.s.earlyUnlockedLine,
      excludeSemantics: true,
      onTap: open,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        // Pillola piccola, area di tocco da 48 (minimo consigliato).
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Center(
            widthFactor: 1,
            child: AnimatedBuilder(
              animation: _breath,
              builder: (_, child) => Container(
                padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
                decoration: BoxDecoration(
                  color: c.easy,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: c.easy.withValues(alpha: 0.15 + 0.3 * _breath.value),
                      blurRadius: 6 + 8 * _breath.value,
                    ),
                  ],
                ),
                child: child,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.bolt_rounded, size: 12, color: c.surface),
                const SizedBox(width: 3),
                Text(context.s.levelUpEarly,
                    style: WayFonts.mono(
                        size: 10, weight: FontWeight.w700, color: c.surface)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ordine di raggruppamento delle card per tipo in Home.
int _kindOrder(TaskKind k) => switch (k) {
      TaskKind.complete => 0,
      TaskKind.measure => 1,
      TaskKind.maintenance => 2,
      TaskKind.abstinence => 3,
    };

/// Minuti rimasti in forma compatta: "21m", "1h 05m".
String fmtLeft(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m.toString().padLeft(2, '0')}m';
}
