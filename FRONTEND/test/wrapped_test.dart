import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/models.dart';
import 'package:way/models/wrapped.dart';
import 'package:way/screens/wrapped_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

/// Il mese chiuso piu' recente.
WrappedPeriod lastMonth() {
  final t = Dates.today();
  return t.month == 1
      ? WrappedPeriod.month(t.year - 1, 12)
      : WrappedPeriod.month(t.year, t.month - 1);
}

/// Dati demo arricchiti: orari di chiusura, level up nel mese, un badge.
AppData richData() {
  var d = buildProxyData().copyWith(onboarding: OnboardingState.finished);
  final r = math.Random(3);
  final doneAt = <String, Map<String, int>>{};
  for (final e in d.log.entries) {
    doneAt[e.key] = {
      for (final id in e.value.keys)
        if ((e.value[id] ?? 0) > 0)
          id: r.nextDouble() < 0.7
              ? 6 * 60 + 30 + r.nextInt(200)
              : 12 * 60 + r.nextInt(600),
    };
  }
  final p = lastMonth();
  final mid = Dates.key(Dates.addDays(p.start, 12));
  final late = Dates.key(Dates.addDays(p.start, 22));
  final tasks = [
    for (final t in d.tasks)
      if (t.id == 'task-studio' || t.id == 'task-lettura')
        t.copyWith(levelHistory: [
          ...t.levelHistory,
          {...t.levelSnapshot(), 'until': t.id == 'task-studio' ? mid : late},
        ])
      else
        t,
  ];
  return d.copyWith(
    doneAt: doneAt,
    tasks: tasks,
    badges: {...d.badges, 'record:${Dates.key(p.start)}': mid},
  );
}

/// Una sola task quotidiana, chiusa ogni giorno tra [from] e [to].
AppData everyDay(DateTime from, DateTime to, {Set<DateTime> skip = const {}}) {
  final base = buildProxyData();
  final t = base.tasks.firstWhere((t) => t.kind == TaskKind.complete).copyWith(
      days: const [0, 1, 2, 3, 4, 5, 6],
      createdOn: from,
      levelHistory: const []);
  return buildEmptyData().copyWith(
    tasks: [t],
    coreIds: [t.id],
    onboarding: OnboardingState.finished,
    log: {
      for (var d = from; !d.isAfter(to); d = Dates.addDays(d, 1))
        if (!skip.contains(d)) Dates.key(d): {t.id: 1.0},
    },
  );
}

/// Statistiche scritte a mano, per provare i derivati.
WrappedStats stats({
  WrappedPeriod period = const WrappedPeriod.month(2026, 11),
  int present = 30,
  int counted = 30,
  double points = 0,
  List<int?> pcts = const [],
  List<int> minutes = const [],
  WrappedStats? prev,
}) =>
    WrappedStats(
      period: period,
      present: present,
      counted: counted,
      presentRun: present,
      presence: List.filled(counted, true),
      pcts: pcts,
      points: points,
      bonusPoints: 0,
      minutes: minutes,
      weekdayAvg: List.filled(7, null),
      tasks: const [],
      levelUps: const [],
      rust: const [],
      goals: const [],
      badges: const [],
      abstinence: const [],
      consistency: 1,
      push: 0,
      prev: prev,
    );

