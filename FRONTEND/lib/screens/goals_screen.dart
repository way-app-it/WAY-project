import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../data/packs.dart';
import '../fx/fx_controller.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/goal_engine.dart';
import '../models/goals.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../models/share_moment.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/day_chart.dart';
import '../widgets/trend_parts.dart';
import '../data/glyphs.dart' show taskIcon;
import 'share_screen.dart';
import 'task_wizard.dart';

// Sezione Obiettivi v2: obiettivi liberi (nome, partenza, arrivo, unita'),
// pagina dell'obiettivo con tracker, energia delle task, seed consigliate e
// commento; task Tracking della domenica. Testi it/en: le altre lingue
// ricadono sull'inglese.

String tr(BuildContext context, String it, String en) =>
    context.s.lang == AppLang.it ? it : en;

bool _it(BuildContext context) => context.s.lang == AppLang.it;

/// Numero leggibile: al massimo due decimali, senza zeri inutili.
String goalNum(double v) {
  var s = v.toStringAsFixed(2);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

String goalVal(BuildContext context, Goal g, double v) {
  final sym = g.symbol(_it(context));
  return sym.isEmpty ? goalNum(v) : '${goalNum(v)} $sym';
}

const _monthsIt = [
  'gennaio',
  'febbraio',
  'marzo',
  'aprile',
  'maggio',
  'giugno',
  'luglio',
  'agosto',
  'settembre',
  'ottobre',
  'novembre',
  'dicembre'
];
const _monthsEn = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December'
];

/// Data vaga: "circa meta' gennaio". Le previsioni non sono promesse.
String vagueDate(BuildContext context, DateTime d) {
  final it = _it(context);
  final m = (it ? _monthsIt : _monthsEn)[d.month - 1];
  final y = d.year != Dates.today().year ? ' ${d.year}' : '';
  final part = d.day <= 10
      ? (it ? 'inizio' : 'early')
      : d.day <= 20
          ? (it ? 'metà' : 'mid')
          : (it ? 'fine' : 'late');
  return it ? 'circa $part $m$y' : '$part $m$y';
}

String _shortDate(BuildContext context, DateTime d) {
  final m = (_it(context) ? _monthsIt : _monthsEn)[d.month - 1];
  return '${d.day} ${m.substring(0, 3)}';
}

// ------------------------------------------------------------ identita' visiva

Color unitColor(GoalUnit u) => switch (u) {
      GoalUnit.kg => const Color(0xFF2EC4B6),
      GoalUnit.cfu => const Color(0xFF7B83FF),
      GoalUnit.sprint => const Color(0xFFFF7A45),
      GoalUnit.duration => const Color(0xFFFFB020),
      GoalUnit.distance => const Color(0xFFFF5C7A),
      GoalUnit.reps => const Color(0xFFE85D75),
      GoalUnit.perWeek => const Color(0xFF4CC26B),
      GoalUnit.eur => const Color(0xFFE5B73B),
      GoalUnit.abstinence => const Color(0xFFA77BFF),
      GoalUnit.custom => const Color(0xFF5AA9E6),
    };

IconData unitIcon(GoalUnit u) => switch (u) {
      GoalUnit.kg => Icons.monitor_weight_outlined,
      GoalUnit.cfu => Icons.school_outlined,
      GoalUnit.sprint => Icons.bolt_rounded,
      GoalUnit.duration => Icons.timer_outlined,
      GoalUnit.distance => Icons.directions_run_rounded,
      GoalUnit.reps => Icons.fitness_center_rounded,
      GoalUnit.perWeek => Icons.event_repeat_rounded,
      GoalUnit.eur => Icons.savings_outlined,
      GoalUnit.abstinence => Icons.spa_outlined,
      GoalUnit.custom => Icons.flag_outlined,
    };

String unitName(BuildContext context, GoalUnit u) {
  final s = unitSpecs[u]!;
  return _it(context) ? s.nameIt : s.nameEn;
}

/// Pack consigliati per categoria (le astinenze restano seed del wizard task).
List<HabitPack> recommendedPacks(GoalCategory c) {
  final ids = switch (c) {
    GoalCategory.body => ['training', 'morning'],
    GoalCategory.study => ['focus', 'circadian'],
    GoalCategory.sport => ['training', 'circadian'],
    GoalCategory.money => ['focus'],
    GoalCategory.quit => <String>[],
    GoalCategory.habit => ['starter', 'morning'],
  };
  return [
    for (final id in ids)
      if (habitPackById(id) case final p?) p
  ];
}

/// Badge, sfondo sfumato nel colore dell'unita'.
BoxDecoration _glow(BuildContext context, Color col, {double radius = 22}) {
  final c = context.c;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.alphaBlend(col.withValues(alpha: 0.30), c.surface),
        Color.alphaBlend(col.withValues(alpha: 0.08), c.surface),
      ],
    ),
    border: Border.all(color: col.withValues(alpha: 0.35)),
  );
}

// ---------------------------------------------------------------- festa

/// Festeggia una rilevazione: progresso (piccola), milestone, traguardo.
void celebrateReading(BuildContext context, WidgetRef ref, Goal g,
    ({bool progress, bool milestone, bool reached}) r) {
  final fx = ref.read(fxProvider);
  final size = MediaQuery.sizeOf(context);
  final center = Offset(size.width / 2, size.height * 0.42);
  final v = ref.read(appProvider).goalValue(g);
  if (r.reached) {
    fx.burst(FxBurst(origin: center, count: 46, power: 480, spread: 2.8));
    Future.delayed(const Duration(milliseconds: 350), () {
      fx.burst(FxBurst(origin: center, count: 28, power: 400, spread: 3.0));
    });
    fx.showCard(
        FxCard(
          kind: FxCardKind.day,
          eyebrow: tr(context, 'Obiettivo raggiunto', 'Goal reached'),
          title: g.name,
          bigValue: goalNum(v),
          bigSuffix: g.symbol(_it(context)),
          stats: [
            tr(context, 'Archivialo o estendilo', 'Archive it or extend it')
          ],
        ),
        hold: const Duration(milliseconds: 2600));
  } else if (r.milestone) {
    fx.burst(FxBurst(origin: center, count: 30, power: 420, spread: 2.5));
    fx.showCard(FxCard(
      kind: FxCardKind.day,
      eyebrow: tr(context, 'Tappa raggiunta', 'Milestone reached'),
      title: g.name,
      bigValue: goalNum(v),
      bigSuffix: g.symbol(_it(context)),
    ));
  } else if (r.progress) {
    fx.burst(FxBurst(origin: center, count: 12, power: 280, spread: 2.0));
    fx.notify(FxNotification(
      title: tr(context, 'Un passo avanti', 'One step forward'),
      sub: '${g.name} · ${goalVal(context, g, v)}',
    ));
  } else {
    showToast(context, tr(context, 'Rilevazione salvata', 'Reading saved'));
  }
}

// ---------------------------------------------------------------- tab

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final active = data.activeGoals;
    final choosing = data.goalsAwaitingChoice;
    final reached = data.reachedGoals;
    final today = Dates.today();
    final weekend = today.weekday >= DateTime.saturday;
    final toTrack = data.goalsToTrack;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(
          eyebrow: tr(context, 'Dove vuoi arrivare', 'Where you are heading'),
          title: tr(context, 'Obiettivi', 'Goals'),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
            children: [
              if (active.isNotEmpty &&
                  (weekend || data.trackingDueOn(today))) ...[
                TrackingCard(compact: false, pending: toTrack.length),
                const SizedBox(height: 12),
              ],
              for (final g in choosing) ...[
                GoalChoiceCard(goal: g),
                const SizedBox(height: 12),
              ],
              if (active.isEmpty && choosing.isEmpty) const _EmptyGoals(),
              for (final g in active) ...[
                GoalCard(goal: g),
                const SizedBox(height: 12),
              ],
              DashedActionButton(
                label: tr(context, 'Nuovo obiettivo', 'New goal'),
                icon: Icons.flag_outlined,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    settings: const RouteSettings(name: 'goal_wizard'),
                    builder: (_) => const GoalWizardScreen())),
              ),
              if (reached.isNotEmpty) ...[
                const SizedBox(height: 22),
                SectionLabel(tr(context, 'Collezione', 'Collection')),
                _Collection(goals: reached),
              ],
              const SizedBox(height: 22),
              const BadgesSection(),
              const SizedBox(height: 8),
              Text(
                tr(
                    context,
                    'Se non apri l’app per 3 giorni, si congela tutto.',
                    'If you don’t open the app for 3 days, everything freezes.'),
                style: WayFonts.ui(size: 11.5, color: c.inkFaint),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyGoals extends StatelessWidget {
  const _EmptyGoals();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: _glow(context, c.accent),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          for (final u in [
            GoalUnit.kg,
            GoalUnit.cfu,
            GoalUnit.distance,
            GoalUnit.eur,
            GoalUnit.abstinence
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: CircleAvatar(
                radius: 17,
                backgroundColor: unitColor(u).withValues(alpha: 0.22),
                child: Icon(unitIcon(u), size: 18, color: unitColor(u)),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        Text(
            tr(context, 'Dai una direzione alle tue task',
                'Give your tasks a direction'),
            style: WayFonts.display(size: 19, color: c.ink)),
        const SizedBox(height: 6),
        Text(
            tr(
                context,
                'Un obiettivo è un numero da raggiungere: 75 kg, 60 CFU, 10 km. Collega le task che ti ci portano.',
                'A goal is a number to reach: 75 kg, 60 credits, 10 km. Link the tasks that get you there.'),
            style: WayFonts.ui(size: 13, color: c.inkSoft)),
      ]),
    );
  }
}

