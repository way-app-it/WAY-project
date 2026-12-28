import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/packs.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/state/providers.dart';

// Test degli Obiettivi v2: obiettivi liberi, raccolta dati e calibrazione,
// valori automatici, task Tracking, energia e commento.

String _k(int daysAgo) => Dates.key(Dates.addDays(Dates.today(), -daysAgo));

Goal _goal({
  GoalUnit unit = GoalUnit.distance,
  double start = 2,
  double target = 10,
  int age = 60,
  List<GoalReading> readings = const [],
  List<String> taskIds = const [],
  String? source,
  GoalCurve? curve,
  double? horizon,
}) =>
    Goal(
      id: 'g',
      name: 'Test',
      unit: unit,
      start: start,
      target: target,
      createdOn: Dates.addDays(Dates.today(), -age),
      readings: readings,
      taskIds: taskIds,
      sourceTaskId: source,
      curve: curve,
      horizonDays: horizon,
    );

Task _task(String id,
        {TaskKind kind = TaskKind.complete,
        List<int> days = const [0, 1, 2, 3, 4, 5, 6],
        double target = 1,
        DateTime? createdOn}) =>
    Task(
      id: id,
      name: id,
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
      createdOn: createdOn ?? Dates.addDays(Dates.today(), -90),
    );

AppData _data(List<Task> tasks,
        {Map<String, Map<String, double>> log = const {},
        Set<String> present = const {},
        List<Goal> goals = const [],
        List<AppPause> pauses = const []}) =>
    buildEmptyData().copyWith(
      tasks: tasks,
      coreIds: [for (final t in tasks) t.id],
      log: log,
      presentDays: present,
      goals: goals,
      pauses: pauses,
    );

