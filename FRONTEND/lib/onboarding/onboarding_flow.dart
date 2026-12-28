import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/glyphs.dart';
import '../data/packs.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../screens/task_wizard.dart';
import '../services/analytics.dart';
import '../state/providers.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import '../widgets/analytics_consent.dart';

/// Onboarding del primo utilizzo, orientato alla retention.
///
/// Non fa il tour dei pulsanti: porta l'utente al valore in fretta.
/// Promessa -> crea la prima task (o, con [packsEnabled], scegli un sistema
/// pronto) -> promemoria ->
/// "domani ritrovi i tuoi rituali qui". Il vecchio tour a riflettore e'
/// stato ritirato (gli stage restano nell'enum solo per compatibilita').
class OnboardingOverlay extends ConsumerWidget {
  const OnboardingOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(tutorialActiveProvider);
    final stage = ref.watch(onboardingProvider).stage;
    if (!active || stage != OnboardingStage.welcome) {
      return const SizedBox.shrink();
    }
    return const _WelcomeFlow();
  }
}

enum _FlowStep { intro, pick, preview, own, places, notify, stats, promise }

/// Le scelte del passo "cosa vuoi costruire": etichetta, sottotitolo, pack.
class _PickOption {
  const _PickOption(this.label, this.sub, this.icon, this.packId);
  final String label;
  final String sub;
  final String icon;

  /// null = nessun pack: si parte da zero.
  final String? packId;
}

class _WelcomeFlow extends ConsumerStatefulWidget {
  const _WelcomeFlow();

  @override
  ConsumerState<_WelcomeFlow> createState() => _WelcomeFlowState();
}

class _WelcomeFlowState extends ConsumerState<_WelcomeFlow> {
  _FlowStep _step = _FlowStep.intro;
  String _packId = 'starter';
  bool _asking = false;

  List<_PickOption> _options(S s) => [
        _PickOption(s.obPickStarter, s.obPickStarterSub, 'check', 'starter'),
        _PickOption(s.obPickSleep, '', 'moon', 'circadian'),
        _PickOption(s.obPickMorning, '', 'coffee', 'morning'),
        _PickOption(s.obPickTraining, '', 'gym', 'training'),
        _PickOption(s.obPickFocus, '', 'bolt', 'focus'),
        _PickOption(s.obPickOwn, s.obPickOwnSub, 'write', null),
      ];

  /// Il consenso alle statistiche si chiede solo se questa build le ha
  /// (chiave PostHog presente) e l'utente non ha gia' risposto.
  _FlowStep get _afterNotify =>
      Analytics.available && ref.read(analyticsConsentProvider) == null
          ? _FlowStep.stats
          : _FlowStep.promise;

  /// Il passo dopo la promessa: senza pack si va dritti alla prima task.
  static const _afterIntro = packsEnabled ? _FlowStep.pick : _FlowStep.own;

  void _answerStats(bool yes) {
    ref.read(analyticsConsentProvider.notifier).set(yes);
    setState(() => _step = _FlowStep.promise);
  }

  void _activate() {
    final pack = habitPackById(_packId);
    if (pack != null) ref.read(appProvider.notifier).applyPack(pack);
    setState(() => _step = _FlowStep.notify);
  }