/// Anello di avanzamento con l'icona dell'unita' al centro.
class GoalRing extends StatelessWidget {
  const GoalRing(
      {super.key, required this.goal, required this.progress, this.size = 64});
  final Goal goal;
  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final col = unitColor(goal.unit);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, p, __) => CustomPaint(
          painter: _RingPainter(p, col, context.c.surface3),
          child: Center(
            child: Icon(unitIcon(goal.unit), size: size * 0.36, color: col),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.p, this.color, this.track);
  final double p;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.09;
    final r = Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = track;
    canvas.drawArc(r, 0, math.pi * 2, false, base);
    if (p <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [color.withValues(alpha: 0.55), color],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(r);
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * p, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.p != p || o.color != color;
}

class GoalCard extends ConsumerWidget {
  const GoalCard({super.key, required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = goal;
    final col = unitColor(g.unit);
    final v = data.goalValue(g);
    final p = data.goalProgress(g);
    final next = data.goalNextStep(g);
    final String status;
    if (g.collecting) {
      final left = data.goalCollectingDaysLeft(g);
      status = left > 0
          ? tr(context, 'Sto imparando il tuo ritmo · ancora $left giorni',
              'Learning your pace · $left more days')
          : tr(
              context,
              'Sto imparando il tuo ritmo · servono altre rilevazioni',
              'Learning your pace · a few more readings needed');
    } else if (next != null) {
      status = tr(
          context,
          'Prossima tappa ${goalVal(context, g, next.value)} · ${vagueDate(context, data.goalStepDate(g, next))}',
          'Next milestone ${goalVal(context, g, next.value)} · ${vagueDate(context, data.goalStepDate(g, next))}');
    } else {
      status = '';
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
                settings: const RouteSettings(name: 'goal'),
                builder: (_) => GoalPage(goalId: g.id))),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          decoration: _glow(context, col),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: WayFonts.ui(
                              size: 15.5,
                              weight: FontWeight.w700,
                              color: c.ink)),
                      if (g.level > 1) ...[
                        const SizedBox(height: 4),
                        GoalLevelTag(goal: g),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                          crossAxisAlignment: WrapCrossAlignment.end,
                          spacing: 6,
                          children: [
                            Text(goalNum(v),
                                style:
                                    WayFonts.display(size: 30, color: c.ink)),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Text(
                                  '${g.symbol(_it(context))} → ${goalNum(g.target)}',
                                  style: WayFonts.mono(
                                      size: 12, color: c.inkSoft)),
                            ),
                          ]),
                    ]),
              ),
              const SizedBox(width: 10),
              GoalRing(goal: g, progress: p),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: p,
                minHeight: 5,
                backgroundColor: c.surface3,
                color: col,
              ),
            ),
            if (data.goalHabits(g).isNotEmpty) ...[
              const SizedBox(height: 10),
              GoalPointsLine(goal: g),
            ],
            if (status.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(status, style: WayFonts.ui(size: 12, color: c.inkSoft)),
            ],
          ]),
        ),
      ),
    );
  }
}

/// "128 punti dedicati finora": il totale di tutte le abitudini collegate.
class GoalPointsLine extends ConsumerWidget {
  const GoalPointsLine({super.key, required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final n = ref.watch(appProvider).goalPoints(goal).round();
    return Row(children: [
      Icon(Icons.bolt_rounded, size: 17, color: unitColor(goal.unit)),
      const SizedBox(width: 4),
      Expanded(
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: '$n ',
                style: WayFonts.ui(
                    size: 14, weight: FontWeight.w700, color: c.ink)),
            TextSpan(
                text: goal.active
                    ? tr(context, n == 1 ? 'punto dedicato finora' : 'punti dedicati finora',
                        n == 1 ? 'point put in so far' : 'points put in so far')
                    : tr(context, n == 1 ? 'punto dedicato' : 'punti dedicati',
                        n == 1 ? 'point put in' : 'points put in'),
                style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
          ]),
        ),
      ),
    ]);
  }
}

class _Collection extends ConsumerWidget {
  const _Collection({required this.goals});
  final List<Goal> goals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    return SizedBox(
      height: 128,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: goals.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final g = goals[i];
          final col = unitColor(g.unit);
          return GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                settings: const RouteSettings(name: 'goal'),
                builder: (_) => GoalPage(goalId: g.id))),
            child: Container(
              width: 116,
              padding: const EdgeInsets.all(12),
              decoration: _glow(context, col, radius: 18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.emoji_events_rounded, color: col, size: 26),
                      if (data.goalHabits(g).isNotEmpty)
                        Expanded(
                          child: Text('${data.goalPoints(g).round()} pt',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style:
                                  WayFonts.mono(size: 11, color: c.inkSoft)),
                        ),
                    ]),
                    const Spacer(),
                    Text(g.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                            size: 12.5, weight: FontWeight.w700, color: c.ink)),
                    const SizedBox(height: 2),
                    Text(goalVal(context, g, g.target),
                        style: WayFonts.mono(size: 11, color: c.inkSoft)),
                    if (g.masteryStars > 0)
                      Text('★' * math.min(g.masteryStars, 5),
                          style: WayFonts.ui(size: 11, color: col)),
                  ]),
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------ archivia o estendi

/// Livello e stelle di maestria di un obiettivo esteso.
class GoalLevelTag extends StatelessWidget {
  const GoalLevelTag({super.key, required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final col = unitColor(goal.unit);
    final stars = goal.masteryStars;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(tr(context, 'Livello ${goal.level}', 'Level ${goal.level}'),
          style: WayFonts.label(color: col)),
      if (stars > 0) ...[
        const SizedBox(width: 6),
        Icon(Icons.star_rounded, size: 14, color: col),
        Text('$stars', style: WayFonts.mono(size: 11.5, color: col)),
      ],
      if (goal.mastery && goal.active) ...[
        const SizedBox(width: 6),
        Icon(Icons.star_outline_rounded, size: 14, color: c.inkFaint),
      ],
    ]);
  }
}

/// Obiettivo al traguardo: archiviarlo nella collezione o estenderlo con un
/// nuovo traguardo e nuove tappe.
class GoalChoiceCard extends ConsumerWidget {
  const GoalChoiceCard({super.key, required this.goal, this.onPage = false});
  final Goal goal;

  /// Dentro la pagina dell'obiettivo: niente link alla pagina.
  final bool onPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final g = goal;
    final col = unitColor(g.unit);
    // Chiuso da una rilevazione a mano: da qui si puo' correggere.
    final data = ref.watch(appProvider);
    final wrong =
        data.goalSourceTask(g) == null ? data.goalLastReading(g) : null;
    final share = data.shareGoal(context.s, g);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onPage
            ? null
            : () => Navigator.of(context).push(MaterialPageRoute<void>(
                settings: const RouteSettings(name: 'goal'),
                builder: (_) => GoalPage(goalId: g.id))),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          decoration: _glow(context, col),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(Icons.emoji_events_rounded, color: col, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          tr(context, 'Traguardo raggiunto', 'Target reached')
                              .toUpperCase(),
                          style: WayFonts.label(color: col)),
                      const SizedBox(height: 2),
                      Text(
                          onPage
                              ? tr(context, 'E adesso?', 'What now?')
                              : '${g.name} · ${goalVal(context, g, g.target)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: WayFonts.ui(
                              size: 15, weight: FontWeight.w700, color: c.ink)),
                    ]),
              ),
              if (share != null) ShareIconButton(moment: share, color: col),
            ]),
            const SizedBox(height: 8),
            Text(
                tr(
                    context,
                    'Archivialo, oppure estendilo con un nuovo traguardo.',
                    'Archive it, or extend it with a new target.'),
                style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
            if (!onPage && data.goalHabits(g).isNotEmpty) ...[
              const SizedBox(height: 8),
              GoalPointsLine(goal: g),
            ],
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.ink,
                    side: BorderSide(color: col.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.inventory_2_outlined, size: 18),
                  label: Text(tr(context, 'Archivia', 'Archive')),
                  onPressed: () {
                    ref.read(appProvider.notifier).archiveGoal(g.id);
                    showToast(
                        context,
                        tr(context, 'Nella tua collezione',
                            'Added to your collection'));
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PrimaryButton(
                  label: tr(context, 'Estendi', 'Extend'),
                  icon: Icons.trending_up_rounded,
                  color: col,
                  onPressed: () => showExtendGoalSheet(context, ref, g),
                ),
              ),
            ]),
            if (wrong != null)
              TextButton(
                onPressed: () => editGoalReading(context, ref, g, wrong),
                child: Text(
                    tr(
                        context,
                        'Hai scritto ${goalVal(context, g, wrong.value)} per sbaglio? Correggi',
                        'Typed ${goalVal(context, g, wrong.value)} by mistake? Fix it'),
                    textAlign: TextAlign.center,
                    style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Scelta del nuovo traguardo. L'app suggerisce un traguardo che chiede lo
/// stesso sforzo del tratto concluso (o di piu', se e' stato facile):
/// tenerlo, o sceglierne uno piu' ambizioso, rende il tratto un livello di
/// maestria che al traguardo vale una stella.
Future<void> showExtendGoalSheet(BuildContext context, WidgetRef ref, Goal g) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.c.surface,
    isScrollControlled: true,
    builder: (_) => _ExtendSheet(goal: g),
  );
}

