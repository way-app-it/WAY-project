import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/day_rating.dart';
import 'package:way/models/models.dart';
import 'package:way/models/trend.dart';
import 'package:way/screens/habit_trend_screen.dart';
import 'package:way/screens/shell.dart';
import 'package:way/screens/trend_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/day_chart.dart';
import 'package:way/widgets/run_chart.dart';
import 'package:way/widgets/rust_bonus_card.dart';
import 'package:way/widgets/trend_parts.dart';

DateTime _ago(int n) => Dates.addDays(Dates.today(), -n);

Task _task(String id, TaskKind kind,
        {double target = 10,
        int age = 60,
        String? variantOf,
        int tau = 14}) =>
    Task(
      id: id,
      name: id,
      iconKey: 'book',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: kind,
      reward: RewardCurve.linear,
      target: target,
      level: 1,
      tau: tau,
      createdOn: _ago(age),
      streakSince: _ago(age),
      variantOf: variantOf,
    );

/// Un ambiente con [tasks] e il log dato da [value] (giorni fa -> valore).
AppData _data(List<Task> tasks, double Function(Task, int ago) value,
        {int days = 60, Map<String, String> placeLast = const {}}) =>
    buildEmptyData().copyWith(
      onboarding: OnboardingState.finished,
      tasks: tasks,
      coreIds: [for (final t in tasks) t.id],
      places: const [
        Place(id: 'casa', name: 'Casa', glyphKey: 'home', description: '',
            useCore: true, taskIds: []),
        Place(id: 'uff', name: 'Ufficio', glyphKey: 'building',
            description: '', useCore: true, taskIds: []),
      ],
      activePlaceId: 'casa',
      placeLast: placeLast,
      log: {
        for (var i = days; i >= 0; i--)
          Dates.key(_ago(i)): {for (final t in tasks) t.id: value(t, i)},
      },
    );

HabitTrend _one(AppData d, [TrendPeriod p = TrendPeriod.twoWeeks]) =>
    d.habitTrends(p, Dates.today()).single;

Future<ProviderContainer> _container(AppData data) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider
        .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: data)),
  ]);
  addTearDown(c.dispose);
  return c;
}

