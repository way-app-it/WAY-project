import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/day_cache.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/screens/goals_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

// Obiettivi e varianti: un'abitudine compare una volta sola, coi punti di
// tutte le sue varianti; totale sulla card e grafico dei punti nel tempo.

DateTime _d(int ago) => Dates.addDays(Dates.today(), -ago);
String _k(int ago) => Dates.key(_d(ago));

Task _task(String id,
        {String? name,
        String? variantOf,
        TaskKind kind = TaskKind.complete,
        double target = 1,
        List<int> days = const [0, 1, 2, 3, 4, 5, 6]}) =>
    Task(
      id: id,
      name: name ?? id,
      iconKey: 'check',
      description: '',
      days: days,
      criteria: const [],
      kind: kind,
      reward: RewardCurve.linear,
      target: target,
      level: 0,
      startMin: 0,
      endMin: 23 * 60,
      createdOn: _d(90),
      variantOf: variantOf,
    );

Goal _goal(List<String> ids,
        {int age = 20,
        String? source,
        GoalUnit unit = GoalUnit.distance,
        GoalStatus status = GoalStatus.active,
        String? reachedOn}) =>
    Goal(
      id: 'g',
      name: 'Dieci km',
      unit: unit,
      start: 2,
      target: 100,
      createdOn: _d(age),
      taskIds: ids,
      sourceTaskId: source,
      status: status,
      reachedOn: reachedOn,
    );

/// 'a' nel nucleo, 'b' (variante di 'a') in ufficio.
AppData _data(List<Task> tasks, Goal g,
        {Map<String, Map<String, double>> log = const {},
        Map<String, List<String>> scope = const {}}) =>
    buildEmptyData().copyWith(
      onboarding: OnboardingState.finished,
      tasks: tasks,
      coreIds: [for (final t in tasks) if (t.id != 'b') t.id],
      places: const [
        Place(
            id: 'office',
            name: 'Ufficio',
            glyphKey: 'work',
            description: '',
            useCore: true,
            taskIds: ['b']),
      ],
      log: log,
      presentDays: {for (var i = 0; i <= 25; i++) _k(i)},
      scopeDays: scope,
      goals: [g],
    );

Future<ProviderContainer> _container(AppData d) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider
        .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: d)),
  ]);
  addTearDown(c.dispose);
  return c;
}

Widget _wrap(ProviderContainer c, Widget child) => UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: const S(AppLang.it),
        child:
            MaterialApp(theme: WayTheme.build(), home: Scaffold(body: child)),
      ),
    );