class _ExtendSheet extends ConsumerStatefulWidget {
  const _ExtendSheet({required this.goal});
  final Goal goal;

  @override
  ConsumerState<_ExtendSheet> createState() => _ExtendSheetState();
}

class _ExtendSheetState extends ConsumerState<_ExtendSheet> {
  late final TextEditingController _ctl;
  double? _suggested;

  @override
  void initState() {
    super.initState();
    _suggested = ref.read(appProvider).goalExtensionSuggestion(widget.goal);
    _ctl = TextEditingController(
        text: _suggested == null ? '' : goalNum(_suggested!));
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  double? get _value => double.tryParse(_ctl.text.replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = data.goalById(widget.goal.id) ?? widget.goal;
    final col = unitColor(g.unit);
    final base = data.goalExtensionBase(g);
    final v = _value;
    final dir = g.descending ? -1 : 1;
    final valid = v != null && (v - base) * dir > 0;
    final mastery = valid && isMasteryTarget(g, v, _suggested);
    final String? problem = v == null
        ? tr(context, 'Scrivi il nuovo traguardo', 'Enter the new target')
        : !valid
            ? (g.descending
                ? tr(context, 'Deve essere sotto ${goalVal(context, g, base)}',
                    'Must be below ${goalVal(context, g, base)}')
                : tr(context, 'Deve essere oltre ${goalVal(context, g, base)}',
                    'Must be above ${goalVal(context, g, base)}'))
            : null;
    final suggested = _suggested;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr(context, 'Estendi “${g.name}”', 'Extend “${g.name}”'),
                  style: WayFonts.display(size: 19, color: c.ink)),
              const SizedBox(height: 6),
              Text(
                  tr(
                      context,
                      'Riparti da ${goalVal(context, g, base)} con le stesse task.',
                      'Start again from ${goalVal(context, g, base)} with the same tasks.'),
                  style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
              const SizedBox(height: 14),
              TextField(
                controller: _ctl,
                autofocus: suggested == null,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
                ],
                decoration: fieldDecoration(
                        context, tr(context, 'Nuovo traguardo', 'New target'))
                    .copyWith(suffixText: g.symbol(_it(context))),
                onChanged: (_) => setState(() {}),
              ),
              if (suggested != null) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 8, children: [
                  ActionChip(
                    avatar:
                        Icon(Icons.auto_awesome_rounded, size: 16, color: col),
                    label: Text(tr(
                        context,
                        'Suggerito: ${goalVal(context, g, suggested)}',
                        'Suggested: ${goalVal(context, g, suggested)}')),
                    onPressed: () =>
                        setState(() => _ctl.text = goalNum(suggested)),
                  ),
                ]),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: _glow(context, mastery ? col : c.line, radius: 14),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                          mastery
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: mastery ? col : c.inkFaint,
                          size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                            suggested == null
                                ? tr(
                                    context,
                                    'Scegli il traguardo, alle tappe pensa WAY.',
                                    'Pick the target, WAY sets the milestones.')
                                : mastery
                                    ? tr(
                                        context,
                                        'Livello di maestria: al traguardo guadagni una stella.',
                                        'Mastery level: reach it to earn a star.')
                                    : tr(
                                        context,
                                        'Più facile del suggerito: niente stella al traguardo.',
                                        'Easier than suggested: no star at the target.'),
                            style: WayFonts.ui(size: 12.5, color: c.ink)),
                      ),
                    ]),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: problem ?? tr(context, 'Estendi', 'Extend'),
                icon: problem == null ? Icons.trending_up_rounded : null,
                color: problem == null ? col : null,
                onPressed: problem == null
                    ? () {
                        final ok =
                            ref.read(appProvider.notifier).extendGoal(g.id, v!);
                        if (ok) {
                          showToast(
                              context,
                              tr(context, 'Nuovo traguardo, nuove tappe',
                                  'New target, new milestones'));
                        }
                        Navigator.of(context).pop();
                      }
                    : null,
              ),
            ]),
      ),
    );
  }
}

// ------------------------------------------------------- task Tracking

/// La task Tracking (domenica): in Home e nel tab Obiettivi.
class TrackingCard extends ConsumerWidget {
  const TrackingCard({super.key, required this.pending, this.compact = true});
  final int pending;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final today = Dates.today();
    final sunday = today.weekday == DateTime.sunday;
    final done = data.trackingDoneOn(today);
    final String sub;
    if (done) {
      sub = tr(context, 'Fatto · +$trackingShareLabel nel punteggio di oggi',
          'Done · +$trackingShareLabel on today’s score');
    } else if (pending == 0) {
      sub = tr(
          context,
          'Tutto aggiornato questa settimana',
          'All up to date this week');
    } else if (sunday) {
      sub = tr(
          context,
          '$pending da aggiornare · vale +$trackingShareLabel nel punteggio di oggi',
          '$pending to update · worth +$trackingShareLabel on today’s score');
    } else {
      sub = tr(
          context,
          '$pending da aggiornare · domenica vale +$trackingShareLabel nel punteggio',
          '$pending to update · worth +$trackingShareLabel on Sunday’s score');
    }
    final col = c.accent;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
                settings: const RouteSettings(name: 'tracker'),
                builder: (_) => const TrackerScreen())),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: _glow(context, col, radius: 18),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: done ? col : col.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(
                  done ? Icons.check_rounded : Icons.edit_calendar_rounded,
                  color: done ? c.onSolid : col,
                  size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr(context, 'Tracking', 'Tracking'),
                        style: WayFonts.ui(
                            size: 15, weight: FontWeight.w700, color: c.ink)),
                    const SizedBox(height: 2),
                    Text(sub, style: WayFonts.ui(size: 12, color: c.inkSoft)),
                  ]),
            ),
            Icon(Icons.chevron_right_rounded, color: c.inkSoft),
          ]),
        ),
      ),
    );
  }
}

/// Tracker di tutti gli obiettivi attivi, prima quelli senza rilevazioni
/// nella settimana.
class TrackerScreen extends ConsumerWidget {
  const TrackerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final m = Dates.mondayOf(Dates.today());
    final goals = [...data.activeGoals]..sort((a, b) =>
        (data.goalTrackedInWeek(a, m) ? 1 : 0)
            .compareTo(data.goalTrackedInWeek(b, m) ? 1 : 0));
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        title: Text(tr(context, 'Tracking della settimana', 'Weekly tracking'),
            style: WayFonts.display(size: 18, color: c.ink)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          Text(
              tr(
                  context,
                  'Una rilevazione a settimana basta. Se non è cambiato niente, dillo: conta anche quello. Di domenica il tracking completo vale +$trackingShareLabel nel punteggio del giorno.',
                  'One reading a week is enough. If nothing changed, say so: that counts too. On Sunday a complete tracking is worth +$trackingShareLabel on the day’s score.'),
              style: WayFonts.ui(size: 13, color: c.inkSoft)),
          const SizedBox(height: 16),
          if (goals.isEmpty)
            EmptyStateBox(
              icon: Icons.flag_outlined,
              title: tr(context, 'Nessun obiettivo attivo', 'No active goals'),
              body: tr(context, 'Crea un obiettivo dal tab Obiettivi.',
                  'Create a goal from the Goals tab.'),
            ),
          for (final g in goals) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: _glow(context, unitColor(g.unit), radius: 18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(unitIcon(g.unit),
                          color: unitColor(g.unit), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(g.name,
                            style: WayFonts.ui(
                                size: 14.5,
                                weight: FontWeight.w700,
                                color: c.ink)),
                      ),
                      if (data.goalTrackedInWeek(g, m))
                        Icon(Icons.check_circle_rounded,
                            color: c.easy, size: 20),
                    ]),
                    const SizedBox(height: 10),
                    GoalTrackerInput(goal: g),
                  ]),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// Campo del tracker: nuovo valore, "nessun cambiamento", o conferma del
/// valore automatico se c'e' una task trascinata nel tracker.
class GoalTrackerInput extends ConsumerStatefulWidget {
  const GoalTrackerInput({super.key, required this.goal});
  final Goal goal;

  @override
  ConsumerState<GoalTrackerInput> createState() => _GoalTrackerInputState();
}

