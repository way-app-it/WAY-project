import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/day_cache.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/goal_priority.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/models.dart';
import 'package:way/screens/goals_screen.dart';
import 'package:way/screens/trend_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/day_chart.dart';
import 'package:way/widgets/trend_parts.dart';

// Priorita': come si dividono nel tempo i punti fra gli obiettivi.

DateTime _d(int ago) => Dates.addDays(Dates.today(), -ago);

Task _task(String id) => Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      startMin: 0,
      endMin: 23 * 60 + 59,
      createdOn: _d(120),
    );

Goal _goal(String id, List<String> tasks,
        {int age = 80,
        GoalStatus status = GoalStatus.active,
        int? reachedAgo}) =>
    Goal(
      id: id,
      name: 'Obiettivo $id',
      unit: GoalUnit.custom,
      start: 0,
      target: 100,
      createdOn: _d(age),
      taskIds: tasks,
      status: status,
      reachedOn: reachedAgo == null ? null : Dates.key(_d(reachedAgo)),
    );

/// [done]: la task e' stata fatta [ago] giorni fa.
AppData _data(List<Goal> goals, bool Function(String id, int ago) done,
    {int days = 80, int tasks = 3, bool Function(int ago)? present}) {
  final list = [for (var i = 0; i < tasks; i++) _task('t$i')];
  final on = [
    for (var i = 0; i <= days; i++)
      if (present?.call(i) ?? true) i
  ];
  return buildEmptyData().copyWith(
    onboarding: OnboardingState.finished,
    tasks: list,
    coreIds: [for (final t in list) t.id],
    log: {
      for (final i in on)
        Dates.key(_d(i)): {
          for (final t in list) t.id: done(t.id, i) ? 1.0 : 0.0,
        },
    },
    presentDays: {for (final i in on) Dates.key(_d(i))},
    goals: goals,
  );
}

/// t0 solo negli ultimi 30 giorni, t1 solo prima, t2 un giorno su due.
bool _shift(String id, int ago) => switch (id) {
      't0' => ago < 30,
      't1' => ago >= 30,
      _ => ago.isEven,
    };

final _three = [
  _goal('A', ['t0']),
  _goal('B', ['t1']),
  _goal('C', ['t2']),
];