  /// "Parto da zero": il wizard vero, con i consigli per la prima task.
  /// Chi annulla torna qui e puo' riprovare o rimandare.
  Future<void> _createFirst() async {
    final created = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const TaskWizard(first: true)),
    );
    if (created != null && mounted) {
      setState(() => _step = _FlowStep.places);
    }
  }

  Future<void> _askNotify() async {
    setState(() => _asking = true);
    try {
      await ref.read(notificationsProvider).ensurePermission();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _asking = false;
      _step = _afterNotify;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.canvas,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
          child: switch (_step) {
            _FlowStep.intro => _intro(c),
            _FlowStep.pick => _pick(c),
            _FlowStep.preview => _preview(c),
            _FlowStep.own => _own(c),
            _FlowStep.places => _places(c),
            _FlowStep.notify => _notify(c),
            _FlowStep.stats => _stats(c),
            _FlowStep.promise => _promise(c),
          },
        ),
      ),
    );
  }

  // --- passi ----------------------------------------------------------------

  Widget _intro(WayColors c) {
    final s = context.s;
    return _Frame(
      c: c,
      kicker: s.obWelcomeKicker,
      title: s.obWelcomeTitle,
      body: s.obWelcomeBody,
      hero: _logo(c),
      primary: _Btn(s.obStart, () => setState(() => _step = _afterIntro)),
    );
  }

  Widget _pick(WayColors c) {
    final s = context.s;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        Text(s.obPickTitle, style: WayFonts.display(size: 24, color: c.ink)),
        const SizedBox(height: 10),
        Text(s.obPickBody, style: WayFonts.ui(size: 13.5, color: c.inkSoft)),
        const SizedBox(height: 22),
        Expanded(
          child: ListView(
            children: [
              for (final o in _options(s))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _OptionCard(
                    c: c,
                    option: o,
                    onTap: () => setState(() {
                      final pack = o.packId;
                      if (pack == null) {
                        _step = _FlowStep.own;
                        return;
                      }
                      _packId = pack;
                      _step = _FlowStep.preview;
                    }),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _preview(WayColors c) {
    final s = context.s;
    final lang = ref.watch(localeProvider);
    final pack = habitPackById(_packId);
    if (pack == null) {
      return _Frame(
        c: c,
        kicker: '',
        title: '—',
        body: '',
        primary: _Btn(s.obChooseAnother,
            () => setState(() => _step = _FlowStep.pick)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: c.accentTint,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(taskIcon(pack.iconKey), color: c.accent, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(pack.name(lang),
                  style: WayFonts.display(size: 21, color: c.ink)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(pack.description(lang),
            style: WayFonts.ui(size: 13.5, color: c.inkSoft, height: 1.5)),
        const SizedBox(height: 20),
        Expanded(
          child: ListView(
            children: [
              for (final seed in pack.seeds)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: c.surface2,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.line),
                        ),
                        child: Icon(taskIcon(seed.iconKey),
                            color: c.inkSoft, size: 19),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(seed.name(lang),
                            style: WayFonts.ui(
                                size: 14,
                                weight: FontWeight.w600,
                                color: c.ink)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _Btn(s.obActivatePack(pack.name(lang)), _activate),
        const SizedBox(height: 8),
        _Btn(s.obChooseAnother, () => setState(() => _step = _FlowStep.pick),
            ghost: true),
      ],
    );
  }

  Widget _own(WayColors c) {
    final s = context.s;
    return Stack(
      children: [
        _Frame(
          c: c,
          kicker: s.obOwnKicker,
          title: s.obOwnTitle,
          body: s.obOwnBody,
          hero: Icon(Icons.edit_rounded, size: 64, color: c.accent),
          primary: _Btn(s.obOwnCreate, _createFirst),
          secondary: _Btn(
            s.obOwnLater,
            () => setState(() => _step = _FlowStep.notify),
            ghost: true,
          ),
        ),
        IconButton(
          tooltip: s.obBack,
          icon: Icon(Icons.arrow_back_rounded, color: c.inkSoft),
          onPressed: () => setState(() =>
              _step = packsEnabled ? _FlowStep.pick : _FlowStep.intro),
        ),
      ],
    );
  }

  /// Dopo la prima task: a cosa servono Core e ambienti.
  Widget _places(WayColors c) {
    final s = context.s;
    return _Frame(
      c: c,
      kicker: s.obPlacesKicker,
      title: s.obPlacesTitle,
      body: s.obPlacesBody,
      hero: Icon(Icons.place_outlined, size: 64, color: c.accent),
      primary: _Btn(
          s.obPlacesOk, () => setState(() => _step = _FlowStep.notify)),
    );
  }

  Widget _notify(WayColors c) {
    final s = context.s;
    return _Frame(
      c: c,
      kicker: s.obNotifyKicker,
      title: s.obNotifyTitle,
      body: s.obNotifyBody,
      hero: Icon(Icons.notifications_active_rounded,
          size: 64, color: c.accent),
      primary: _Btn(
        _asking ? '…' : s.obNotifyYes,
        _asking ? null : _askNotify,
      ),
      secondary: _Btn(
        s.obNotNow,
        _asking ? null : () => setState(() => _step = _afterNotify),
        ghost: true,
      ),
    );
  }

  /// Consenso esplicito (opt-in): "no" e "si'" identici e affiancati, cosa
  /// parte e cosa no a colpo d'occhio, dettagli a un tocco.
  Widget _stats(WayColors c) {
    final s = context.s;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(),
        Center(child: Icon(Icons.insights_rounded, size: 56, color: c.accent)),
        const SizedBox(height: 22),
        Text(s.obStatsKicker.toUpperCase(),
            textAlign: TextAlign.center,
            style: WayFonts.mono(
                size: 10, weight: FontWeight.w700, color: c.advice)),
        const SizedBox(height: 10),
        Text(s.obStatsTitle,
            textAlign: TextAlign.center,
            style: WayFonts.display(size: 25, color: c.ink)),
        const SizedBox(height: 12),
        Text(s.obStatsBody,
            textAlign: TextAlign.center,
            style: WayFonts.ui(size: 14.5, color: c.inkSoft, height: 1.5)),
        const SizedBox(height: 18),
        const ConsentSummary(),
        const SizedBox(height: 4),
        const ConsentDetailsLink(),
        const Spacer(flex: 2),
        ConsentChoice(onAnswer: _answerStats),
        const SizedBox(height: 10),
        Text(s.obStatsLater,
            textAlign: TextAlign.center,
            style: WayFonts.ui(size: 11.5, color: c.inkFaint)),
      ],
    );
  }

  Widget _promise(WayColors c) {
    final s = context.s;
    final empty = ref.watch(appProvider).tasks.isEmpty;
    return _Frame(
      c: c,
      kicker: s.obPromiseKicker,
      title: empty ? s.obPromiseEmptyTitle : s.obPromiseTitle,
      body: empty ? s.obPromiseEmptyBody : s.obPromiseBody,
      hero: _logo(c),
      primary: _Btn(
        s.obGo,
        () => ref.read(appProvider.notifier).finishOnboarding(),
      ),
    );
  }

  Widget _logo(WayColors c) => Image.asset('assets/icon/logo_w.png',
      width: 96, height: 96, excludeFromSemantics: true);
}

/// Impaginazione comune dei passi "a schermo": hero centrato in alto,
/// testo al centro, pulsanti in fondo.
class _Frame extends StatelessWidget {
  const _Frame({
    required this.c,
    required this.kicker,
    required this.title,
    required this.body,
    this.hero,
    required this.primary,
    this.secondary,
  });

  final WayColors c;
  final String kicker;
  final String title;
  final String body;
  final Widget? hero;
  final Widget primary;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(flex: 2),
        if (hero != null) ...[
          Center(child: hero!),
          const SizedBox(height: 28),
        ],
        if (kicker.isNotEmpty) ...[
          Text(kicker.toUpperCase(),
              textAlign: TextAlign.center,
              style: WayFonts.mono(
                  size: 10, weight: FontWeight.w700, color: c.advice)),
          const SizedBox(height: 10),
        ],
        Text(title,
            textAlign: TextAlign.center,
            style: WayFonts.display(size: 26, color: c.ink)),
        const SizedBox(height: 14),
        Text(body,
            textAlign: TextAlign.center,
            style: WayFonts.ui(size: 14.5, color: c.inkSoft, height: 1.5)),
        const Spacer(flex: 3),
        primary,
        if (secondary != null) ...[
          const SizedBox(height: 8),
          secondary!,
        ],
      ],
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({required this.c, required this.option, required this.onTap});

  final WayColors c;
  final _PickOption option;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(taskIcon(option.icon), color: c.accent, size: 23),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(option.label,
                        style: WayFonts.ui(
                            size: 15,
                            weight: FontWeight.w700,
                            color: c.ink)),
                    if (option.sub.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(option.sub,
                          style: WayFonts.ui(size: 12, color: c.inkFaint)),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.inkFaint, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  const _Btn(this.label, this.onTap, {this.ghost = false});

  final String label;
  final VoidCallback? onTap;
  final bool ghost;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: ghost ? Colors.transparent : c.accent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            border: Border.all(color: ghost ? c.line : c.accent),
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: WayFonts.ui(
              size: 15,
              weight: FontWeight.w800,
              color: ghost ? c.ink : c.accentInk,
            ),
          ),
        ),
      ),
    );
  }
}