class _GoalTrackerInputState extends ConsumerState<GoalTrackerInput> {
  final _ctl = TextEditingController();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _save(double v, {bool confirmed = false}) {
    final n = ref.read(appProvider.notifier);
    final wasDone = ref.read(appProvider).trackingDoneOn(Dates.today());
    final r = n.addGoalReading(widget.goal.id, v, confirmed: confirmed);
    _ctl.clear();
    FocusScope.of(context).unfocus();
    celebrateReading(context, ref, widget.goal, r);
    final nowDone = ref.read(appProvider).trackingDoneOn(Dates.today());
    if (!wasDone && nowDone && !r.milestone && !r.reached) {
      ref.read(fxProvider).notify(FxNotification(
            title: tr(context, 'Tracking completato', 'Tracking complete'),
            sub: tr(
                context,
                '+$trackingShareLabel nel punteggio di oggi',
                '+$trackingShareLabel on today’s score'),
            hype: true,
          ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = data.goalById(widget.goal.id) ?? widget.goal;
    final col = unitColor(g.unit);
    final auto = data.goalAutoValue(g);
    // Le varianti contano insieme: si nomina la principale.
    final srcTask = data.goalSourceTask(g);
    final src =
        srcTask == null ? null : data.taskById(data.variantRootId(srcTask));
    final last = data.goalLastReading(g);
    final current = data.goalValue(g);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (src != null) ...[
        Text(
            auto == null
                ? tr(context, 'Da “${src.name}”: ancora nessun dato',
                    'From “${src.name}”: no data yet')
                : tr(context, 'Da “${src.name}”: ${goalVal(context, g, auto)}',
                    'From “${src.name}”: ${goalVal(context, g, auto)}'),
            style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
        const SizedBox(height: 8),
        if (auto != null)
          PrimaryButton(
            label: tr(context, 'Conferma ${goalVal(context, g, auto)}',
                'Confirm ${goalVal(context, g, auto)}'),
            icon: Icons.check_rounded,
            color: col,
            onPressed: () => _save(auto, confirmed: true),
          ),
      ] else ...[
        Row(children: [
          Expanded(
            child: TextField(
              controller: _ctl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
              ],
              decoration: fieldDecoration(
                      context, tr(context, 'Valore di oggi', 'Today’s value'))
                  .copyWith(suffixText: g.symbol(_it(context))),
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 48,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: col,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _submit,
              child: Text(tr(context, 'Salva', 'Save')),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _save(current, confirmed: true),
            icon:
                Icon(Icons.horizontal_rule_rounded, size: 18, color: c.inkSoft),
            label: Text(
                tr(
                    context,
                    'Nessun cambiamento (${goalVal(context, g, current)})',
                    'No change (${goalVal(context, g, current)})'),
                style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
          ),
        ),
      ],
      if (last != null)
        Text(
            tr(
                context,
                'Ultima rilevazione: ${goalVal(context, g, last.value)} il ${_shortDate(context, Dates.parse(last.day))}',
                'Last reading: ${goalVal(context, g, last.value)} on ${_shortDate(context, Dates.parse(last.day))}'),
            style: WayFonts.ui(size: 11.5, color: c.inkFaint)),
    ]);
  }

  Future<void> _submit() async {
    final v = _parseReading(_ctl.text);
    if (v == null) return;
    final data = ref.read(appProvider);
    final g = data.goalById(widget.goal.id) ?? widget.goal;
    final ok =
        await _confirmReading(context, data, g, Dates.key(Dates.today()), v);
    if (ok && mounted) _save(v);
  }
}

double? _parseReading(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

/// Se [v] sembra un errore di battitura chiede conferma, altrimenti passa.
Future<bool> _confirmReading(BuildContext context, AppData data, Goal g,
    String dayKey, double v) async {
  final prev = data.goalValueBefore(g, dayKey);
  if (!readingLooksOff(g, prev, v)) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr(context, 'È giusto ${goalVal(context, g, v)}?',
          'Is ${goalVal(context, g, v)} right?')),
      content: Text(tr(context, 'Prima era ${goalVal(context, g, prev)}.',
          'It was ${goalVal(context, g, prev)} before.')),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr(context, 'Correggi', 'Fix it'))),
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr(context, 'Sì, salva', 'Yes, save'))),
      ],
    ),
  );
  return ok ?? false;
}

/// Corregge o elimina una rilevazione gia' salvata.
Future<void> editGoalReading(
    BuildContext context, WidgetRef ref, Goal g, GoalReading r) async {
  final edit = await showDialog<({double? value})>(
    context: context,
    builder: (_) => _ReadingDialog(goal: g, reading: r),
  );
  if (edit == null || !context.mounted) return;
  final v = edit.value;
  if (v != null &&
      !await _confirmReading(context, ref.read(appProvider), g, r.day, v)) {
    return;
  }
  if (!context.mounted) return;
  // Se la correzione riapre l'obiettivo la card da cui si parte sparisce: il
  // messaggio si prepara prima.
  final reopenedMsg = tr(context, 'Corretta: obiettivo riaperto',
      'Fixed: the goal is open again');
  final doneMsg = v == null
      ? tr(context, 'Rilevazione eliminata', 'Reading deleted')
      : tr(context, 'Rilevazione corretta', 'Reading fixed');
  final reopened =
      ref.read(appProvider.notifier).correctGoalReading(g.id, r.day, v);
  showToast(context, reopened ? reopenedMsg : doneMsg);
}

/// Restituisce il nuovo valore, o value null per eliminare.
class _ReadingDialog extends StatefulWidget {
  const _ReadingDialog({required this.goal, required this.reading});
  final Goal goal;
  final GoalReading reading;

  @override
  State<_ReadingDialog> createState() => _ReadingDialogState();
}

class _ReadingDialogState extends State<_ReadingDialog> {
  late final _ctl = TextEditingController(text: _initial());

  // Il campo accetta la virgola, i numeri interi restano senza decimali.
  String _initial() {
    final v = widget.reading.value;
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _save() {
    final v = _parseReading(_ctl.text);
    if (v != null) Navigator.of(context).pop((value: v));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr(
          context,
          'Rilevazione del ${_shortDate(context, Dates.parse(widget.reading.day))}',
          'Reading of ${_shortDate(context, Dates.parse(widget.reading.day))}')),
      content: TextField(
        controller: _ctl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
        ],
        decoration: InputDecoration(
            suffixText: widget.goal.symbol(_it(context))),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop((value: null)),
            child: Text(tr(context, 'Elimina', 'Delete'),
                style: TextStyle(color: context.c.hard))),
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr(context, 'Annulla', 'Cancel'))),
        TextButton(
            onPressed: _save, child: Text(tr(context, 'Salva', 'Save'))),
      ],
    );
  }
}

/// Le rilevazioni salvate, dalla piu' recente: si toccano per correggerle.
class _ReadingsPanel extends ConsumerStatefulWidget {
  const _ReadingsPanel({required this.goal});
  final Goal goal;

  @override
  ConsumerState<_ReadingsPanel> createState() => _ReadingsPanelState();
}

