import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/fx/fx_controller.dart';
import 'package:way/fx/fx_overlays.dart';
import 'package:way/l10n/share_strings.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/models.dart';
import 'package:way/models/share_moment.dart';
import 'package:way/models/trend.dart';
import 'package:way/screens/goals_screen.dart';
import 'package:way/screens/habit_trend_screen.dart';
import 'package:way/screens/home_screen.dart';
import 'package:way/screens/share_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/share_card.dart';

const _secret = 'Niente sigarette';

Task _task(String id, {String? name, TaskKind kind = TaskKind.complete}) =>
    Task(
      id: id,
      name: name ?? id,
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: kind,
      reward: RewardCurve.linear,
      target: 1,
      period: DomainPeriod.daily,
      level: 2,
      startMin: 0,
      endMin: 24 * 60,
      createdOn: Dates.addDays(Dates.today(), -60),
    );

String _k(int ago) => Dates.key(Dates.addDays(Dates.today(), -ago));

/// Task fatte negli ultimi [run] giorni, oggi compreso.
AppData _data(List<Task> tasks, {int run = 5}) => buildEmptyData().copyWith(
      onboarding: OnboardingState.finished,
      tasks: tasks,
      coreIds: [for (final t in tasks) t.id],
      presentDays: {for (var i = 40; i >= 0; i--) _k(i)},
      log: {
        for (var i = 0; i < run; i++) _k(i): {for (final t in tasks) t.id: 1.0},
      },
    );

const _s = S(AppLang.it);

/// Tutto cio' che finisce nell'immagine e nel testo senza dire "mostra".
String _public(ShareMoment m) => [
      m.eyebrow,
      m.titleFor(showPrivate: false),
      m.hero,
      m.unit,
      for (final (v, l) in m.statsFor(showPrivate: false)) '$v $l',
      m.caption(_s, showPrivate: false),
    ].join(' | ');

Future<ProviderContainer> _container(AppData data) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider
        .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: data)),
  ]);
}

Widget _wrap(ProviderContainer c, Widget child, [AppLang lang = AppLang.it]) =>
    UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: S(lang),
        child: MaterialApp(theme: WayTheme.build(), home: child),
      ),
    );

void _phone(WidgetTester t, [Size size = const Size(1080, 2340)]) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

