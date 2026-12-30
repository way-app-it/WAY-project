import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fx/anchors.dart';
import '../l10n/strings.dart';
import '../fx/fx_controller.dart';
import '../fx/fx_overlays.dart';
import '../fx/haptics.dart';
import '../fx/level_up_unlock.dart';
import '../fx/progress_alerts.dart';
import '../fx/reward.dart';
import '../fx/reward_layer.dart';
import '../onboarding/onboarding_flow.dart';
import '../data/dates.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import 'home_screen.dart';
import 'goals_screen.dart';
import 'habits_screen.dart';
import 'share_screen.dart';
import 'trend_screen.dart';
import '../widgets/analytics_consent.dart';

/// Permette al tutorial di cambiare schermata senza passare per il
/// contesto: le sue tappe vivono fuori dall'albero delle pagine.
final GlobalKey<ShellState> shellKey = GlobalKey<ShellState>();

/// Rileva le transizioni "nascoste" tra due stati e restituisce il banner da
/// mostrare (o null). Lo scoring pesante gira solo sulle task appena cambiate.
FxNotification? _detectHiddenEvent(AppData prev, AppData next, S s) {
  Task? oldTask(String id) {
    for (final t in prev.tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  // 1) Cambio di livello (confronto cheap, tutte le task).
  for (final t in next.tasks) {
    final o = oldTask(t.id);
    if (o == null) continue;
    if (t.level > o.level) {
      return FxNotification(
          title: s.flashLevelUp(t.name), iconKey: t.iconKey, hype: true);
    }
    if (t.level < o.level) {
      return FxNotification(title: s.flashLevelDown(t.name), iconKey: t.iconKey);
    }
  }

  // 2) Level up appena sbloccato: lo festeggia [_detectUnlock].

  // 3) Codipendenti appena sbloccate da un trigger.
  var unlocked = 0;
  for (final dep in next.tasks) {
    if (!dep.isCodependent) continue;
    if (next.windowNow(dep).open && !prev.windowNow(dep).open) unlocked++;
  }
  if (unlocked > 0) return FxNotification(title: s.flashUnlocked(unlocked));

  return null;
}

/// Task il cui level up si e' appena sbloccato (soglia piena o anticipato).
/// Solo sulle task il cui valore di oggi e' cambiato: lo sblocco nasce da un
/// check-in, e lo scoring pesante resta limitato.
({Task task, bool early})? _detectUnlock(AppData prev, AppData next) {
  final tk = Dates.key(Dates.today());
  final pl = prev.log[tk] ?? const <String, double>{};
  final nl = next.log[tk] ?? const <String, double>{};
  for (final t in next.tasks) {
    if ((pl[t.id] ?? 0) == (nl[t.id] ?? 0)) continue;
    Task? o;
    for (final x in prev.tasks) {
      if (x.id == t.id) o = x;
    }
    if (o == null || o.level != t.level) continue;
    if (!prev.upgradeReady(o) && next.upgradeReady(t)) {
      return (task: t, early: false);
    }
    if (!prev.levelUpOpen(o) && next.earlyUpgradeAvailable(t)) {
      return (task: t, early: true);
    }
  }
  return null;
}

/// Le quattro schermate in ordine di navigazione logica, scorribili con
/// swipe orizzontale o con la barra in basso.
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => ShellState();
}

class ShellState extends ConsumerState<Shell> with WidgetsBindingObserver {
  final _controller = PageController();
  int _index = 0;

  static const _trendPage = 3;

  /// Trend e' (anche solo in parte) a schermo.
  bool _trendShown = false;

  /// Le pagine restano vive: uscito del tutto da Trend, il suo grafico torna
  /// su oggi. Si fa all'uscita e non al ritorno, cosi' non lo si vede saltare.
  void _onScroll() {
    final shown = _controller.page! > _trendPage - 0.99;
    if (_trendShown && !shown) {
      ref.read(trendVisitProvider.notifier).state++;
    }
    _trendShown = shown;
  }

  /// Le pagine si creano UNA volta e restano vive: prima cambiare scheda
  /// ricreava la Home (setState di onPageChanged a meta' animazione) e la
  /// ricostruiva da zero al ritorno, ricalcolando grafico e card proprio
  /// mentre la pagina scorreva.
  late final List<Widget> _pages = [
    _KeepAlive(
      child: HomeScreen(
        onOpenPlaces: () {
          ref.read(habitsViewProvider.notifier).state = HabitsView.places;
          goTo(1);
        },
        onOpenTrend: () => goTo(_trendPage),
      ),
    ),
    const _KeepAlive(child: HabitsScreen()),
    // Obiettivi (docs/obiettivi.md, 20.4): tra Abitudini e Trend.
    const _KeepAlive(child: GoalsScreen()),
    const _KeepAlive(child: TrendScreen()),
  ];

  /// Today dipende dall'ora (finestre che si chiudono, mezzanotte): senza un
  /// cambio di stato non si ridisegnava. Un battito al minuto e il ritorno
  /// in primo piano lo tengono aggiornato da solo.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_onScroll);
    // Allinea l'interruttore della vibrazione prima del primo tocco.
    ref.read(hapticsEnabledProvider);
    // Bentornato dopo una pausa per inattivita' (spec 16).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !ref.read(tutorialActiveProvider)) {
        // Chi aveva gia' WAY prima del passo sul consenso: una volta sola,
        // dopo l'eventuale bentornato (mai due fogli insieme).
        showWelcomeBack(context, ref).then((_) {
          if (mounted) maybeAskAnalyticsConsent(context, ref);
        });
      }
      // Ruggine e bonus cambiati da quando l'app era chiusa.
      _checkProgress(null, ref.read(appProvider));
    });
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      final before = ref.read(clockProvider);
      final now = DateTime.now();
      ref.read(clockProvider.notifier).state = now;
      // Passata la mezzanotte: chiudi il giorno come all'avvio.
      if (Dates.key(before) != Dates.key(now)) {
        ref.read(appProvider.notifier).refresh();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(clockProvider.notifier).state = DateTime.now();
      ref.read(appProvider.notifier).refresh();
      if (!ref.read(tutorialActiveProvider)) showWelcomeBack(context, ref);
      Future.microtask(() => _checkProgress(null, ref.read(appProvider)));
    }
  }

  /// Cambiata la lingua del telefono ad app aperta: la segue, se non ne e'
  /// stata scelta una in Account.
  @override
  void didChangeLocales(List<Locale>? locales) =>
      ref.invalidate(localeProvider);

  /// Avvisi attivi sui progressi (issue 47): record superati tra [prev] e
  /// [next], ruggine e bonus rispetto all'ultimo avviso. Vanno in coda,
  /// dietro al premio del check-in se c'e', e vibrano quando compaiono.
  void _checkProgress(AppData? prev, AppData next) {
    if (!mounted) return;
    final alerts = ref.read(progressAlertsProvider);
    if (ref.read(tutorialActiveProvider) ||
        !ref.read(progressAlertsEnabledProvider)) {
      alerts.rebase(next);
      return;
    }
    final s = context.s;
    final list = <ProgressAlert>[
      if (prev != null) ...[
        ...alerts.average(prev, next, s),
        ...ProgressAlerts.records(prev, next, s),
      ],
      ...alerts.trend(next, s),
    ];
    final fx = ref.read(fxProvider);
    for (final a in list) {
      if (a.card != null) {
        _celebrateAverage(a);
        continue;
      }
      fx.enqueue(a.notification, onShow: switch (a.tone) {
        AlertTone.up => WayHaptics.success,
        AlertTone.down => WayHaptics.warning,
        AlertTone.record => WayHaptics.celebrate,
      });
    }
  }

  /// La media superata prende il centro solo se e' libero. Aspetta un attimo:
  /// il cartellino del 100% e la festa del level up nascono dallo stesso
  /// check-in ma poco dopo, e hanno la precedenza. Allora resta la capsula,
  /// che si vede anche sopra le altre schermate.
  void _celebrateAverage(ProgressAlert a) {
    Future.delayed(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final fx = ref.read(fxProvider);
      final free =
          fx.card == null && (ModalRoute.of(context)?.isCurrent ?? true);
      if (free) {
        // L'anello esiste anche a pagina nascosta: da li' niente coriandoli.
        Reward.averageBeaten(
            fx, a.card!, _index == 0 ? anchorOf(ringKey) : null);
      } else {
        fx.enqueue(a.notification, onShow: WayHaptics.success);
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  void goTo(int index, {bool animate = true}) {
    if (!_controller.hasClients) return;
    if (animate && index != _index) WayHaptics.tap();
    if (animate) {
      _controller.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _controller.jumpToPage(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fx = ref.watch(fxProvider);
    // Il nuovo onboarding e' a schermo intero: nascondi la nav sotto.
    final onboardingFull = ref.watch(tutorialActiveProvider) &&
        ref.watch(onboardingProvider).stage == OnboardingStage.welcome;

    // Riprogramma le notifiche a ogni cambio di stato (task/ambiente) e, se e'
    // appena successo qualcosa di "nascosto" (sblocco codipendenti, pronto
    // upgrade, cambio livello, soglia scontata), lo segnala con un banner.
    ref.listen<AppData>(appProvider, (prev, next) {
      ref.read(notificationsProvider).scheduleFor(next);
      if (prev != null) {
        final u = _detectUnlock(prev, next);
        if (u != null && !ref.read(tutorialActiveProvider)) {
          // Lo sblocco prende il centro: niente banner sopra la festa.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            showLevelUpUnlocked(
              context,
              data: next,
              task: u.task,
              early: u.early,
              onLevelUp: () => openLevelUp(context, u.task),
            );
          });
        } else {
          final n = _detectHiddenEvent(prev, next, context.s);
          if (n != null) ref.read(fxProvider).notify(n);
        }
      }
      // Dopo il giro sincrono: il premio del check-in (Home) prende la
      // capsula per primo, gli avvisi sui progressi si mettono in coda.
      Future.microtask(() => _checkProgress(prev, next));
    });

    // Anche i promemoria gia' in coda passano alla nuova lingua.
    ref.listen<AppLang>(localeProvider, (_, lang) => ref
        .read(notificationsProvider)
        .setLanguage(lang, ref.read(appProvider)));

    return Scaffold(
      backgroundColor: c.canvas,
      body: Stack(
        key: fxAreaKey,
        children: [
          SafeArea(
            bottom: false,
            child: PageView(
              controller: _controller,
              onPageChanged: (i) => setState(() => _index = i),
              children: _pages,
            ),
          ),
          // Il tutorial sta sopra le schermate ma sotto il feedback: puo'
          // oscurare l'app, non la festa che l'app produce.
          const Positioned.fill(child: OnboardingOverlay()),
          Positioned.fill(child: RewardLayer(controller: fx)),
          AnimatedBuilder(
            animation: fx,
            builder: (_, __) => RewardCardView(
              card: fx.card,
              onDismiss: fx.dismissCard,
              onShare: (m) {
                fx.dismissCard();
                openShare(context, m);
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar:
          onboardingFull
              ? null
              // Anche la barra e' "fuori" dal cartellino: toccarla lo chiude.
              : Listener(
                  onPointerDown: (_) {
                    if (fx.card != null) fx.dismissCard();
                  },
                  child: _TabBar(index: _index, onTap: goTo),
                ),
    );
  }
}

/// Tiene viva una pagina del PageView (niente ricostruzione al ritorno) e
/// la isola nel repaint mentre scorre.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RepaintBoundary(child: widget.child);
  }
}

/// Barra flottante a pillola, come nel prototipo.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final items = <({IconData icon, String label})>[
      (icon: Icons.today_outlined, label: s.navToday),
      (icon: Icons.checklist_outlined, label: s.navHabits),
      (icon: Icons.flag_outlined, label: s.navGoals),
      (icon: Icons.show_chart_outlined, label: s.navTrend),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Container(
          height: 60,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border.all(color: c.line),
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.38),
                blurRadius: 30,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    label: items[i].label,
                    excludeSemantics: true,
                    onTap: () => onTap(i),
                    child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTap(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      decoration: BoxDecoration(
                        color: i == index ? c.surface3 : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            items[i].icon,
                            size: 20,
                            color: i == index ? c.ink : c.inkFaint,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            items[i].label,
                            style: WayFonts.mono(
                              size: 8.5,
                              weight: FontWeight.w700,
                              color: i == index ? c.ink : c.inkFaint,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