class _ReadingsPanelState extends ConsumerState<_ReadingsPanel> {
  static const _short = 4;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final g = widget.goal;
    final rows = g.readings.reversed.toList();
    final shown = _all ? rows : rows.take(_short).toList();
    return _Panel(
      title: tr(context, 'Rilevazioni', 'Readings'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final r in shown)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => editGoalReading(context, ref, g, r),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                Expanded(
                  child: Text(_shortDate(context, Dates.parse(r.day)),
                      style: WayFonts.ui(size: 13, color: c.inkSoft)),
                ),
                Text(goalVal(context, g, r.value),
                    style: WayFonts.mono(size: 13, color: c.ink)),
                const SizedBox(width: 10),
                Icon(Icons.edit_outlined,
                    size: 16,
                    color: c.inkFaint,
                    semanticLabel: tr(context, 'Correggi', 'Fix')),
              ]),
            ),
          ),
        if (!_all && rows.length > _short)
          TextButton(
            onPressed: () => setState(() => _all = true),
            child: Text(tr(context, 'Mostra tutte (${rows.length})',
                'Show all (${rows.length})')),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- wizard

/// Wizard a 4 campi: nome, unita', partenza, arrivo. Il resto lo ricava
/// l'app dall'unita' e dai dati.
class GoalWizardScreen extends ConsumerStatefulWidget {
  const GoalWizardScreen({super.key});

  @override
  ConsumerState<GoalWizardScreen> createState() => _GoalWizardScreenState();
}

class _GoalWizardScreenState extends ConsumerState<GoalWizardScreen> {
  final _name = TextEditingController();
  final _start = TextEditingController();
  final _target = TextEditingController();
  final _custom = TextEditingController();
  GoalUnit? _unit;

  @override
  void dispose() {
    _name.dispose();
    _start.dispose();
    _target.dispose();
    _custom.dispose();
    super.dispose();
  }

  double? _num(TextEditingController t) =>
      double.tryParse(t.text.trim().replaceAll(',', '.'));

  String? get _problem {
    if (_name.text.trim().isEmpty)
      return tr(context, 'Dai un nome all’obiettivo', 'Name your goal');
    if (_unit == null)
      return tr(context, 'Scegli l’unità di misura', 'Pick a unit');
    if (_unit == GoalUnit.custom && _custom.text.trim().isEmpty) {
      return tr(context, 'Scrivi l’unità', 'Write the unit');
    }
    final a = _num(_start), b = _num(_target);
    if (a == null || b == null)
      return tr(
          context, 'Inserisci partenza e arrivo', 'Enter start and target');
    if (a == b)
      return tr(context, 'Partenza e arrivo devono essere diversi',
          'Start and target must differ');
    return null;
  }

  void _create() {
    if (_problem != null) return;
    final id = ref.read(appProvider.notifier).createGoal(
          name: _name.text,
          unit: _unit!,
          start: _num(_start)!,
          target: _num(_target)!,
          customUnit: _unit == GoalUnit.custom ? _custom.text : '',
        );
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'goal'),
        builder: (_) => GoalPage(goalId: id, fresh: true)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final unit = _unit;
    final col = unit == null ? c.accent : unitColor(unit);
    final sym = unit == null
        ? ''
        : unit == GoalUnit.custom
            ? _custom.text.trim()
            : (_it(context)
                ? unitSpecs[unit]!.symbolIt
                : unitSpecs[unit]!.symbolEn);
    final problem = _problem;
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(t, style: WayFonts.label(color: c.inkSoft)),
        );
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        title: Text(tr(context, 'Nuovo obiettivo', 'New goal'),
            style: WayFonts.display(size: 18, color: c.ink)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.all(16),
            decoration: _glow(context, col),
            child: Row(children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: col.withValues(alpha: 0.22),
                child: Icon(unit == null ? Icons.flag_outlined : unitIcon(unit),
                    color: col),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          _name.text.trim().isEmpty
                              ? tr(context, 'Il tuo obiettivo', 'Your goal')
                              : _name.text.trim(),
                          style: WayFonts.ui(
                              size: 15, weight: FontWeight.w700, color: c.ink)),
                      const SizedBox(height: 3),
                      Text(
                          (_num(_start) != null && _num(_target) != null)
                              ? '${goalNum(_num(_start)!)} → ${goalNum(_num(_target)!)} $sym'
                              : tr(
                                  context,
                                  'da dove parti → dove vuoi arrivare',
                                  'where you start → where you want to be'),
                          style: WayFonts.mono(size: 12, color: c.inkSoft)),
                    ]),
              ),
            ]),
          ),
          label(tr(context, 'NOME', 'NAME')),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: fieldDecoration(
                context,
                tr(context, 'Es. Passare 6 esami, Pesare 75 kg',
                    'E.g. Pass 6 exams, Weigh 75 kg')),
            onChanged: (_) => setState(() {}),
          ),
          label(tr(context, 'UNITÀ DI MISURA', 'UNIT')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final u in GoalUnit.values)
              ChoiceChip(
                selected: _unit == u,
                showCheckmark: false,
                avatar: Icon(unitIcon(u), size: 17, color: unitColor(u)),
                label: Text(unitName(context, u)),
                labelStyle: WayFonts.ui(size: 12.5, color: c.ink),
                selectedColor: unitColor(u).withValues(alpha: 0.25),
                backgroundColor: c.surface2,
                side: BorderSide(color: _unit == u ? unitColor(u) : c.line),
                onSelected: (_) => setState(() => _unit = u),
              ),
          ]),
          if (_unit == GoalUnit.custom) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _custom,
              decoration: fieldDecoration(
                  context,
                  tr(context, 'Es. pagine, ore, libri',
                      'E.g. pages, hours, books')),
              onChanged: (_) => setState(() {}),
            ),
          ],
          label(tr(context, 'DA DOVE PARTI E DOVE VUOI ARRIVARE',
              'WHERE YOU START AND WHERE YOU WANT TO BE')),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _start,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
                ],
                decoration:
                    fieldDecoration(context, tr(context, 'Partenza', 'Start'))
                        .copyWith(suffixText: sym),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Icon(Icons.arrow_forward_rounded, color: c.inkFaint),
            ),
            Expanded(
              child: TextField(
                controller: _target,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
                ],
                decoration:
                    fieldDecoration(context, tr(context, 'Arrivo', 'Target'))
                        .copyWith(suffixText: sym),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ]),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.line),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.auto_graph_rounded, size: 18, color: c.inkSoft),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                    tr(
                        context,
                        'Nessuna data da scegliere: in 3 settimane WAY impara il tuo ritmo e calcola le tappe.',
                        'No dates to pick: in 3 weeks WAY learns your pace and sets the milestones.'),
                    style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: problem ?? tr(context, 'Crea obiettivo', 'Create goal'),
            icon: problem == null ? Icons.flag_rounded : null,
            color: problem == null ? col : null,
            onPressed: problem == null ? _create : null,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------- pagina obiettivo

class GoalPage extends ConsumerWidget {
  const GoalPage({super.key, required this.goalId, this.fresh = false});
  final String goalId;

  /// Appena creato: la pagina invita a collegare le task.
  final bool fresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = data.goalById(goalId);
    if (g == null) {
      return Scaffold(
          backgroundColor: c.canvas, appBar: AppBar(backgroundColor: c.canvas));
    }
    final col = unitColor(g.unit);
    final v = data.goalValue(g);
    final p = data.goalProgress(g);
    final active = g.active;
    final share = data.shareGoal(context.s, g);
    return Scaffold(
      backgroundColor: c.canvas,
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 262,
          backgroundColor:
              Color.alphaBlend(col.withValues(alpha: 0.18), c.canvas),
          actions: [
            if (share != null) ShareIconButton(moment: share, color: c.ink),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded, color: c.ink),
              onSelected: (a) {
                if (a == 'rename') _rename(context, ref, g);
                if (a == 'delete') _delete(context, ref, g);
                if (a == 'extend') showExtendGoalSheet(context, ref, g);
              },
              itemBuilder: (_) => [
                if (g.status == GoalStatus.reached)
                  PopupMenuItem(
                      value: 'extend',
                      child: Text(tr(context, 'Estendi', 'Extend'))),
                PopupMenuItem(
                    value: 'rename',
                    child: Text(tr(context, 'Rinomina', 'Rename'))),
                PopupMenuItem(
                    value: 'delete',
                    child: Text(tr(context, 'Elimina', 'Delete'))),
              ],
            ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.alphaBlend(col.withValues(alpha: 0.38), c.canvas),
                    c.canvas,
                  ],
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 64, 20, 16),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(children: [
                        Flexible(
                          child: Text(unitName(context, g.unit).toUpperCase(),
                              overflow: TextOverflow.ellipsis,
                              style: WayFonts.label(color: col)),
                        ),
                        if (g.level > 1) ...[
                          const SizedBox(width: 10),
                          GoalLevelTag(goal: g),
                        ],
                      ]),
                      const SizedBox(height: 6),
                      Text(g.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: WayFonts.display(size: 22, color: c.ink)),
                      const SizedBox(height: 10),
                      Wrap(
                          crossAxisAlignment: WrapCrossAlignment.end,
                          spacing: 6,
                          children: [
                            Text(goalNum(v),
                                style:
                                    WayFonts.display(size: 40, color: c.ink)),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 7),
                              child: Text(
                                  '${g.symbol(_it(context))}  ·  ${tr(context, 'da', 'from')} ${goalNum(g.start)} ${tr(context, 'a', 'to')} ${goalNum(g.target)}',
                                  style: WayFonts.mono(
                                      size: 12, color: c.inkSoft)),
                            ),
                          ]),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  GoalRing(goal: g, progress: p, size: 84),
                  const SizedBox(height: 4),
                  Text('${(p * 100).round()}%',
                      style: WayFonts.mono(size: 12, color: c.inkSoft)),
                ]),
              ]),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 36),
          sliver: SliverList.list(children: [
            if (g.awaitingChoice) ...[
              GoalChoiceCard(goal: g, onPage: true),
              const SizedBox(height: 14),
            ],
            _MoodCard(goal: g),
            const SizedBox(height: 14),
            _Panel(
              title: tr(context, 'Progressi', 'Progress'),
              child: SizedBox(height: 170, child: GoalProgressChart(goal: g)),
            ),
            const SizedBox(height: 14),
            _NextMilestone(goal: g),
            if (active) ...[
              const SizedBox(height: 14),
              _Panel(
                title: tr(context, 'Tracker', 'Tracker'),
                trailing: _SourceButton(goal: g),
                child: GoalTrackerInput(goal: g),
              ),
            ],
            if (g.readings.isNotEmpty && data.goalSourceTask(g) == null) ...[
              const SizedBox(height: 14),
              _ReadingsPanel(goal: g),
            ],
            const SizedBox(height: 14),
            if (data.goalHabits(g).isNotEmpty) ...[
              _PointsPanel(goal: g),
              const SizedBox(height: 14),
            ],
            _EnergyPanel(goal: g, highlight: fresh),
            // Senza pack resta solo il consiglio per le astinenze.
            if (active &&
                (packsEnabled || g.unit == GoalUnit.abstinence)) ...[
              const SizedBox(height: 14),
              _SeedsPanel(goal: g),
            ],
            const SizedBox(height: 14),
            _GoalBadges(goal: g),
          ]),
        ),
      ]),
    );
  }

  void _rename(BuildContext context, WidgetRef ref, Goal g) {
    final ctl = TextEditingController(text: g.name);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(context, 'Rinomina', 'Rename')),
        content: TextField(controller: ctl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr(context, 'Annulla', 'Cancel'))),
          TextButton(
            onPressed: () {
              ref.read(appProvider.notifier).renameGoal(g.id, ctl.text);
              Navigator.of(ctx).pop();
            },
            child: Text(tr(context, 'Salva', 'Save')),
          ),
        ],
      ),
    );
  }

  void _delete(BuildContext context, WidgetRef ref, Goal g) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(context, 'Eliminare l’obiettivo?', 'Delete this goal?')),
        content: Text(tr(
            context,
            'Le task collegate restano.',
            'Linked tasks stay.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr(context, 'Annulla', 'Cancel'))),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pop();
              ref.read(appProvider.notifier).removeGoal(g.id);
            },
            child: Text(tr(context, 'Elimina', 'Delete')),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
              child: Text(title.toUpperCase(),
                  style: WayFonts.label(color: c.inkSoft))),
          if (trailing != null) trailing!,
        ]),
        const SizedBox(height: 10),
        child,
      ]),
    );
  }
}