// Font veri: con quello di test il testo e' molto piu' largo e sborda.
Future<void> _loadFonts() async {
  final byFamily = <String, FontLoader>{};
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!name.endsWith('.ttf')) continue;
    (byFamily[name.split('-').first] ??= FontLoader(name.split('-').first))
        .addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  for (final l in byFamily.values) {
    await l.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  group('quando si puo\' condividere', () {
    test('la giornata solo al 100%', () {
      final a = _task('a'), b = _task('b');
      final full = _data([a, b]);
      expect(full.shareDay(_s)!.stats.first, ('2/2', 'abitudini'));
      final half = full.copyWith(log: {
        ...full.log,
        _k(0): {'a': 1.0},
      });
      expect(half.shareDay(_s), isNull);
      expect(_data([a], run: 0).shareDay(_s), isNull);
    });

    test('la serie da tre in su', () {
      final a = _task('a');
      expect(_data([a], run: 2).shareStreak(_s, a), isNull);
      final m = _data([a], run: 3).shareStreak(_s, a)!;
      expect(m.hero, '3');
      expect(m.kind, ShareKind.streak);
    });
  });

  group('privacy: i nomi non escono da soli', () {
    test('astinenza', () {
      final t = _task('x', name: _secret, kind: TaskKind.abstinence);
      final d = _data([t], run: 0);
      final m = d.shareStreak(_s, t)!;
      expect(m.kind, ShareKind.clean);
      expect(_public(m), isNot(contains(_secret)));
      // Nemmeno la parola che la tradirebbe.
      expect(_public(m).toLowerCase(), isNot(contains('pulit')));
      expect(m.titleFor(showPrivate: true), _secret);
    });

    test('giornata, serie e level up', () {
      final t = _task('x', name: _secret);
      final d = _data([t], run: 20);
      for (final m in [
        d.shareDay(_s)!,
        d.shareStreak(_s, t)!,
        ShareMoment.level(_s, t, 1),
      ]) {
        expect(_public(m), isNot(contains(_secret)), reason: m.kind.name);
      }
    });

    test('obiettivo: niente nome ne\' valori', () async {
      final c = await _container(_data([_task('a')]));
      final n = c.read(appProvider.notifier);
      final id = n.createGoal(
          name: 'Tornare in forma', unit: GoalUnit.kg, start: 91, target: 81);
      ShareMoment? m() =>
          c.read(appProvider).shareGoal(_s, c.read(appProvider).goalById(id)!);
      expect(m(), isNull); // ancora nessun progresso
      n.addGoalReading(id, 86);
      expect(m()!.hero, '50%');
      expect(m()!.title, _s.shareGoalOnWay);
      n.addGoalReading(id, 81);
      final done = m()!;
      expect(done.hero, '100%');
      expect(done.title, _s.shareGoalReached);
      final pub = _public(done);
      for (final leak in ['forma', '91', '81', 'kg']) {
        expect(pub, isNot(contains(leak)));
      }
      expect(done.statsFor(showPrivate: true).first, ('81', 'kg da 91'));
      c.dispose();
    });
  });

  test('il testo porta il link giusto per lingua', () {
    final m = ShareMoment.level(_s, _task('a'), 1);
    expect(m.caption(_s, showPrivate: false), endsWith('https://way-app.it/'));
    expect(m.caption(const S(AppLang.en), showPrivate: false),
        endsWith('https://way-app.it/en/'));
  });

  test('caselle della serie: fino al multiplo di 7, mai oltre 42', () {
    expect(const DotsArt(3).total, 7);
    expect(const DotsArt(7).total, 7);
    expect(const DotsArt(8).total, 14);
    expect(const DotsArt(200).total, 42);
    expect(const DotsArt(200).filled, 42);
  });

  testWidgets('ogni immagine si disegna in ogni lingua e stile',
      (tester) async {
    _phone(tester, const Size(1080, 1920));
    final long = _task('a', name: 'Allenamento lungo e molto impegnativo');
    final d = _data([long, _task('b')], run: 30);
    final c = await _container(d);
    for (final lang in AppLang.values) {
      final s = S(lang);
      for (final m in [
        d.shareDay(s)!,
        d.shareStreak(s, long)!,
        ShareMoment.level(s, long, 1),
      ]) {
        for (final style in ShareStyle.values) {
          await tester.pumpWidget(_wrap(
              c, ShareCard(moment: m, style: style, showPrivate: true), lang));
          expect(tester.takeException(), isNull,
              reason: '${m.kind.name} ${style.name} ${lang.name}');
        }
      }
    }
    c.dispose();
  });

  testWidgets('dal dettaglio all\'anteprima: il nome compare solo se acceso',
      (tester) async {
    _phone(tester);
    final t = _task('x', name: _secret, kind: TaskKind.abstinence);
    final c = await _container(_data([t], run: 0));
    await tester.pumpWidget(_wrap(
        c, const HabitTrendScreen(taskId: 'x', period: TrendPeriod.twoWeeks)));
    await tester.tap(find.byType(ShareIconButton));
    await tester.pumpAndSettle();
    expect(find.byType(ShareScreen), findsOneWidget);
    final inCard = find.descendant(
        of: find.byType(ShareCard), matching: find.text(_secret));
    expect(inCard, findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(inCard, findsOneWidget);
    ShareStyle style() =>
        tester.widget<ShareCard>(find.byType(ShareCard)).style;
    expect(style(), ShareStyle.scene); // lo stile iniziale
    expect(find.text('Foto'), findsNothing);
    await tester.tap(find.text('Neon'));
    await tester.pump();
    expect(style(), ShareStyle.neon);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Oggi: il tasto c\'e\' solo a giornata completata',
      (tester) async {
    _phone(tester);
    for (final (run, n) in [(5, 1), (0, 0)]) {
      final c = await _container(_data([_task('a')], run: run));
      await tester.pumpWidget(_wrap(
          c, Scaffold(key: ValueKey(run), body: HomeScreen(onOpenPlaces: () {}, onOpenTrend: () {}))));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SharePill), findsNWidgets(n));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }
  });

  testWidgets('obiettivo raggiunto: tasto accanto ad archivia o estendi',
      (tester) async {
    _phone(tester);
    final c = await _container(_data([_task('a')]));
    final n = c.read(appProvider.notifier);
    final id = n.createGoal(
        name: 'Corsa', unit: GoalUnit.distance, start: 2, target: 5);
    n.addGoalReading(id, 5);
    await tester.pumpWidget(_wrap(c, const Scaffold(body: GoalsScreen())));
    await tester.pump();
    await tester.tap(find.byType(ShareIconButton));
    await tester.pumpAndSettle();
    expect(find.byType(ShareScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('cartellino: con un risultato si puo\' toccare e resta di piu\'',
      (tester) async {
    final c = await _container(_data([_task('a')]));
    final fx = FxController();
    final m = ShareMoment.level(_s, _task('a'), 1);
    ShareMoment? shared;
    var below = 0;
    await tester.pumpWidget(_wrap(
      c,
      Scaffold(
        body: Stack(children: [
          Positioned.fill(child: GestureDetector(
              behavior: HitTestBehavior.opaque, onTap: () => below++)),
          AnimatedBuilder(
            animation: fx,
            builder: (_, __) => Stack(children: [
              RewardCardView(
                  card: fx.card,
                  onDismiss: fx.dismissCard,
                  onShare: (x) => shared = x),
            ]),
          ),
        ]),
      ),
    ));
    fx.showCard(const FxCard(
        kind: FxCardKind.level, eyebrow: 'e', title: 'senza', toLevel: 'LV2'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(tester.getCenter(find.text('senza')));
    expect(below, 1); // come prima: il tocco passa sotto
    expect(fx.card, isNull); // e intanto il cartellino si toglie
    await tester.pump(const Duration(seconds: 1));
    fx.showCard(FxCard(
        kind: FxCardKind.level,
        eyebrow: 'e',
        title: 'con',
        toLevel: 'LV2',
        share: m));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2)); // piu' dei 2,2 s normali
    await tester.tap(find.text('Condividi'));
    expect(shared, m);
    expect(below, 1);
    expect(fx.card, isNotNull); // premere il tasto non conta come "fuori"
    await tester.pump(const Duration(seconds: 1));
    expect(fx.card, isNull); // si chiude da solo entro 4 secondi

    // Un tocco sullo sfondo lo chiude subito, senza arrivare a cio' che copre.
    shared = null;
    fx.showCard(FxCard(
        kind: FxCardKind.level,
        eyebrow: 'e',
        title: 'fuori',
        toLevel: 'LV2',
        share: m));
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    expect(fx.card, isNull);
    expect(find.text('fuori'), findsNothing);
    expect(below, 1);
    expect(shared, isNull);
    await tester.tapAt(const Offset(20, 20));
    expect(below, 2); // chiuso il cartellino, lo sfondo torna toccabile
    await tester.pumpWidget(const SizedBox());
    fx.dispose();
  });

  testWidgets('cartellino mai comparso: la chiusura non da\' errori',
      (tester) async {
    final c = await _container(_data([_task('a')]));
    await tester.pumpWidget(
        _wrap(c, const Stack(children: [RewardCardView(card: null)])));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