Future<void> _pump(WidgetTester tester, AppData d,
    {AppLang lang = AppLang.it, Size size = const Size(1170, 4200)}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider
        .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: d)),
  ]);
  addTearDown(c.dispose);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(
    key: UniqueKey(),
    container: c,
    child: L10nScope(
      strings: S(lang),
      child: MaterialApp(
          theme: WayTheme.build(), home: const Scaffold(body: TrendScreen())),
    ),
  ));
  await tester.pump();
  await tester.tap(find.text(S(lang).chartPriority));
  await tester.pumpAndSettle();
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
  setUpAll(_loadFonts);
  setUp(DayStatCache.clear);

  group('quote', () {
    test('sono la parte dei punti di ogni obiettivo, e sommano a 1', () {
      final d = _data(_three, _shift);
      final p = d.goalPriorities(Dates.today());
      expect([for (final g in p.goals) g!.id], ['A', 'B', 'C']);
      final q = p.sharesBetween(_d(10), _d(4))!;
      final pts = [
        for (final g in d.goals)
          [for (var i = 4; i <= 10; i++) d.goalPointsOn(g, _d(i)) ?? 0]
              .fold<double>(0, (a, b) => a + b),
      ];
      final total = pts.reduce((a, b) => a + b);
      for (var i = 0; i < 3; i++) {
        expect(q[i], closeTo(pts[i] / total, 1e-9));
      }
      expect(q[1], 0);
      expect(q.reduce((a, b) => a + b), closeTo(1, 1e-9));
      // Un giorno guarda la settimana che finisce con lui.
      expect(p.sharesOn(_d(4)), q);
    });

    test('un giorno senza dati non ha priorita\'', () {
      final p = _data(_three, _shift, present: (i) => i != 5)
          .goalPriorities(Dates.today());
      expect(p.sharesOn(_d(5)), isNull);
      expect(p.sharesOn(_d(4)), isNotNull);
    });

    test('contano solo i giorni in cui l\'obiettivo era vivo', () {
      final p = _data([
        _goal('A', ['t0']),
        _goal('nuovo', ['t0'], age: 5),
        _goal('fatto', ['t0'], status: GoalStatus.reached, reachedAgo: 20),
        _goal('tolto', ['t0'], status: GoalStatus.archived),
      ], (_, __) => true)
          .goalPriorities(Dates.today());
      expect([for (final g in p.goals) g!.id], ['A', 'nuovo', 'fatto']);
      expect(p.sharesBetween(_d(12), _d(8)), [1, 0, 0]);
      expect(p.sharesBetween(_d(3), _d(1)), [.5, .5, 0]);
      expect(p.sharesBetween(_d(30), _d(25)), [.5, 0, .5]);
    });

    test('oltre otto obiettivi, quelli con meno punti si sommano', () {
      final p = _data([
        for (var i = 0; i < 10; i++) _goal('$i', ['t$i']),
      ], (id, ago) => ago % 11 <= int.parse(id.substring(1)), tasks: 10)
          .goalPriorities(Dates.today());
      expect([for (final g in p.goals) g?.id],
          ['3', '4', '5', '6', '7', '8', '9', null]);
      expect(p.sharesOn(_d(0))!.reduce((a, b) => a + b), closeTo(1, 1e-9));
    });

    test('senza obiettivi o senza punti e\' vuoto', () {
      expect(_data([], _shift).goalPriorities(Dates.today()).isEmpty, isTrue);
      expect(
          _data(_three, (_, __) => false)
              .goalPriorities(Dates.today())
              .isEmpty,
          isTrue);
    });
  });

  group('in Trend', () {
    final chart = find.byType(ScrollDayChart);
    List<String> shown(WidgetTester t) => [
          for (final l in t.widget<ScrollDayChart>(chart).layers!)
            if (l.visible) l.label,
        ];
    List<String> rows(WidgetTester t) =>
        [for (final r in t.widgetList<BarRow>(find.byType(BarRow))) r.label];

    testWidgets('solo chi fa punti nei giorni a schermo, anche scorrendo',
        (tester) async {
      await _pump(tester, _data(_three, _shift));
      expect(shown(tester), ['Obiettivo A', 'Obiettivo C']);
      expect(rows(tester), ['Obiettivo A', 'Obiettivo C']);
      final colorA = tester.widget<ScrollDayChart>(chart).layers![0].color;
      for (var i = 0; i < 6; i++) {
        await tester.timedDrag(
            chart, const Offset(300, 0), const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }
      expect(shown(tester), ['Obiettivo B', 'Obiettivo C']);
      expect(rows(tester).toSet(), {'Obiettivo B', 'Obiettivo C'});
      expect(tester.widget<ScrollDayChart>(chart).layers![0].color, colorA);
    });

    testWidgets('grana, tocco e ritorno agli altri grafici', (tester) async {
      const s = S(AppLang.it);
      await _pump(tester, _data(_three, _shift));
      for (final g in [s.grainThreeDays, s.grainWeek, s.grainDay]) {
        await tester.tap(find.text(g));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getCenter(chart));
        await tester.pumpAndSettle();
      }
      for (final m in [s.chartBonus, s.chartPriority, s.chartPointsBonus]) {
        await tester.tap(find.text(m));
        await tester.pumpAndSettle();
      }
      expect(tester.widget<ScrollDayChart>(chart).layers, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('scorrendo, l\'anello di oggi esce dal grafico',
        (tester) async {
      await _pump(tester, _data(_three, _shift));
      final paint =
          find.descendant(of: chart, matching: find.byType(CustomPaint)).last;
      // Due curve, un anello (fondo e bordo) ciascuna.
      expect(tester.renderObject(paint),
          paintsExactlyCountTimes(#drawCircle, 4));
      for (var i = 0; i < 2; i++) {
        await tester.timedDrag(
            chart, const Offset(300, 0), const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }
      expect(tester.renderObject(paint),
          paintsExactlyCountTimes(#drawCircle, 0));
    });

    testWidgets('una riga apre il suo obiettivo', (tester) async {
      await _pump(tester, _data(_three, _shift));
      await tester.tap(find.byType(BarRow).last);
      await tester.pumpAndSettle();
      expect(tester.widget<GoalPage>(find.byType(GoalPage)).goalId, 'C');
    });

    testWidgets('senza punti lo dice, e si puo\' cambiare grafico',
        (tester) async {
      for (final lang in AppLang.values) {
        await _pump(tester, _data([], _shift), lang: lang,
            size: const Size(960, 4200));
        expect(find.text(S(lang).priorityEmptyTitle), findsOneWidget);
        await tester.tap(find.text(S(lang).chartPointsBonus));
        await tester.pumpAndSettle();
        expect(chart, findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('un solo giorno di dati e un solo obiettivo', (tester) async {
      await _pump(tester,
          _data([_goal('A', ['t0'], age: 0)], (_, __) => true, days: 0));
      expect(find.text('100%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