class _MoodCard extends ConsumerWidget {
  const _MoodCard({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = goal;
    final mood = data.goalMood(g);
    final left = data.goalCollectingDaysLeft(g);
    final (IconData icon, Color col, String text) = switch (mood) {
      GoalMood.collecting => (
          Icons.hourglass_top_rounded,
          c.accent,
          left > 0
              ? tr(
                  context,
                  'Prime tappe tra $left giorni. Intanto aggiorna il valore una volta a settimana.',
                  'First milestones in $left days. Meanwhile, update the value once a week.')
              : tr(
                  context,
                  'Servono almeno 3 rilevazioni per calcolare le tappe.',
                  'It takes at least 3 readings to set the milestones.'),
        ),
      GoalMood.noTasks => (
          Icons.link_rounded,
          c.accent,
          tr(
              context,
              'Collega le task che ti avvicinano a questo obiettivo.',
              'Link the tasks that bring you closer to this goal.'),
        ),
      GoalMood.keepGoing => (
          Icons.local_fire_department_rounded,
          c.easy,
          tr(context, 'Ti stai impegnando e si vede. Continua così.',
              'You’re putting in the work and it shows. Keep going.'),
        ),
      GoalMood.lessEffort => (
          Icons.battery_3_bar_rounded,
          c.media,
          tr(
              context,
              'Ti stai impegnando meno di prima. Basta una task oggi per ripartire.',
              'You’re putting in less than before. One task today gets you moving again.'),
        ),
      GoalMood.slowDespiteEffort => (
          Icons.terrain_rounded,
          c.media,
          tr(
              context,
              'Ti impegni ma avanzi piano. Continua, o cambia le task collegate.',
              'You’re working hard but moving slowly. Keep going, or change the linked tasks.'),
        ),
      GoalMood.restart => (
          Icons.replay_rounded,
          c.hard,
          tr(
              context,
              'Impegno e progressi in calo. Per oggi basta una task piccola.',
              'Effort and progress are down. One small task is enough for today.'),
        ),
      GoalMood.reached => (
          Icons.emoji_events_rounded,
          unitColor(g.unit),
          g.awaitingChoice
              ? tr(
                  context,
                  'Ce l’hai fatta. Chiudi qui o alzi l’asticella?',
                  'You made it. Stop here or raise the bar?')
              : tr(
                  context,
                  'Ce l’hai fatta. L’obiettivo è nella tua collezione.',
                  'You made it. The goal is in your collection.'),
        ),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _glow(context, col, radius: 18),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: col, size: 22),
        const SizedBox(width: 12),
        Expanded(
            child: Text(text, style: WayFonts.ui(size: 13.5, color: c.ink))),
      ]),
    );
  }
}

class _NextMilestone extends ConsumerWidget {
  const _NextMilestone({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = goal;
    final col = unitColor(g.unit);
    final next = data.goalNextStep(g);
    final reachedCount = g.totalSteps;
    final Widget body;
    if (!g.active && g.reachedOn != null) {
      body = Text(
          tr(
              context,
              'Traguardo raggiunto il ${_shortDate(context, Dates.parse(g.reachedOn!))}.',
              'Target reached on ${_shortDate(context, Dates.parse(g.reachedOn!))}.'),
          style: WayFonts.ui(size: 13.5, color: c.ink));
    } else if (g.collecting || next == null) {
      final days = data.goalActiveDay(g).clamp(0, fitMinActiveDays);
      final readings = math.min(g.readings.length, fitMinObservations);
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            tr(context, 'Le tappe arrivano dopo la raccolta dati',
                'Milestones come after collecting data'),
            style:
                WayFonts.ui(size: 13.5, weight: FontWeight.w600, color: c.ink)),
        const SizedBox(height: 10),
        _Dots(
            label: tr(context, 'giorni', 'days'),
            done: days.round(),
            total: fitMinActiveDays.round(),
            color: col,
            small: true),
        const SizedBox(height: 8),
        _Dots(
            label: tr(context, 'rilevazioni', 'readings'),
            done: readings,
            total: fitMinObservations,
            color: col),
      ]);
    } else {
      body = Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
              color: col.withValues(alpha: 0.18), shape: BoxShape.circle),
          child: Icon(Icons.flag_rounded, color: col),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(goalVal(context, g, next.value),
                style: WayFonts.display(size: 22, color: c.ink)),
            Text(vagueDate(context, data.goalStepDate(g, next)),
                style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
          ]),
        ),
        if (reachedCount > 0)
          Column(children: [
            Text('$reachedCount',
                style: WayFonts.display(size: 20, color: col)),
            Text(tr(context, 'tappe', 'done'),
                style: WayFonts.ui(size: 11, color: c.inkFaint)),
          ]),
      ]);
    }
    return _Panel(
        title: tr(context, 'Prossima tappa', 'Next milestone'), child: body);
  }
}

class _Dots extends StatelessWidget {
  const _Dots(
      {required this.label,
      required this.done,
      required this.total,
      required this.color,
      this.small = false});
  final String label;
  final int done;
  final int total;
  final Color color;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = small ? 9.0 : 14.0;
    return Row(children: [
      Expanded(
        child: Wrap(spacing: small ? 3 : 6, runSpacing: 3, children: [
          for (var i = 0; i < total; i++)
            Container(
              width: s,
              height: s,
              decoration: BoxDecoration(
                color: i < done ? color : c.surface3,
                shape: BoxShape.circle,
              ),
            ),
        ]),
      ),
      const SizedBox(width: 8),
      Text('$done/$total $label',
          style: WayFonts.mono(size: 11, color: c.inkSoft)),
    ]);
  }
}

/// Task trascinata nel tracker (premium): il valore si aggiorna da solo.
class _SourceButton extends ConsumerWidget {
  const _SourceButton({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final src = ref.watch(appProvider).goalSourceTask(goal);
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: () async {
        final data = ref.read(appProvider);
        if (src != null) {
          ref.read(appProvider.notifier).setGoalSource(goal.id, null);
          return;
        }
        final t = await pickTask(context, data,
            title: tr(context, 'Quale task aggiorna il valore?',
                'Which task updates the value?'),
            filter: (t) =>
                t.kind == TaskKind.measure ||
                t.kind == TaskKind.abstinence ||
                goal.unit == GoalUnit.perWeek);
        if (t != null)
          ref.read(appProvider.notifier).setGoalSource(goal.id, t.id);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: c.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(src == null ? Icons.auto_mode_rounded : Icons.link_off_rounded,
              size: 14, color: c.inkSoft),
          const SizedBox(width: 4),
          Text(
              src == null
                  ? tr(context, 'Automatico', 'Automatic')
                  : tr(context, 'Manuale', 'Manual'),
              style: WayFonts.ui(size: 11.5, color: c.inkSoft)),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
                color: c.accent.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6)),
            child: Text('PRO', style: WayFonts.mono(size: 9, color: c.accent)),
          ),
        ]),
      ),
    );
  }
}

/// Punti dedicati all'obiettivo nel tempo, con lo stesso grafico di Andamento.
/// Il totale in testa e' lo stesso della card e la somma delle task sotto.
class _PointsPanel extends ConsumerStatefulWidget {
  const _PointsPanel({required this.goal});
  final Goal goal;

  @override
  ConsumerState<_PointsPanel> createState() => _PointsPanelState();
}

class _PointsPanelState extends ConsumerState<_PointsPanel> {
  final _tapGroup = Object();
  TrendGrain _grain = TrendGrain.day;
  List<DayPoint> _pts = const [];
  Object? _key;