void main() {
  test('statistiche del mese chiuso e format sorteggiati', () {
    final d = richData();
    final p = lastMonth();
    final s = d.wrappedStats(p);
    expect(s.counted, p.days);
    expect(s.present, greaterThan(0));
    expect(s.points, greaterThan(0));
    expect(s.minutes, isNotEmpty);
    expect(s.levelUps.map((l) => l.task.id),
        containsAll(['task-studio', 'task-lettura']));
    expect(s.levelsGained, 2);
    expect(s.consistency, inInclusiveRange(0, 1));
    expect(s.push, inInclusiveRange(0, 1));

    final f = s.formats();
    expect(f.first, WrappedFormat.intro);
    expect(f[1], WrappedFormat.presence);
    expect(f.last, WrappedFormat.type);
    expect(f.length, lessThanOrEqualTo(3 + wrappedPoolPicks));
    for (final x in f) {
      expect(s.eligible(x), isTrue, reason: x.name);
    }
    // Stesso periodo, stesso sorteggio.
    expect(d.wrappedStats(p).formats(), f);
  });

  test('il sorteggio cambia da un mese all\'altro', () {
    final d = richData();
    final seen = <String>{};
    final p = lastMonth();
    final s = d.wrappedStats(p);
    for (var m = 1; m <= 12; m++) {
      final pool = [
        for (final f in WrappedFormat.values)
          if (s.eligible(f)) f,
      ]..shuffle(math.Random(wrappedSeed(WrappedPeriod.month(2026, m))));
      seen.add(pool.take(wrappedPoolPicks).map((e) => e.name).join(','));
    }
    expect(seen.length, greaterThan(6));
  });

  test('i mesi prima di iniziare a usare WAY non sono assenze', () {
    // Iniziato il 3 ottobre dell'anno scorso, presente ogni giorno.
    final y = Dates.today().year - 1;
    final from = DateTime(y, 10, 3);
    final d = everyDay(from, DateTime(y, 12, 31));
    final s = d.wrappedStats(WrappedPeriod.year(y));
    expect(s.trackedFrom, from);
    expect(s.counted, 90);
    expect(s.present, 90);
    expect(s.presenceShare, 1);
    // Prima di iniziare: fuori dal conto, non "assente".
    expect(s.presence.where((p) => p == false), isEmpty);
    expect(s.presence.length, WrappedPeriod.year(y).days);
    expect(s.firstIndex, s.presence.indexOf(true));
    // Il tipo non risente dei mesi vuoti.
    expect(s.consistency, closeTo(1, 1e-9));
    // Le due meta' dividono i giorni contati, non l'anno.
    expect(s.halves, isNotNull);

    // Anche il primo mese, iniziato a meta'.
    final oct = d.wrappedStats(WrappedPeriod.month(y, 10));
    expect(oct.trackedFrom, from);
    expect((oct.present, oct.counted), (29, 29));
    // Il mese dopo e' gia' un mese intero, e quello prima non si confronta.
    final nov = d.wrappedStats(WrappedPeriod.month(y, 11));
    expect(nov.trackedFrom, isNull);
    expect((nov.present, nov.counted), (30, 30));
    expect(oct.comparable, isNull);
  });

  test('un\'assenza dopo l\'inizio resta un\'assenza', () {
    final y = Dates.today().year - 1;
    final d = everyDay(DateTime(y, 11, 5), DateTime(y, 11, 30),
        skip: {DateTime(y, 11, 10), DateTime(y, 11, 11)});
    final s = d.wrappedStats(WrappedPeriod.month(y, 11));
    expect((s.present, s.counted), (24, 26));
    expect(s.presence.where((p) => p == false).length, 2);
  });

  test('due mesi pieni di durata diversa sono pari', () {
    final y = Dates.today().year - 1;
    final d = everyDay(DateTime(y, 1, 1), DateTime(y, 4, 30));
    // Aprile (30) contro marzo (31), marzo (31) contro febbraio (28).
    for (final m in [3, 4]) {
      final s = d.wrappedStats(WrappedPeriod.month(y, m));
      expect(s.counted, s.period.days);
      final presence =
          s.duels.firstWhere((x) => x.metric == WrappedMetric.presence);
      expect(presence.outcome, 0, reason: 'mese $m');
      expect(presence.now, 100);
    }
    // Stessi punti ogni giorno: un mese piu' lungo non ne "vince" di piu'.
    WrappedStats month(int days, double points) => stats(
        period: WrappedPeriod.month(y, days == 31 ? 10 : 11),
        present: days,
        counted: days,
        points: points,
        pcts: List.filled(days, 90));
    final a = stats(
        period: WrappedPeriod.month(y, 11),
        present: 30,
        counted: 30,
        points: 750,
        pcts: List.filled(30, 90),
        prev: month(31, 775));
    expect(a.duels.map((x) => x.outcome), everyElement(0));
  });

  test('i giorni del periodo non risentono dell\'ora legale', () {
    for (var m = 1; m <= 12; m++) {
      expect(WrappedPeriod.month(2026, m).days, Dates.daysInMonth(2026, m));
    }
    expect(const WrappedPeriod.year(2026).days, 365);
    expect(const WrappedPeriod.year(2028).days, 366);
  });

  test('l\'orologio non chiama diurno chi non lo e\'', () {
    List<int> closes(int morning, int day, int evening) => [
          ...List.filled(morning, 8 * 60),
          ...List.filled(day, 14 * 60),
          ...List.filled(evening, 21 * 60),
        ];
    String type(List<int> m) => stats(minutes: m).chronotype;
    expect(type(closes(9, 4, 7)), 'lark'); // 45 / 20 / 35
    expect(type(closes(4, 9, 7)), 'day');
    expect(type(closes(5, 6, 9)), 'owl');
  });

  test('pallino: nuovo finche\' non lo apri', () {
    final d = richData();
    final l = d.latestWrapped;
    expect(l, isNotNull);
    expect(d.wrappedNew, isTrue);
    final seen = d.copyWith(wrappedSeen: {l!.key});
    expect(seen.wrappedNew, isFalse);
    // Persistenza.
    final back = AppData.fromJson(seen.toJson());
    expect(back.wrappedSeen, contains(l.key));
  });

  test('niente Wrapped senza abbastanza presenza', () {
    final d = buildEmptyData();
    expect(d.latestWrapped, isNull);
    expect(d.wrappedNew, isFalse);
  });

  test('tipo WAY sui due assi', () {
    expect(WrappedStats.typeOf(0.9, 0.1), WayType.metronome);
    expect(WrappedStats.typeOf(0.9, 0.6), WayType.engine);
    expect(WrappedStats.typeOf(0.3, 0.6), WayType.spark);
    expect(WrappedStats.typeOf(0.3, 0.1), WayType.explorer);
  });

  testWidgets('ogni format si disegna e la storia avanza', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = richData();
    // Un obiettivo mosso nel mese, per la slide degli obiettivi.
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider
          .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: data)),
    ]);
    addTearDown(c.dispose);
    final n = c.read(appProvider.notifier);
    final p = lastMonth();
    final gid = n.createGoal(
        name: 'Peso', unit: GoalUnit.kg, customUnit: '', start: 82, target: 75);
    n.addGoalReading(gid, 81.5, day: Dates.addDays(p.start, 2));
    n.addGoalReading(gid, 79.6, day: Dates.addDays(p.start, 25));

    final s = c.read(appProvider).wrappedStats(p);
    final all = [
      for (final f in WrappedFormat.values)
        if (s.eligible(f)) f,
    ];
    for (final f in WrappedFormat.values) {
      if (!all.contains(f)) {
        debugPrint('format senza dati nel fixture: ${f.name}');
      }
    }
    for (final lang in AppLang.values) {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: L10nScope(
          strings: S(lang),
          child: MaterialApp(
            theme: WayTheme.build(),
            home: WrappedScreen(
                key: ValueKey(lang), period: p, formatsOverride: all),
          ),
        ),
      ));
      for (var i = 0; i < all.length; i++) {
        await tester.pump(const Duration(milliseconds: 2500));
        expect(tester.takeException(), isNull, reason: all[i].name);
        if (all[i] == WrappedFormat.quiz) {
          await tester.tap(find.byType(InkWell).first);
          await tester.pump(const Duration(milliseconds: 500));
        }
        // Tocco a destra: slide successiva.
        await tester.tapAt(const Offset(330, 500));
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    }
    expect(c.read(appProvider).wrappedSeen, contains(p.key));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  /// Monta il Wrapped del mese scorso con le slide [formats].
  Future<void> open(WidgetTester tester, List<WrappedFormat> formats,
      {AppLang lang = AppLang.it,
      MediaQueryData Function(MediaQueryData)? mq}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(
          Bootstrap(mode: PrototypeMode.zero, data: richData())),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: S(lang),
        child: MaterialApp(
          theme: WayTheme.build(),
          builder: (ctx, child) => MediaQuery(
              data: (mq ?? (m) => m)(MediaQuery.of(ctx)), child: child!),
          home: WrappedScreen(
              key: UniqueKey(), period: lastMonth(), formatsOverride: formats),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('schermo piccolo e testo grande: niente esce dalla slide',
      (tester) async {
    // Col font finto dei test ogni lettera e' un quadrato: l'ingombro vero si
    // misura solo coi font dell'app.
    await tester.runAsync(() async {
      for (final (family, prefix, weights) in [
        (
          'Manrope',
          'Manrope',
          ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']
        ),
        ('SpaceMono', 'SpaceMono', ['Regular', 'Bold']),
      ]) {
        final l = FontLoader(family);
        for (final w in weights) {
          l.addFont(File('assets/fonts/$prefix-$w.ttf')
              .readAsBytes()
              .then(ByteData.sublistView));
        }
        await l.load();
      }
    });
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = richData().wrappedStats(lastMonth());
    final all = [
      for (final f in WrappedFormat.values)
        if (s.eligible(f)) f,
    ];
    for (final lang in AppLang.values) {
      await open(tester, all,
          lang: lang,
          mq: (m) => m.copyWith(textScaler: const TextScaler.linear(1.6)));
      for (final f in all) {
        await tester.pump(const Duration(milliseconds: 2500));
        expect(tester.takeException(), isNull,
            reason: '${lang.code} ${f.name}');
        await tester.tapAt(const Offset(300, 120));
        await tester.pump();
      }
    }
  });

  testWidgets('la condivisione nasconde i nomi finche\' non li chiedi',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final name = richData().wrappedStats(lastMonth()).longestRun!.task.name;
    await open(tester, [WrappedFormat.taskStreak, WrappedFormat.type]);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byIcon(Icons.ios_share_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final sheet = find.byType(BottomSheet);
    Finder named() =>
        find.descendant(of: sheet, matching: find.textContaining(name));
    expect(sheet, findsOneWidget);
    expect(named(), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pump(const Duration(milliseconds: 500));
    expect(named(), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Col foglio aperto la storia resta ferma.
    await tester.pump(const Duration(seconds: 10));
    expect(sheet, findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('avanza da sola, ma non in pausa ne\' col lettore di schermo',
      (tester) async {
    const slides = [WrappedFormat.presence, WrappedFormat.type];
    final onType = find.text('Riguarda');
    Future<void> wait() async {
      await tester.pump(const Duration(seconds: 8));
      await tester.pump(const Duration(seconds: 2));
    }

    await open(tester, slides);
    await wait();
    expect(onType, findsOneWidget);

    await open(tester, slides);
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pump();
    await wait();
    expect(onType, findsNothing);

    await open(tester, slides,
        mq: (m) => m.copyWith(accessibleNavigation: true));
    await wait();
    expect(onType, findsNothing);
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
  });

  testWidgets('sezione del profilo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(
          Bootstrap(mode: PrototypeMode.zero, data: richData())),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: const S(AppLang.it),
        child: MaterialApp(
          theme: WayTheme.build(),
          home: const Scaffold(body: WrappedProfileSection()),
        ),
      ),
    ));
    await tester.pump();
    expect(find.textContaining('NUOVO'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });
}