Future<void> _pump(WidgetTester tester, ProviderContainer c, Widget child,
    {AppLang lang = AppLang.it, Size size = const Size(1170, 2532)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(
    key: UniqueKey(),
    container: c,
    child: L10nScope(
      strings: S(lang),
      child: MaterialApp(theme: WayTheme.build(), home: Scaffold(body: child)),
    ),
  ));
  await tester.pump();
}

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
  group('apportion', () {
    test('gli interi sommano sempre al totale', () {
      expect(apportion(22, [1, 1, 1]), [8, 7, 7]);
      expect(apportion(3, [.5, .3, .1, .1]).fold(0, (a, b) => a + b), 3);
      expect(apportion(0, [1, 2]), [0, 0]);
      expect(apportion(5, []), isEmpty);
    });
  });

  group('periodo', () {
    test('oggi non entra nella media, il confronto e\' col periodo prima', () {
      final t = _task('a', TaskKind.measure);
      final d = _data([t], (_, i) => i == 0 ? 0 : (i <= 13 ? 20 : 10));
      final h = _one(d);
      expect(h.compare.now, 20);
      expect(h.compare.before, 10);
      expect(h.status, HabitStatus.growing);
    });

    test('senza storico prima non c\'e\' confronto', () {
      final t = _task('a', TaskKind.measure, age: 5);
      final d = _data([t], (_, i) => 10, days: 5);
      expect(_one(d).compare.before, isNull);
      expect(_one(d).status, HabitStatus.fresh);
      expect(d.trendWindow(TrendPeriod.all, Dates.today()).prevFrom, isNull);
    });

    test('"Tutto" si confronta col primo mese', () {
      final t = _task('a', TaskKind.measure, age: 99);
      final d = _data([t], (_, i) => i >= 70 ? 10 : 30, days: 99);
      final w = d.trendWindow(TrendPeriod.all, Dates.today());
      expect(w.from, _ago(99));
      expect(w.prevTo, _ago(70));
      expect(_one(d, TrendPeriod.all).compare.before, 10);
    });

    test('i giorni assenti sono neutri', () {
      final t = _task('a', TaskKind.complete);
      var d = _data([t], (_, i) => 1);
      d = d.copyWith(log: {...d.log}..remove(Dates.key(_ago(3))));
      expect(_one(d).compare.now, 1);
    });
  });

  group('abitudini', () {
    test('chi pesa sul bonus per la ruggine e\' da recuperare', () {
      final t = _task('a', TaskKind.complete);
      final d = _data([t.copyWith(rust: .6)], (_, i) => i < 5 ? 0 : 1);
      expect(_one(d).status, HabitStatus.recover);
    });

    test('le varianti sono una riga sola', () {
      final a = _task('a', TaskKind.complete);
      final b = _task('b', TaskKind.complete, variantOf: 'a');
      final d = _data([a, b], (t, i) => (t.id == 'a') == i.isEven ? 1 : 0);
      expect(_one(d).compare.now, 1);
    });

    test('un numero saltato dove non e\' in scope non conta come zero', () {
      final t = _task('a', TaskKind.measure);
      var d = _data([t], (_, i) => i == 4 ? 0 : 10);
      d = d.copyWith(scopeDays: {Dates.key(_ago(4)): const ['altro']});
      expect(_one(d).compare.now, 10);
    });

    test('serie passate di un\'astinenza', () {
      final t = _task('a', TaskKind.abstinence, age: 30);
      final d = _data([t], (_, i) => i == 10 || i == 25 ? 1 : 0, days: 30);
      final runs = d.pastRuns(t, Dates.today());
      expect(runs.map((r) => r.days), [14, 5]);
      expect(runs.first.end, _ago(11));
    });
  });

  test('medie per ambiente solo se ce n\'e\' piu\' di uno', () {
    final t = _task('a', TaskKind.measure);
    double v(Task _, int i) => i <= 5 ? 4 : 10;
    final today = Dates.today();
    Map<String, String> places(int office) => {
          for (var i = 1; i <= 60; i++)
            Dates.key(_ago(i)): i <= office ? 'uff' : 'casa',
        };
    final one = _data([t], v, placeLast: places(0));
    final two = _data([t], v, placeLast: places(5));
    List<EnvAverage> of(AppData d) => d.envAverages(
        d.trendWindow(TrendPeriod.twoWeeks, today),
        today,
        (x) => d.habitValueOn([t], x));
    expect(of(one), isEmpty);
    expect(of(two).map((e) => (e.name, e.value, e.days)),
        [('Casa', 10.0, 8), ('Ufficio', 4.0, 5)]);
  });

  test('le parti del bonus sommano ai totali mostrati', () {
    final seed = buildProxyData();
    final d = seed.copyWith(tasks: [
      for (final t in seed.tasks)
        t.copyWith(rust: t.id == 'task-socialita' ? .6 : t.rust),
    ]);
    final b = d.bonusBreakdown(Dates.today());
    int sum(List<BonusPart> l) => l.fold(0, (a, e) => a + e.value);
    expect(b.earned, greaterThan(0));
    expect(sum(b.carriers), b.earned);
    expect(sum(b.brakes), b.rustPct);
    expect(b.brakes, isNotEmpty);
  });

  group('la ruggine e\' una percentuale del bonus', () {
    // Una task porta il bonus con [run] di fila, l'altra e' arrugginita.
    BonusBreakdown of(int run, {double rust = .6}) {
      final good = _task('good', TaskKind.complete);
      final rusty = _task('rusty', TaskKind.complete).copyWith(rust: rust);
      return _data([good, rusty],
              (t, i) => t.id == 'good' && i <= run ? 1 : 0)
          .bonusBreakdown(Dates.today());
    }

    test('non cambia quando il bonus cresce', () {
      final short = of(8), long = of(25);
      expect(short.earned, greaterThan(0));
      expect(long.earned, greaterThan(short.earned));
      expect(long.brakes.single.value, short.brakes.single.value);
      expect(rustPartLabel(long, long.brakes.single),
          '−${long.brakes.single.value}%');
    });

    test('si legge anche senza bonus', () {
      final b = of(-1);
      expect(b.earned, 0);
      expect(b.brakes, isNotEmpty);
      expect(b.brakes.first.value, greaterThan(0));
    });

    test('meno dell\'1% non e\' zero, e non si legge mai "−0"', () {
      final t = _task('a', TaskKind.complete);
      BonusBreakdown b(double loss) => BonusBreakdown(
          active: 5, paused: 0, rustLoss: loss, carriers: const [],
          brakes: [BonusPart(t, (loss * 100).round())]);
      expect(rustPartLabel(b(.004), b(.004).brakes.single), '<1%');
      expect(rustPartLabel(b(0), b(0).brakes.single), '0%');
    });
  });

  group('cambio di livello del grafico', () {
    late (int, int) seen;
    final points = [
      for (var i = 0; i < 400; i++)
        DayPoint(DateTime(2025, 1, 1 + i), 10.0 + i % 7),
    ];
    Future<void> show(WidgetTester tester, int level,
            {bool still = false, List<DayPoint>? pts}) =>
        tester.pumpWidget(ProviderScope(
          child: MaterialApp(
            theme: WayTheme.build(),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: 320,
                    child: ScrollDayChart(
                      points: pts ?? points,
                      level: level,
                      steady: true,
                      onWindowChanged: (a, b) => seen = (a, b),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ));
    double mid((int, int) w) => (w.$1 + w.$2) / 2;

    testWidgets('da oggi resta su oggi, con 20 punti', (tester) async {
      await show(tester, 1);
      await tester.pumpAndSettle();
      expect(seen, (380, 399));
      await show(tester, 3);
      // La finestra d'arrivo e' comunicata subito, non a ogni fotogramma.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(seen, (340, 399));
      await tester.pumpAndSettle();
      expect(seen, (340, 399));
      await show(tester, 7);
      await tester.pumpAndSettle();
      expect(seen, (260, 399));
    });

    testWidgets('scorso nel passato, la data al centro resta ferma',
        (tester) async {
      await show(tester, 1);
      await tester.pumpAndSettle();
      for (var i = 0; i < 12; i++) {
        await tester.timedDrag(find.byType(ScrollDayChart),
            const Offset(250, 0), const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }
      final start = seen;
      expect(start.$2, lessThan(260));
      await show(tester, 3);
      await tester.pumpAndSettle();
      expect(mid(seen), closeTo(mid(start), 2));
      // Avanti e indietro, anche a meta' strada, ritrova la stessa vista.
      await show(tester, 7);
      await tester.pump(const Duration(milliseconds: 200));
      await show(tester, 3);
      await tester.pump(const Duration(milliseconds: 90));
      await show(tester, 1);
      await tester.pumpAndSettle();
      expect(seen, start);
      expect(tester.takeException(), isNull);
    });

    testWidgets('senza animazioni il livello cambia subito', (tester) async {
      await show(tester, 1, still: true);
      await show(tester, 7, still: true);
      await tester.pump();
      expect(seen, (260, 399));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('storico corto: si vede tutto a ogni livello',
        (tester) async {
      for (final n in [1, 2, 12]) {
        for (final l in [1, 3, 7]) {
          await show(tester, l, pts: points.sublist(0, n));
          await tester.pumpAndSettle();
          expect(seen, (0, n - 1));
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  testWidgets('Andamento si costruisce a ogni livello e lingua',
      (tester) async {
    final c = await _container(buildProxyData());
    for (final lang in AppLang.values) {
      await _pump(tester, c, const TrendScreen(),
          lang: lang, size: const Size(960, 9000));
      final s = S(lang);
      for (final g in TrendGrain.values) {
        await tester.tap(find.text(GrainPicker.label(s, g)).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byWidgetPredicate(
          (w) => w is InfoButton && w.title == s.chartHowTo));
      await tester.pumpAndSettle();
      expect(find.text(s.guideEnv), findsOneWidget);
      expect(find.text(s.chartLegendBody), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.textContaining(s.pointsToday), findsOneWidget);
      await tester.tap(find.text(s.chartBonus));
      await tester.pumpAndSettle();
      expect(find.textContaining(s.bonusOfToday), findsOneWidget);
      await tester.tap(find.text(s.chartPointsBonus));
      await tester.pumpAndSettle();
      expect(find.textContaining(s.pointsToday), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Andamento senza dati', (tester) async {
    await _pump(
        tester,
        await _container(
            buildEmptyData().copyWith(onboarding: OnboardingState.finished)),
        const TrendScreen(), size: const Size(960, 6000));
    const s = S(AppLang.it);
    expect(find.text(s.trendEmptyTitle), findsOneWidget);
    expect(find.text(s.noHabitsTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('da una riga si apre il dettaglio sulle ultime due settimane',
      (tester) async {
    await _pump(
        tester, await _container(buildProxyData()), const TrendScreen(),
        size: const Size(1170, 9000));
    await tester.tap(find.text('3 giorni'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lettura').last);
    await tester.pumpAndSettle();
    final detail =
        tester.widget<HabitTrendScreen>(find.byType(HabitTrendScreen));
    expect(detail.period, TrendPeriod.twoWeeks);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('dettaglio di ogni task della demo', (tester) async {
    final data = buildProxyData();
    final c = await _container(data);
    for (final lang in AppLang.values) {
      for (final t in data.tasks) {
        await _pump(tester, c,
            HabitTrendScreen(taskId: t.id, period: TrendPeriod.all),
            lang: lang, size: const Size(960, 6000));
        expect(tester.takeException(), isNull, reason: '${t.name} $lang');
        expect(find.text(S(lang).onTodayBonus), findsOneWidget);
      }
    }
    await tester.pump(const Duration(seconds: 3));
  });

  group('grafico di Trend', () {
    setUpAll(_loadFonts);
    // Punti diversi ogni giorno, per 100 giorni.
    AppData long() => _data([
          for (var i = 0; i < 3; i++) _task('t$i', TaskKind.complete, age: 100),
        ], (t, i) => (i + t.id.codeUnitAt(1)) % 3 == 0 ? 0 : 1, days: 100);
    final chart = find.byType(ScrollDayChart);
    final back = find.descendant(
        of: chart, matching: find.text(const S(AppLang.it).backToToday));
    List<DayPoint> points(WidgetTester t) =>
        t.widget<ScrollDayChart>(chart).points;

    Future<void> scrollBack(WidgetTester tester) async {
      await tester.timedDrag(
          chart, const Offset(250, 0), const Duration(seconds: 1));
      // Non pumpAndSettle: nella Shell la card di festa si anima di continuo.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('la media c\'e\' per ogni giorno dopo la prima settimana',
        (tester) async {
      await _pump(tester, await _container(long()), const TrendScreen());
      await tester.pumpAndSettle();
      final pts = points(tester);
      expect(pts.take(kReferenceMinDays).every((p) => p.guide == null), isTrue);
      expect(pts.skip(kReferenceMinDays).every((p) => p.guide != null), isTrue);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('scorrendo si valuta il giorno a destra, non piu\' oggi',
        (tester) async {
      const s = S(AppLang.it);
      await _pump(tester, await _container(long()), const TrendScreen());
      await tester.pumpAndSettle();
      expect(find.textContaining(s.pointsToday), findsOneWidget);
      await scrollBack(tester);
      expect(find.textContaining(s.pointsToday), findsNothing);
      final range = tester
          .widgetList<Text>(find.descendant(of: chart, matching: find.byType(Text)))
          .map((t) => t.data ?? '')
          .firstWhere((t) => t.contains(' – '));
      final day = range.split(' – ').last.split(' ').take(2).join(' ');
      expect(find.textContaining(s.pointsOnDay(day)), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('riaprendo Trend si torna su oggi', (tester) async {
      await _pump(tester, await _container(long()), const Shell());
      await tester.pump(const Duration(seconds: 5));
      final shell = tester.state<ShellState>(find.byType(Shell));
      Future<void> go(int i) async {
        shell.goTo(i);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }

      await go(3);
      expect(back, findsNothing);
      await scrollBack(tester);
      expect(back, findsOneWidget);
      // Uno sguardo alla scheda accanto senza uscire non perde la posizione.
      await go(3);
      expect(back, findsOneWidget);
      for (final other in [2, 0]) {
        await go(other);
        await go(3);
        expect(chart, findsOneWidget);
        expect(back, findsNothing);
        await scrollBack(tester);
        expect(back, findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('dettaglio che scorre nel passato', () {
    setUpAll(_loadFonts);
    const s = S(AppLang.it);
    String range(WidgetTester t, Finder chart) => t
        .widgetList<Text>(
            find.descendant(of: chart, matching: find.byType(Text)))
        .map((w) => w.data ?? '')
        .firstWhere((w) => w.contains(' – '));
    String day(int ago) => trendDay(s, _ago(ago));

    testWidgets('numero: due settimane alla volta, la media segue',
        (tester) async {
      final t = _task('a', TaskKind.measure, age: 100);
      // Ultime due settimane 20, prima 10.
      final c = await _container(
          _data([t], (_, i) => i <= 13 ? 20 : 10, days: 100));
      await _pump(tester, c,
          const HabitTrendScreen(taskId: 'a', period: TrendPeriod.twoWeeks));
      await tester.pumpAndSettle();
      final chart = find.byType(ScrollDayChart);
      String big() => tester
          .widget<BigNumber>(find.byType(BigNumber))
          .value;
      expect(range(tester, chart), startsWith(day(13)));
      expect(big(), '20');
      for (var i = 0; i < 2; i++) {
        await tester.timedDrag(
            chart, const Offset(250, 0), const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }
      expect(big(), '10');
      expect(find.textContaining(s.trendSame), findsOneWidget);
      await tester.tap(find.text(s.backToToday));
      await tester.pumpAndSettle();
      expect(big(), '20');
      expect(range(tester, chart), startsWith(day(13)));

      // Cambiando periodo si riparte da oggi; "Tutto" non ha altro passato.
      await tester.timedDrag(
          chart, const Offset(250, 0), const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.periodThreeMonths));
      await tester.pumpAndSettle();
      expect(find.text(s.backToToday), findsNothing);
      await tester.tap(find.text(s.periodAll));
      await tester.pumpAndSettle();
      await tester.timedDrag(
          chart, const Offset(250, 0), const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text(s.backToToday), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('numero fermo da settimane: si vedono gli ultimi giorni',
        (tester) async {
      final t = _task('a', TaskKind.measure, age: 100);
      final d = _data([t], (_, i) => 10, days: 100);
      final c = await _container(d.copyWith(log: {
        for (final e in d.log.entries)
          if (e.key.compareTo(Dates.key(_ago(20))) < 0) e.key: e.value,
      }));
      await _pump(tester, c,
          const HabitTrendScreen(taskId: 'a', period: TrendPeriod.twoWeeks));
      await tester.pumpAndSettle();
      // Oggi e' aperto, a zero; prima di lui gli ultimi sei con un valore.
      expect(range(tester, find.byType(ScrollDayChart)),
          startsWith(day(26)));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('astinenza: si torna alle serie passate e si legge un giorno',
        (tester) async {
      final t = _task('a', TaskKind.abstinence, age: 100, tau: 7)
          .copyWith(streakSince: _ago(100));
      final c = await _container(_data(
          [t], (_, i) => const [10, 25, 60].contains(i) ? 1 : 0,
          days: 100));
      await _pump(tester, c,
          const HabitTrendScreen(taskId: 'a', period: TrendPeriod.twoWeeks));
      await tester.pumpAndSettle();
      final chart = find.byType(RunChart);
      expect(find.text(s.backToToday), findsNothing);
      expect(range(tester, chart), endsWith(day(0)));
      for (var i = 0; i < 12; i++) {
        await tester.timedDrag(
            chart, const Offset(250, 0), const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }
      expect(range(tester, chart), startsWith(day(100)));
      await tester.tapAt(tester.getCenter(chart));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(s.backToToday));
      await tester.pumpAndSettle();
      expect(range(tester, chart), endsWith(day(0)));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('astinenza senza ricadute o appena nata: niente da scorrere',
        (tester) async {
      for (final age in [0, 5, 40]) {
        final t = _task('a', TaskKind.abstinence, age: age, tau: 7);
        final c = await _container(_data([t], (_, __) => 0, days: age));
        await _pump(tester, c,
            const HabitTrendScreen(taskId: 'a', period: TrendPeriod.twoWeeks));
        await tester.pumpAndSettle();
        final chart = find.byType(RunChart);
        await tester.timedDrag(
            chart, const Offset(200, 0), const Duration(seconds: 1));
        await tester.tapAt(tester.getCenter(chart));
        await tester.pumpAndSettle();
        expect(find.text(s.backToToday), findsNothing);
        expect(tester.takeException(), isNull);
      }
      await tester.pump(const Duration(seconds: 3));
    });
  });

  test('un negativo minuscolo non si legge "-0"', () {
    expect(trendNum(-0.04), '0');
    expect(trendNum(-0.0), '0');
    expect(trendNum(-1.25), isNot('-0'));
  });
}