  /// Ricalcolati solo se cambiano i dati, non a ogni tocco sul selettore.
  List<DayPoint> _pointsOf(AppData data, Goal g) {
    final key = (data, g, Dates.today());
    if (key != _key) {
      _key = key;
      _pts = buildDayPoints(
        first: data.goalPointsFrom(g),
        last: data.goalPointsTo(g),
        value: (d) => data.goalPointsOn(g, d),
        // Un giorno senza niente in programma non e' un buco.
        expected: (d) => data.goalExpectedOn(g, d),
      );
    }
    return _pts;
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = widget.goal;
    final pts = _pointsOf(data, g);
    return _Panel(
      title: tr(context, 'Punti nel tempo', 'Points over time'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GoalPointsLine(goal: g),
        const SizedBox(height: 12),
        if (pts.length < 2)
          Text(
              tr(context, 'Il grafico parte dal secondo giorno di dati.',
                  'The chart starts on your second day of data.'),
              style: WayFonts.ui(size: 12.5, color: c.inkFaint))
        else ...[
          GrainPicker(
            value: _grain,
            tapGroup: _tapGroup,
            onChanged: (v) => setState(() => _grain = v),
          ),
          const SizedBox(height: 10),
          ScrollDayChart(
            points: pts,
            level: _grain.days,
            steady: true,
            tapGroup: _tapGroup,
            color: unitColor(g.unit),
            dots: false,
            openLast: Dates.sameDay(pts.last.day, Dates.today()),
            format: (v) => '${trendNum(v)} pt',
          ),
          Text(
              _grain == TrendGrain.day
                  ? tr(context, 'punti al giorno', 'points a day')
                  : tr(context, 'punti al giorno, in media',
                      'points a day, on average'),
              textAlign: TextAlign.right,
              style: WayFonts.ui(size: 11, color: c.inkFaint)),
        ],
      ]),
    );
  }
}

class _EnergyPanel extends ConsumerWidget {
  const _EnergyPanel({required this.goal, this.highlight = false});
  final Goal goal;
  final bool highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = goal;
    final col = unitColor(g.unit);
    final rows = data.goalEnergy(g);
    return _Panel(
      title: tr(context, 'Task che contribuiscono', 'Contributing tasks'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (rows.isEmpty)
          Text(
              tr(
                  context,
                  'Nessuna task collegata. Una task può valere per più obiettivi.',
                  'No linked tasks yet. One task can count towards several goals.'),
              style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                    color: c.surface3, borderRadius: BorderRadius.circular(10)),
                child: Icon(taskIcon(r.task.iconKey), size: 18, color: c.ink),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(r.task.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: WayFonts.ui(
                                  size: 13.5,
                                  weight: FontWeight.w600,
                                  color: c.ink)),
                        ),
                        Text('${(r.share * 100).round()}%',
                            style: WayFonts.mono(size: 11.5, color: c.inkSoft)),
                      ]),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: r.share,
                          minHeight: 6,
                          backgroundColor: c.surface3,
                          color: col,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                          r.archived
                              ? tr(context, '${r.points.round()} pt · archiviata',
                                  '${r.points.round()} pt · archived')
                              : tr(
                                  context,
                                  '${r.points.round()} pt · salute ${(r.health * 100).round()}%',
                                  '${r.points.round()} pt · health ${(r.health * 100).round()}%'),
                          style: WayFonts.ui(
                              size: 11,
                              color: r.health < 0.6 ? c.hard : c.inkFaint)),
                    ]),
              ),
              IconButton(
                tooltip: tr(context, 'Scollega', 'Unlink'),
                icon: Icon(Icons.close_rounded, size: 18, color: c.inkFaint),
                onPressed: () => ref
                    .read(appProvider.notifier)
                    .unlinkTaskFromGoal(g.id, r.task.id),
              ),
            ]),
          ),
        const SizedBox(height: 4),
        GhostButton(
          label: tr(context, 'Collega una task', 'Link a task'),
          icon: Icons.add_link_rounded,
          foreground: highlight && rows.isEmpty ? col : null,
          onPressed: () async {
            final t = await pickTask(context, data,
                title: tr(context, 'Quale task ti avvicina all’obiettivo?',
                    'Which task brings you closer?'),
                filter: (t) => !data.goalHasHabit(g, t));
            if (t != null)
              ref.read(appProvider.notifier).linkTaskToGoal(g.id, t.id);
          },
        ),
      ]),
    );
  }
}

class _SeedsPanel extends ConsumerWidget {
  const _SeedsPanel({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final packs = packsEnabled
        ? recommendedPacks(goal.spec.category)
        : const <HabitPack>[];
    final lang = context.s.lang;
    return _Panel(
      title: packsEnabled
          ? tr(context, 'Seed consigliate', 'Suggested seeds')
          : tr(context, 'Da dove partire', 'Where to start'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (goal.unit == GoalUnit.abstinence)
          _SeedRow(
            icon: Icons.spa_outlined,
            title: tr(context, 'Un’astinenza', 'An abstinence'),
            body: tr(
                context,
                'Crea una task di astinenza e trascinala nel tracker: i giorni puliti si contano da soli.',
                'Create an abstinence task and drag it into the tracker: clean days are counted for you.'),
            action: tr(context, 'Crea', 'Create'),
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    settings: const RouteSettings(name: 'task_wizard'),
                    builder: (_) => const TaskWizard())),
          ),
        for (final p in packs)
          _SeedRow(
            icon: taskIcon(p.iconKey),
            title: p.name(lang),
            body: p.description(lang),
            action: data.appliedPackIds.contains(p.id)
                ? tr(context, 'Collega', 'Link')
                : tr(context, 'Aggiungi', 'Add'),
            onTap: () {
              ref.read(appProvider.notifier).addPackForGoal(p, goal.id);
              showToast(
                  context,
                  tr(context, '“${p.name(lang)}” collegato',
                      '“${p.name(lang)}” linked'));
            },
          ),
        if (packs.isEmpty && goal.unit != GoalUnit.abstinence)
          Text(
              tr(context, 'Nessuna seed per questa categoria, per ora.',
                  'No seeds for this category yet.'),
              style: WayFonts.ui(size: 12.5, color: c.inkFaint)),
      ]),
    );
  }
}

class _SeedRow extends StatelessWidget {
  const _SeedRow(
      {required this.icon,
      required this.title,
      required this.body,
      required this.action,
      required this.onTap});
  final IconData icon;
  final String title;
  final String body;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
              color: c.surface3, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: c.ink),
        ),
        const SizedBox(width: 10),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: WayFonts.ui(
                    size: 13.5, weight: FontWeight.w600, color: c.ink)),
            const SizedBox(height: 2),
            Text(body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: WayFonts.ui(size: 12, color: c.inkSoft)),
          ]),
        ),
        TextButton(onPressed: onTap, child: Text(action)),
      ]),
    );
  }
}

class _GoalBadges extends ConsumerWidget {
  const _GoalBadges({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final list = [
      for (final e in data.badges.entries)
        if (e.key.split(':').length > 1 && e.key.split(':')[1] == goal.id) e,
    ]..sort((a, b) => a.value.compareTo(b.value));
    return _Panel(
      title: tr(context, 'Badge', 'Badges'),
      child: list.isEmpty
          ? Text(
              tr(context, 'Il primo arriva alla prima tappa.',
                  'You’ll get one at your first milestone.'),
              style: WayFonts.ui(size: 12.5, color: c.inkFaint))
          : Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in list)
                _BadgeChip(id: e.key, color: unitColor(goal.unit)),
            ]),
    );
  }
}

/// Sceglie una task dell'utente. Una riga per abitudine, col nome e l'icona
/// della principale: le varianti contano insieme.
Future<Task?> pickTask(BuildContext context, AppData data,
    {required String title, bool Function(Task)? filter}) {
  final c = context.c;
  final tasks = [
    for (final group in data.variantGroups())
      if (group
              .where((t) => !t.archived && (filter == null || filter(t)))
              .firstOrNull
          case final t?)
        (main: group.first, pick: t),
  ];
  return showModalBottomSheet<Task>(
    context: context,
    backgroundColor: c.surface,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          children: [
            Text(title, style: WayFonts.display(size: 18, color: c.ink)),
            const SizedBox(height: 12),
            if (tasks.isEmpty)
              Text(
                  tr(context, 'Nessuna task disponibile.',
                      'No tasks available.'),
                  style: WayFonts.ui(size: 13, color: c.inkSoft)),
            for (final (:main, :pick) in tasks)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(taskIcon(main.iconKey), color: c.ink),
                title: Text(main.name, style: WayFonts.ui(size: 14, color: c.ink)),
                subtitle: data.goalsOfTask(main).isEmpty
                    ? null
                    : Text(
                        tr(
                            context,
                            'Già su: ${data.goalsOfTask(main).map((g) => g.name).join(', ')}',
                            'Already on: ${data.goalsOfTask(main).map((g) => g.name).join(', ')}'),
                        style: WayFonts.ui(size: 11.5, color: c.inkFaint)),
                onTap: () => Navigator.of(ctx).pop(pick),
              ),
          ],
        ),
      ),
    ),
  );
}