Future<ProviderContainer> _container([AppData? data]) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(
        Bootstrap(mode: PrototypeMode.zero, data: data ?? buildEmptyData())),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('curve', () {
    test('partono da 0, arrivano a 1 e sono monotone', () {
      for (final c in GoalCurve.values) {
        expect(curveFraction(c, 0),
            closeTo(c == GoalCurve.steps ? 0.25 : 0, 1e-9));
        expect(curveFraction(c, 1), closeTo(1, 1e-9));
        var prev = -1.0;
        for (var i = 0; i <= 20; i++) {
          final v = curveFraction(c, i / 20);
          expect(v, greaterThanOrEqualTo(prev - 1e-12), reason: c.name);
          prev = v;
        }
      }
    });
  });

  group('forchetta dell unita', () {
    test('da 85 a 75 kg: piu di 3 mesi e meno di 3 anni', () {
      final p = priorDays(GoalUnit.kg, 85, 75)!;
      expect(p.lo, greaterThan(90));
      expect(p.hi, lessThan(3 * 365));
    });

    test('sprint da 11 a 8 secondi: anni', () {
      final p = priorDays(GoalUnit.sprint, 11, 8)!;
      expect(p.lo, greaterThan(3 * 365));
      expect(p.hi, lessThan(20 * 365));
    });

    test('risparmi e unita libere: nessuna idea, si aspettano i dati', () {
      expect(priorDays(GoalUnit.eur, 0, 3000), isNull);
      expect(priorDays(GoalUnit.custom, 0, 50), isNull);
    });
  });

  group('raccolta dati e calibrazione', () {
    test('prima di 3 settimane e 3 rilevazioni niente milestone', () {
      final g = _goal(age: 10, readings: [
        GoalReading(day: _k(8), value: 3),
        GoalReading(day: _k(4), value: 3.5),
        GoalReading(day: _k(1), value: 4),
      ]);
      final d = _data([], goals: [g]).withGoalsRefreshed();
      expect(d.goals.single.collecting, isTrue);
      expect(d.goalNextStep(d.goals.single), isNull);
    });

    test('dopo la raccolta: curva scelta, prima tappa entro un mese', () {
      final g = _goal(age: 28, readings: [
        GoalReading(day: _k(21), value: 3),
        GoalReading(day: _k(14), value: 3.8),
        GoalReading(day: _k(7), value: 4.4),
        GoalReading(day: _k(1), value: 4.9),
      ]);
      final d = _data([], goals: [g]).withGoalsRefreshed();
      final fitted = d.goals.single;
      expect(fitted.collecting, isFalse);
      expect(fitted.curve, isNotNull);
      final steps = d.goalRoadmap(fitted);
      expect(steps.last.value, 10);
      // La prima tappa e' entro un mese; le successive possono fondersi
      // quando l'arrotondamento le rende uguali.
      expect(steps.first.atDay, lessThanOrEqualTo(stepMaxDays + 1e-9));
    });

    test('il fit riconosce una curva saturante', () {
      final truth = _goal(
          start: 0, target: 10, curve: GoalCurve.saturating, horizon: 200);
      final obs = [
        for (final t in <double>[10, 25, 40, 60, 80])
          (t: t, v: expectedValue(truth, t)),
      ];
      final fit = fitCurve(_goal(start: 0, target: 10), obs)!;
      expect(fit.curve, GoalCurve.saturating);
      expect(fit.horizon, closeTo(200, 20));
    });

    test('ricalibrazione smussata, al massimo del 30%', () {
      expect(adaptHorizon(100, 300), 130);
      expect(adaptHorizon(100, 20), 70);
      expect(adaptHorizon(100, 120), 110);
    });

    test('obiettivo in discesa: milestone che scendono fino all arrivo', () {
      final g = _goal(
          unit: GoalUnit.kg,
          start: 85,
          target: 75,
          curve: GoalCurve.saturating,
          horizon: 200);
      final steps = roadmap(g);
      expect(steps.last.value, 75);
      for (var i = 1; i < steps.length; i++) {
        expect(steps[i].value, lessThan(steps[i - 1].value));
      }
    });
  });

  group('valore', () {
    test('senza task: ultima rilevazione, altrimenti la partenza', () {
      final g = _goal(readings: [
        GoalReading(day: _k(9), value: 4),
        GoalReading(day: _k(2), value: 5),
      ]);
      final d = _data([], goals: [g]);
      expect(d.goalValue(g), 5);
      expect(d.goalValue(_goal()), 2);
    });

    test('task misura nel tracker: il meglio degli ultimi 7 giorni', () {
      final t = _task('run', kind: TaskKind.measure, target: 5);
      final g = _goal(source: 'run', taskIds: ['run']);
      final d = _data([
        t
      ], goals: [
        g
      ], log: {
        _k(10): {'run': 9},
        _k(3): {'run': 6},
        _k(1): {'run': 5},
      });
      expect(d.goalAutoValue(g), 6);
    });

    test('astinenza nel tracker: i giorni puliti', () {
      final t = _task('smoke',
          kind: TaskKind.abstinence,
          createdOn: Dates.addDays(Dates.today(), -6));
      final g = _goal(
          unit: GoalUnit.abstinence, start: 0, target: 30, source: 'smoke');
      final d =
          _data([t], goals: [g], present: {for (var i = 0; i <= 6; i++) _k(i)});
      expect(d.goalAutoValue(g), d.derivedStreak(t).toDouble());
      expect(d.goalAutoValue(g), greaterThan(0));
    });

    test('volte a settimana: completamenti degli ultimi 7 giorni', () {
      final t = _task('gym');
      final g =
          _goal(unit: GoalUnit.perWeek, start: 0, target: 4, source: 'gym');
      final d = _data([
        t
      ], goals: [
        g
      ], log: {
        _k(1): {'gym': 1},
        _k(3): {'gym': 1},
        _k(12): {'gym': 1},
      });
      expect(d.goalAutoValue(g), 2);
    });
  });

  group('task Tracking della domenica', () {
    test('rilevazioni nella settimana: +8% del massimo nel punteggio', () {
      var sunday = Dates.today();
      while (sunday.weekday != DateTime.sunday) {
        sunday = Dates.addDays(sunday, -1);
      }
      final ago = Dates.today().difference(sunday).inDays;
      final t = _task('a');
      final g = _goal(age: ago + 30);
      final base = _data([
        t
      ], goals: [
        g
      ], present: {
        Dates.key(sunday)
      }, log: {
        Dates.key(sunday): {'a': 1}
      });
      expect(base.trackingDueOn(sunday), isTrue);
      expect(base.trackingDoneOn(sunday), isFalse);
      final tracked = base.copyWith(goals: [
        g.copyWith(readings: [
          GoalReading(day: Dates.key(Dates.addDays(sunday, -2)), value: 3)
        ]),
      ]);
      expect(tracked.trackingDoneOn(sunday), isTrue);
      expect(tracked.trackingPoints(sunday),
          closeTo(0.08 * tracked.expectedPointsFor(sunday), 1e-9));
      expect(
          tracked.dayPoints(sunday),
          closeTo(
              base.dayPoints(sunday) + tracked.trackingPoints(sunday), 1e-9));
      // Si somma alla percentuale: tutte le task fatte = 108%, non 100%.
      expect(base.sealPct(sunday, base.dayPoints(sunday)), 100);
      expect(tracked.sealPct(sunday, tracked.dayPoints(sunday)), 108);
      // Il lunedi' non c'e' la task.
      expect(tracked.trackingDueOn(Dates.addDays(sunday, 1)), isFalse);
    });
  });

  group('task e obiettivi', () {
    test('una task su due obiettivi: allineamento una volta sola', () {
      final food = _task('food');
      final free = _task('x');
      final a = _goal(taskIds: ['food']);
      final b = Goal(
          id: 'h',
          name: 'Salto in lungo',
          unit: GoalUnit.custom,
          start: 5,
          target: 6,
          createdOn: Dates.today(),
          taskIds: ['food']);
      final d = _data([food, free], goals: [a, b]);
      expect(d.alignmentOn(food), SabusScoring.alignmentK);
      expect(d.alignmentOn(free), 1);
      expect(d.goalsOfTask(food).length, 2);
    });

    test('commento: senza task chiede di collegarle', () {
      final d = _data([], goals: [_goal()]);
      expect(d.goalMood(d.goals.single), GoalMood.noTasks);
    });

    test('commento: impegno in calo', () {
      final t = _task('a');
      final g = _goal(taskIds: ['a']);
      final log = {
        for (var i = 14; i <= 27; i++) _k(i): {'a': 1.0}
      };
      final present = {for (var i = 0; i <= 27; i++) _k(i)};
      final d = _data([t], goals: [g], log: log, present: present);
      expect(d.goalMood(g), anyOf(GoalMood.lessEffort, GoalMood.restart));
    });

    test('energia: quota dei punti delle ultime 4 settimane', () {
      final a = _task('a'), b = _task('b');
      final g = _goal(taskIds: ['a', 'b']);
      final present = {for (var i = 0; i <= 27; i++) _k(i)};
      final log = {
        for (var i = 1; i <= 27; i++) _k(i): {'a': 1.0, if (i.isEven) 'b': 1.0},
      };
      final rows =
          _data([a, b], goals: [g], log: log, present: present).goalEnergy(g);
      expect(rows.first.task.id, 'a');
      expect(rows.fold<double>(0, (s, r) => s + r.share), closeTo(1, 1e-9));
    });
  });

  group('congelamento automatico', () {
    test('un giorno congelato e assente anche se l app era aperta', () {
      final d = _data([_task('a')],
          present: {_k(2)}, pauses: [AppPause(from: _k(3), to: _k(1))]);
      expect(d.wasPresent(Dates.addDays(Dates.today(), -2)), isFalse);
    });

    test('tre giorni di assenza aprono un congelamento retroattivo', () {
      final d = _data([
        _task('a')
      ], present: {
        _k(5)
      }, log: {
        _k(5): {'a': 1}
      });
      final next = d.withInactivityDetected();
      expect(next.pauses.single.from, _k(4));
      expect(next.pauses.single.to, _k(1));
      expect(next.withInactivityDetected().pauses.length, 1);
    });

    test('i giorni attivi dell obiettivo saltano il congelamento', () {
      final g = _goal(age: 9);
      final d =
          _data([], goals: [g], pauses: [AppPause(from: _k(5), to: _k(3))]);
      expect(d.goalActiveDay(g), 7);
    });
  });

  group('dati salvati', () {
    test('un obiettivo v2 si serializza', () {
      final g = _goal(
          unit: GoalUnit.custom,
          readings: [GoalReading(day: _k(1), value: 4, confirmed: true)],
          taskIds: ['a'],
          source: 'a',
          curve: GoalCurve.sCurve,
          horizon: 120);
      final back = Goal.fromJson(g.copyWith(customUnit: 'pagine').toJson());
      expect(back.unit, GoalUnit.custom);
      expect(back.customUnit, 'pagine');
      expect(back.readings.single.confirmed, isTrue);
      expect(back.taskIds, ['a']);
      expect(back.sourceTaskId, 'a');
      expect(back.curve, GoalCurve.sCurve);
      expect(back.horizonDays, 120);
    });

    test('i dati della v1 diventano obiettivi liberi con le task in Core', () {
      final raw = buildEmptyData().toJson();
      raw['tasks'] = [
        {..._task('r').toJson(), 'packId': 'goal:run', 'packSeedKey': 'run'},
      ];
      raw['goals'] = [
        {
          'id': 'old',
          'templateId': 'run',
          'name': 'Correre 10 km',
          'family': 'result',
          'eval': 'milestone',
          'curve': 'saturating',
          'valueMode': 'maxOfTask',
          'start': 3,
          'target': 10,
          'unit': 'km',
          'createdOn': DateTime(2026, 11, 1).toIso8601String(),
          'horizonDays': 90,
          'valueTaskId': 'r',
          'status': 'paused',
        },
      ];
      raw['pausedPackIds'] = ['goal:run'];
      final d = AppData.fromJson(raw);
      final g = d.goals.single;
      expect(g.unit, GoalUnit.distance);
      expect(g.taskIds, ['r']);
      expect(g.sourceTaskId, 'r');
      expect(g.collecting, isTrue);
      expect(g.status, GoalStatus.active);
      expect(d.tasks.single.packId, isNull);
      expect(d.coreIds, contains('r'));
      expect(d.pausedPackIds, isEmpty);
    });
  });

  group('estensione', () {
    test('unita lineari: stessa differenza', () {
      final g = _goal(unit: GoalUnit.kg, start: 85, target: 80);
      // 5 kg in 150 giorni: nella forchetta, stesso sforzo.
      expect(suggestExtension(g, 80, 150), 75);
      // Gia' sotto l'arrivo: si parte da li'.
      expect(suggestExtension(g, 79, 150), 74);
    });

    test('troppo facile: il prossimo tratto chiede di piu', () {
      final g = _goal(unit: GoalUnit.kg, start: 85, target: 80);
      expect(suggestExtension(g, 80, 10), 74); // 5 x 1,25 = 6,25 -> 73,75 -> 74
    });

    test('unita a raddoppi: stesso rapporto, al massimo il doppio', () {
      final g = _goal(unit: GoalUnit.duration, start: 2, target: 3);
      expect(suggestExtension(g, 3, 200), 4.5);
      final big = _goal(unit: GoalUnit.reps, start: 2, target: 10);
      expect(suggestExtension(big, 10, 2000), 20);
    });

    test('volte a settimana: mai oltre 7', () {
      final g = _goal(unit: GoalUnit.perWeek, start: 3, target: 7);
      expect(suggestExtension(g, 7, 100), isNull);
      final h = _goal(unit: GoalUnit.perWeek, start: 2, target: 5);
      expect(suggestExtension(h, 5, 200), 7);
    });

    test('maestria: almeno lo sforzo suggerito', () {
      final g = _goal(unit: GoalUnit.kg, start: 85, target: 80);
      expect(isMasteryTarget(g, 75, 75), isTrue);
      expect(isMasteryTarget(g, 74, 75), isTrue);
      expect(isMasteryTarget(g, 77, 75), isFalse);
      expect(isMasteryTarget(g, 74, null), isFalse);
    });

    test('un obiettivo esteso si serializza con i tratti', () {
      final g = _goal(unit: GoalUnit.kg, start: 85, target: 80)
          .copyWith(status: GoalStatus.completed, reachedOn: _k(0));
      final e = g.extended(
          from: 80,
          newTarget: 75,
          on: Dates.today(),
          horizon: 120,
          mastery: true);
      final back = Goal.fromJson(e.toJson());
      expect(back.legs.single.start, 85);
      expect(back.legs.single.target, 80);
      expect(back.mastery, isTrue);
      expect(back.level, 2);
      expect(back.originStart, 85);
      expect(back.start, 80);
      expect(back.horizonDays, 120);
    });
  });

  group('azioni', () {
    test('crea, rileva, festeggia e raggiunge', () async {
      final c = await _container();
      final n = c.read(appProvider.notifier);
      final id = n.createGoal(
          name: 'Correre', unit: GoalUnit.distance, start: 2, target: 5);
      var r = n.addGoalReading(id, 3);
      expect(r.progress, isTrue);
      expect(r.reached, isFalse);
      r = n.addGoalReading(id, 3);
      expect(r.progress, isFalse);
      expect(c.read(appProvider).goalById(id)!.readings.length,
          1); // stesso giorno
      r = n.addGoalReading(id, 5.5);
      expect(r.reached, isTrue);
      final d = c.read(appProvider);
      // Al traguardo l'utente sceglie: archiviare o estendere.
      expect(d.goalById(id)!.status, GoalStatus.completed);
      expect(d.goalsAwaitingChoice.single.id, id);
      expect(d.badges.containsKey('goal:$id'), isTrue);
      expect(d.reachedGoals, isEmpty);
      n.archiveGoal(id);
      final a = c.read(appProvider);
      expect(a.goalById(id)!.status, GoalStatus.reached);
      expect(a.goalsAwaitingChoice, isEmpty);
      expect(a.reachedGoals.single.id, id);
    });

    test('estendere: nuovo traguardo, nuove tappe, stella di maestria',
        () async {
      final c = await _container();
      final n = c.read(appProvider.notifier);
      final id = n.createGoal(
          name: 'Correre', unit: GoalUnit.distance, start: 2, target: 5);
      n.addGoalReading(id, 5);
      var d = c.read(appProvider);
      final g = d.goalById(id)!;
      expect(g.awaitingChoice, isTrue);
      // Stesso sforzo a raddoppi, finito in fretta: piu' difficile, ma mai
      // oltre il doppio.
      final s = d.goalExtensionSuggestion(g)!;
      expect(s, 10);
      expect(n.extendGoal(id, 4), isFalse); // non va oltre il valore attuale
      expect(n.extendGoal(id, s), isTrue);
      d = c.read(appProvider);
      var e = d.goalById(id)!;
      expect(e.active, isTrue);
      expect(e.start, 5);
      expect(e.target, s);
      expect(e.level, 2);
      expect(e.mastery, isTrue);
      expect(e.legs.single.target, 5);
      expect(e.collecting, isFalse); // le tappe si vedono subito
      expect(d.goalRoadmap(e).where((x) => !x.reached), isNotEmpty);
      expect(e.readings, isNotEmpty); // lo storico resta
      n.addGoalReading(id, s);
      d = c.read(appProvider);
      e = d.goalById(id)!;
      expect(e.awaitingChoice, isTrue);
      expect(e.masteryStars, 1);
      expect(d.badges.containsKey('mastery:$id:1'), isTrue);
      expect(d.badges.containsKey('goal:$id'), isTrue);
    });

    test('estendere con un traguardo piu facile: niente stella', () async {
      final c = await _container();
      final n = c.read(appProvider.notifier);
      final id =
          n.createGoal(name: 'Esami', unit: GoalUnit.cfu, start: 0, target: 30);
      n.addGoalReading(id, 30);
      n.archiveGoal(id);
      expect(n.extendGoal(id, 36), isTrue);
      var e = c.read(appProvider).goalById(id)!;
      expect(e.mastery, isFalse);
      n.addGoalReading(id, 36);
      final d = c.read(appProvider);
      e = d.goalById(id)!;
      expect(e.masteryStars, 0);
      expect(d.badges.containsKey('goal:$id:2'), isTrue);
    });

    test('collega, scollega e trascina una task nel tracker', () async {
      final c = await _container(_data([_task('a', kind: TaskKind.measure)]));
      final n = c.read(appProvider.notifier);
      final id = n.createGoal(
          name: 'X', unit: GoalUnit.distance, start: 0, target: 10);
      n.setGoalSource(id, 'a');
      var g = c.read(appProvider).goalById(id)!;
      expect(g.sourceTaskId, 'a');
      expect(g.taskIds, ['a']);
      n.unlinkTaskFromGoal(id, 'a');
      g = c.read(appProvider).goalById(id)!;
      expect(g.taskIds, isEmpty);
      expect(g.sourceTaskId, isNull);
    });

    test('seed consigliata: il pack si applica e si collega', () async {
      final c = await _container();
      final n = c.read(appProvider.notifier);
      final id = n.createGoal(
          name: 'Pesare 75', unit: GoalUnit.kg, start: 85, target: 75);
      n.addPackForGoal(habitPackById('training')!, id);
      final d = c.read(appProvider);
      expect(d.goalById(id)!.taskIds, isNotEmpty);
      expect(d.goalTasks(d.goalById(id)!).every((t) => t.packId == 'training'),
          isTrue);
    });

    test('eliminare un obiettivo lascia le task', () async {
      final c = await _container(_data([_task('a')]));
      final n = c.read(appProvider.notifier);
      final id = n.createGoal(
          name: 'X',
          unit: GoalUnit.custom,
          customUnit: 'pagine',
          start: 0,
          target: 100);
      n.linkTaskToGoal(id, 'a');
      n.removeGoal(id);
      final d = c.read(appProvider);
      expect(d.goals, isEmpty);
      expect(d.taskById('a'), isNotNull);
    });
  });
}