void main() {
  setUp(DayStatCache.clear);

  final a = _task('a', name: 'Correre');
  final b = _task('b', name: 'Correre in pausa', variantOf: 'a');
  final x = _task('x', name: 'Stretching');
  final log = {
    _k(3): {'a': 1.0},
    _k(2): {'b': 1.0},
    _k(1): {'a': 1.0, 'x': 1.0},
  };

  group('punti', () {
    test('una riga per abitudine, coi punti di tutte le varianti', () {
      for (final ids in [
        ['a', 'b', 'x'],
        ['b', 'x'],
        ['a', 'x']
      ]) {
        final g = _goal(ids);
        final d = _data([a, b, x], g, log: log);
        final rows = d.goalEnergy(g);
        expect(rows.map((r) => r.task.id), ['a', 'x']);
        expect(rows.first.points, greaterThan(rows.last.points));
        expect(rows.fold<double>(0, (s, r) => s + r.points),
            closeTo(d.goalPoints(g), 1e-9));
        // il grafico, sommato, da' lo stesso totale
        var chart = 0.0;
        for (var i = 0; i <= 20; i++) {
          chart += d.goalPointsOn(g, _d(i)) ?? 0;
        }
        expect(chart, closeTo(d.goalPoints(g), 1e-9));
        expect(d.alignmentOn(a), SabusScoring.alignmentK);
        expect(d.alignmentOn(b), SabusScoring.alignmentK);
      }
    });

    test('contano dalla creazione dell obiettivo fino al traguardo', () {
      final all = {for (var i = 0; i <= 25; i++) _k(i): {'x': 1.0}};
      final open = _goal(['x'], age: 9);
      final dOpen = _data([x], open, log: all);
      var n = 0;
      for (var i = 0; i <= 25; i++) {
        if (dOpen.goalPointsFrom(open).isAfter(_d(i))) continue;
        n++;
      }
      expect(n, 10);
      final done = _goal(['x'],
          age: 9, status: GoalStatus.reached, reachedOn: _k(5));
      final dDone = _data([x], done, log: all);
      expect(dDone.goalPoints(done), greaterThan(0));
      expect(dDone.goalPoints(done), lessThan(dOpen.goalPoints(open)));
    });

    test('archiviare una task non toglie i punti gia dati', () {
      final g = _goal(['a', 'x']);
      final before = _data([a, b, x], g, log: log).goalPoints(g);
      DayStatCache.clear();
      final d = _data([a, b, x.copyWith(archived: true)], g, log: log);
      expect(d.goalPoints(g), closeTo(before, 1e-9));
      expect(d.goalEnergy(g).last.archived, isTrue);
    });

    test('varianti di mantenimento: ne vale una, non la somma', () {
      final m = _task('a', kind: TaskKind.maintenance);
      final w = _task('b', kind: TaskKind.maintenance, variantOf: 'a');
      final g = _goal(['a']);
      final one = _data([m], g).goalPointsOn(g, _d(1));
      DayStatCache.clear();
      expect(_data([m, w], g).goalPointsOn(g, _d(1)), closeTo(one!, 1e-9));
    });

    test('un level up non riscrive i punti passati', () {
      final g = _goal(['x']);
      final before = _data([x], g, log: log).goalPointsOn(g, _d(1))!;
      DayStatCache.clear();
      final up = x.copyWith(
          level: 3, levelHistory: [
        for (var i = 0; i < 3; i++) x.levelSnapshot(until: Dates.today())
      ]);
      expect(_data([up], g, log: log).goalPointsOn(g, _d(1)),
          closeTo(before, 1e-9));
    });

    test('giorni non previsti: ne zeri ne buchi', () {
      final day = _d(4);
      final only = _task('x', days: [day.weekday - 1]);
      final g = _goal(['x']);
      final d = _data([only], g);
      expect(d.goalPointsOn(g, day), 0);
      expect(d.goalPointsOn(g, _d(3)), isNull);
      expect(d.goalExpectedOn(g, _d(3)), isFalse);
    });
  });

  group('valore automatico', () {
    test('number: vale la variante svolta', () {
      final m = _task('a', kind: TaskKind.measure, target: 5);
      final w = _task('b', kind: TaskKind.measure, target: 5, variantOf: 'a');
      final g = _goal(['a'], source: 'a');
      final d = _data([m, w], g, log: {
        _k(3): {'a': 4},
        _k(1): {'b': 7}
      });
      expect(d.goalAutoValue(g), 7);
    });

    test('astinenza: la serie passa da una variante all altra', () {
      final m = _task('a', kind: TaskKind.abstinence);
      final w = _task('b', kind: TaskKind.abstinence, variantOf: 'a');
      final g = _goal(['a'], source: 'a', unit: GoalUnit.abstinence);
      final scope = {
        for (var i = 1; i <= 25; i++) _k(i): [i.isEven ? 'a' : 'b']
      };
      expect(_data([m, w], g, scope: scope).goalAutoValue(g), 26);
      expect(
          _data([m, w], g, scope: scope, log: {
            _k(5): {'b': 1.0}
          }).goalAutoValue(g),
          5);
    });
  });

  group('collegamenti', () {
    test('collegare e scollegare vale per tutta l abitudine', () async {
      final c = await _container(_data([a, b, x], _goal(['a', 'b'])));
      final n = c.read(appProvider.notifier);
      Goal g() => c.read(appProvider).goals.single;
      n.unlinkTaskFromGoal('g', 'a');
      expect(g().taskIds, isEmpty);
      n.linkTaskToGoal('g', 'b');
      n.linkTaskToGoal('g', 'a');
      expect(g().taskIds, ['b']);
      expect(c.read(appProvider).goalHabits(g()).single.first.id, 'a');
    });

    test('eliminare la principale non stacca le varianti', () async {
      final c = await _container(_data([a, b], _goal(['a'], source: 'a')));
      c.read(appProvider.notifier).deleteTask('a');
      final g = c.read(appProvider).goals.single;
      expect(g.taskIds, ['b']);
      expect(g.sourceTaskId, 'b');
    });

    test('sciogliere una variante: restano collegate tutte e due', () async {
      final c = await _container(_data([a, b], _goal(['a'])));
      c.read(appProvider.notifier).unlinkVariant(b);
      final d = c.read(appProvider);
      expect(d.goalHabits(d.goals.single).length, 2);
    });
  });

  testWidgets('card e dettaglio', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final c = await _container(_data([a, b, x], _goal(['a', 'b']), log: log));
    await tester.pumpWidget(_wrap(c, const GoalsScreen()));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('dedicati finora', findRichText: true),
        findsOneWidget);
    await tester.pumpWidget(_wrap(c, const GoalPage(goalId: 'g')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('PUNTI NEL TEMPO'), findsOneWidget);
    expect(find.text('Correre'), findsOneWidget);
    expect(find.text('Correre in pausa'), findsNothing);
    await tester.tap(find.text('Settimana'));
    await tester.pump(const Duration(seconds: 1));
    // la scelta di una task non ripropone le varianti
    await tester.tap(find.text('Collega una task'));
    await tester.pumpAndSettle();
    expect(find.text('Stretching'), findsOneWidget);
    expect(find.text('Correre in pausa'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });
}