// ------------------------------------------------------------------- grafico

/// Solo i progressi reali: la curva prevista resta nascosta. Una linea
/// tratteggiata segna il traguardo e, se c'e', la prossima tappa.
class GoalProgressChart extends ConsumerWidget {
  const GoalProgressChart({super.key, required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = goal;
    // Un obiettivo esteso mostra tutta la strada, dal primo tratto.
    final origin = Dates.parse(g.originDay);
    final pts = <({DateTime d, double v})>[
      (d: origin, v: g.originStart),
      for (final r in g.readings)
        if (!Dates.parse(r.day).isBefore(origin))
          (d: Dates.parse(r.day), v: r.value),
    ];
    final auto = data.goalAutoValue(g);
    if (auto != null) pts.add((d: Dates.today(), v: auto));
    final next = data.goalNextStep(g);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, t, __) => CustomPaint(
        size: Size.infinite,
        painter: _ProgressPainter(
          points: pts,
          start: g.originStart,
          target: g.target,
          next: next?.value,
          color: unitColor(g.unit),
          line: c.line,
          ink: c.inkFaint,
          reveal: t,
          targetLabel: goalNum(g.target),
          nextLabel: next == null ? null : goalNum(next.value),
          minEnd: Dates.addDays(origin, 21),
        ),
      ),
    );
  }
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter({
    required this.points,
    required this.start,
    required this.target,
    required this.next,
    required this.color,
    required this.line,
    required this.ink,
    required this.reveal,
    required this.targetLabel,
    required this.nextLabel,
    required this.minEnd,
  });

  final List<({DateTime d, double v})> points;
  final double start;
  final double target;
  final double? next;
  final Color color;
  final Color line;
  final Color ink;
  final double reveal;
  final String targetLabel;
  final String? nextLabel;
  final DateTime minEnd;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final sorted = [...points]..sort((a, b) => a.d.compareTo(b.d));
    final d0 = sorted.first.d;
    var d1 = sorted.last.d;
    if (d1.isBefore(minEnd)) d1 = minEnd;
    final span = math.max(1, d1.difference(d0).inDays).toDouble();
    var lo = math.min(start, target), hi = math.max(start, target);
    for (final p in sorted) {
      lo = math.min(lo, p.v);
      hi = math.max(hi, p.v);
    }
    final pad = (hi - lo) * 0.12 + 1e-6;
    lo -= pad;
    hi += pad;
    const left = 4.0, right = 40.0, top = 8.0, bottom = 8.0;
    final w = size.width - left - right, h = size.height - top - bottom;
    double x(DateTime d) => left + d.difference(d0).inDays / span * w;
    double y(double v) => top + (1 - (v - lo) / (hi - lo)) * h;

    void dashed(double yy, Color col, String label) {
      final p = Paint()
        ..color = col
        ..strokeWidth = 1;
      for (var xx = left; xx < left + w; xx += 8) {
        canvas.drawLine(
            Offset(xx, yy), Offset(math.min(xx + 4, left + w), yy), p);
      }
      final tp = TextPainter(
        text: TextSpan(
            text: label,
            style:
                TextStyle(color: col, fontSize: 10, fontFamily: 'monospace')),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: right - 4);
      tp.paint(canvas, Offset(left + w + 4, yy - tp.height / 2));
    }

    dashed(y(target), ink, targetLabel);
    if (next != null && nextLabel != null && next != target) {
      dashed(y(next!), color.withValues(alpha: 0.8), nextLabel!);
    }

    final path = Path();
    final area = Path();
    final n = sorted.length;
    final shown = math.max(1, (n * reveal).ceil());
    for (var i = 0; i < shown; i++) {
      final o = Offset(x(sorted[i].d), y(sorted[i].v));
      if (i == 0) {
        path.moveTo(o.dx, o.dy);
        area.moveTo(o.dx, top + h);
        area.lineTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
        area.lineTo(o.dx, o.dy);
      }
    }
    final lastX = x(sorted[shown - 1].d);
    area
      ..lineTo(lastX, top + h)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.35),
            color.withValues(alpha: 0.02)
          ],
        ).createShader(Rect.fromLTWH(0, top, size.width, h)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < shown; i++) {
      final o = Offset(x(sorted[i].d), y(sorted[i].v));
      canvas.drawCircle(o, i == shown - 1 ? 5 : 3, Paint()..color = color);
      if (i == shown - 1) {
        canvas.drawCircle(o, 9, Paint()..color = color.withValues(alpha: 0.25));
      }
    }
    if (n == 1) {
      final tp = TextPainter(
        text: TextSpan(text: '…', style: TextStyle(color: ink, fontSize: 14)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left + w / 2, top + h / 2));
    }
    canvas.drawLine(Offset(left, top + h), Offset(left + w, top + h),
        Paint()..color = line);
  }

  @override
  bool shouldRepaint(_ProgressPainter o) =>
      o.reveal != reveal || o.points.length != points.length || o.next != next;
}

// ---------------------------------------------------------------- badge

String badgeLabel(BuildContext context, AppData data, String id) {
  final parts = id.split(':');
  String goalName(String gid) => data.goalById(gid)?.name ?? '';
  switch (parts.first) {
    case 'first_step':
      return tr(context, 'Prima tappa · ${goalName(parts[1])}',
          'First milestone · ${goalName(parts[1])}');
    case 'step':
      return tr(context, 'Tappa ${parts[2]} · ${goalName(parts[1])}',
          'Milestone ${parts[2]} · ${goalName(parts[1])}');
    case 'goal':
      if (parts.length > 2) {
        return tr(context, 'Livello ${parts[2]} · ${goalName(parts[1])}',
            'Level ${parts[2]} · ${goalName(parts[1])}');
      }
      return tr(context, 'Obiettivo raggiunto · ${goalName(parts[1])}',
          'Goal reached · ${goalName(parts[1])}');
    case 'mastery':
      return tr(context, 'Maestria ★${parts[2]} · ${goalName(parts[1])}',
          'Mastery ★${parts[2]} · ${goalName(parts[1])}');
    case 'clean':
      return tr(context, 'Pulito · ${goalName(parts[1])}',
          'Clean · ${goalName(parts[1])}');
    case 'branch':
      return tr(context, 'Ramo · ${data.taskById(parts[1])?.name ?? ''}',
          'Branch · ${data.taskById(parts[1])?.name ?? ''}');
    case 'record':
      return tr(context, 'Record settimanale', 'Weekly record');
    case 'comeback':
      return tr(context, 'Ritorno · ${goalName(parts[1])}',
          'Comeback · ${goalName(parts[1])}');
  }
  return id;
}

IconData badgeIcon(String id) => switch (id.split(':').first) {
      'first_step' => Icons.directions_walk_rounded,
      'step' => Icons.military_tech_outlined,
      'goal' => Icons.emoji_events_outlined,
      'mastery' => Icons.star_rounded,
      'clean' => Icons.spa_outlined,
      'branch' => Icons.park_outlined,
      'record' => Icons.bolt_rounded,
      'comeback' => Icons.replay_rounded,
      _ => Icons.star_outline,
    };

class _BadgeChip extends ConsumerWidget {
  const _BadgeChip({required this.id, this.color});
  final String id;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final col = color ?? c.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: col.withValues(alpha: 0.12),
        border: Border.all(color: col.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(badgeIcon(id), size: 15, color: col),
        const SizedBox(width: 6),
        Text(badgeLabel(context, ref.watch(appProvider), id),
            style: WayFonts.ui(size: 12, color: c.ink)),
      ]),
    );
  }
}

class BadgesSection extends ConsumerWidget {
  const BadgesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final list = data.badges.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionLabel(tr(context, 'Badge', 'Badges')),
      if (list.isEmpty)
        Text(
            tr(
                context,
                'Li ottieni con tappe, traguardi e record. Non si perdono mai.',
                'You earn them with milestones, targets and records. You never lose them.'),
            style: WayFonts.ui(size: 12.5, color: c.inkFaint)),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in list) _BadgeChip(id: e.key),
      ]),
    ]);
  }
}

// ------------------------------------------------------------- bentornato

/// "Bentornato" dopo un congelamento automatico.
Future<void> showWelcomeBack(BuildContext context, WidgetRef ref) async {
  final p = ref.read(appProvider).pauseToAcknowledge;
  if (p == null) return;
  final from = Dates.parse(p.from), to = Dates.parse(p.to!);
  final days = to.difference(from).inDays + 1;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr(context, 'Bentornato', 'Welcome back')),
      content: Text(tr(
          context,
          'Mancavi dal ${_shortDate(context, from)} ($days giorni). Era tutto congelato: riparti da dove avevi lasciato.',
          'You’ve been away since ${_shortDate(context, from)} ($days days). Everything was frozen: pick up where you left off.')),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(tr(context, 'Riparto', 'Let’s go')),
        ),
      ],
    ),
  );
  ref.read(appProvider.notifier).acknowledgePauses();
}
