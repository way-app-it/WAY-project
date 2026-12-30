import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/packs.dart';
import 'package:way/state/providers.dart';
import 'package:way/screens/home_screen.dart' show fmtLeft;
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/data/icon_keywords.dart';
import 'package:way/widgets/day_chart.dart';

void main() {
  test('la difficolta segue il livello', () {
    expect(difficultyForLevel(0), Difficulty.easy);
    expect(difficultyForLevel(1), Difficulty.easy);
    expect(difficultyForLevel(2), Difficulty.media);
    expect(difficultyForLevel(4), Difficulty.media);
    expect(difficultyForLevel(5), Difficulty.hard);
  });

  test('la demo si serializza e torna identica', () {
    final seed = buildProxyData();
    final back = AppData.fromJson(seed.toJson());
    expect(back.tasks.length, seed.tasks.length);
    expect(back.places.length, seed.places.length);
    expect(back.coreIds, seed.coreIds);
    expect(back.activePlaceId, seed.activePlaceId);
    expect(back.onboarding.stage, OnboardingStage.done);
  });

  test('l archivio vuoto parte dall onboarding di benvenuto', () {
    final empty = buildEmptyData();
    expect(empty.tasks, isEmpty);
    expect(empty.onboarding.stage, OnboardingStage.welcome);
    expect(empty.onboarding.active, isTrue);
  });

  test('senza ambiente attivo resta solo la core session', () {
    final seed = buildProxyData().copyWith(clearActivePlace: true);
    final ids = seed.tasksInScope().map((t) => t.id).toSet();
    expect(ids, seed.coreIds.toSet());
  });

  test('la percentuale del giorno puo superare il 100', () {
    var seed = buildProxyData();
    final task = seed.tasks.firstWhere((t) => t.kind == TaskKind.measure);
    final today = Dates.today();
    final log = {for (final e in seed.log.entries) e.key: {...e.value}};
    log[Dates.key(today)] = {task.id: task.target * 2};
    seed = seed.copyWith(log: log);
    expect(seed.percentOf(task, today), greaterThan(100));
  });

  test('i giorni senza task non spezzano la serie', () {
    final empty = buildEmptyData();
    expect(empty.dayPercentSabus(Dates.today()), isNull);
    expect(empty.dayWinStreak(), 0);
  });

  test('l icona viene indovinata dal nome', () {
    expect(guessIcon('Allenamento'), 'gym');
    expect(guessIcon('Studio di storia'), 'study');
    expect(guessIcon('Sveglia 8:00'), 'alarm');
    expect(guessIcon('qualcosa di strano'), 'check');
  });

  test('la barra verso l upgrade usa la stessa soglia della Home', () {
    final seed = buildProxyData();
    for (final t in seed.tasks) {
      final p = seed.upgradeProgress(t);
      expect(p, inInclusiveRange(0.0, 1.0));
      if (seed.upgradeReady(t)) expect(p, 1.0);
    }
  });

  test('una nuova task parte con la barra vuota', () {
    final seed = buildProxyData();
    final t = seed.tasks.first.copyWith(
        createdOn: Dates.today(), streakSince: Dates.today());
    final d = seed.copyWith(tasks: [t, ...seed.tasks.skip(1)]);
    expect(d.upgradeProgress(t), lessThan(1.0));
  });

  test('esponenziale: se il valore raddoppia l accelerazione si dimezza', () {
    final seed = buildProxyData();
    final t = seed.tasks
        .firstWhere((x) => x.kind == TaskKind.measure)
        .copyWith(reward: RewardCurve.exponential);
    // Livello 0: p^2, all'80% del target il 64% del pieno.
    final r0 = numberCurvePoint(t, 0.8, 0) / numberCurvePoint(t, 1, 0);
    expect(r0, closeTo(0.64, 1e-9));
    // Salendo di livello non diventa piu' punitiva: la curva si ammorbidisce.
    final r5 = numberCurvePoint(t, 0.8, 5) / numberCurvePoint(t, 1, 5);
    expect(r5, greaterThan(r0));
    // L'extra di pendenza al target (oltre la lineare) resta lo stesso.
    double extraSlope(int lv) {
      const h = 1e-6;
      final full = numberCurvePoint(t, 1, lv);
      final slope = (full - numberCurvePoint(t, 1 - h, lv)) / h;
      return slope - full; // la lineare ha pendenza pari al valore pieno
    }
    expect(extraSlope(5), closeTo(extraSlope(0), 1e-3));
  });

  test('la soglia di upgrade e la base (niente sconti nascosti)', () {
    final seed = buildProxyData();
    for (final t in seed.tasks) {
      if (t.level < t.peakLevel) {
        expect(seed.upgradeThreshold(t), SabusScoring.upgradeFloor);
      } else {
        expect(seed.upgradeThreshold(t), seed.upgradeBase(t));
      }
    }
  });

  test('una task arrugginita pesa di piu nei punti attesi', () {
    final seed = buildProxyData();
    final t0 = seed.tasks.first.copyWith(rust: 0);
    final t1 = t0.copyWith(rust: 0.5);
    final today = Dates.today();
    final y = Dates.addDays(today, -1);
    // Oggi: la ruggine viva (salvata + giorno vivo) alza il peso.
    expect(seed.rustWeightOn(t1, today),
        closeTo(1 + seed.derivedRust(t1), 1e-9));
    expect(seed.rustWeightOn(t1, today),
        greaterThan(seed.rustWeightOn(t0, today)));
    // Un giorno passato usa la ruggine COM'ERA quel giorno (fold dello
    // storico), non quella salvata oggi: la storia non si riscrive.
    expect(seed.rustWeightOn(t1, y), closeTo(1 + seed.foldRustUpTo(t1, y), 1e-9));
    expect(seed.rustWeightOn(t1, y), seed.rustWeightOn(t0, y));
  });

  test('il bonus effettivo non supera il bonus pieno', () {
    final seed = buildProxyData();
    final today = Dates.today();
    final full = seed.dayBonusFraction(today);
    expect(seed.dayBonusEffective(today), lessThanOrEqualTo(full + 1e-9));
    expect(seed.dayBonusEffective(today) + seed.dayBonusPaused(today),
        closeTo(full, 1e-9));
  });

  test('una o due task molto arrugginite pesano forte sul bonus', () {
    final seed = buildProxyData();
    // Task la cui ruggine non viene toccata dal giorno vivo.
    final scope = seed
        .tasksInScope()
        .where((t) =>
            !t.archived && seed.derivedRust(t.copyWith(rust: 1.0)) == 1.0)
        .toList();
    AppData withRusty(Set<String> ids, double r) => seed.copyWith(tasks: [
          for (final t in seed.tasks)
            t.copyWith(rust: ids.contains(t.id) ? r : 0.0)
        ]);
    final one = withRusty({scope.first.id}, 1.0).environmentRust();
    final two = withRusty({scope[0].id, scope[1].id}, 0.9).environmentRust();
    expect(one, greaterThanOrEqualTo(0.5)); // una sola ne pausa piu' di meta'
    expect(two, greaterThan(0.95)); // due quasi lo azzerano
    // Ruggine leggera diffusa (tutte all'80% di salute): bonus intatto.
    final light = withRusty({for (final t in scope) t.id}, 0.2).environmentRust();
    expect(light, closeTo(0.0, 1e-9));
  });

  test('peso della ruggine: zero sopra l 80%, poi lineare', () {
    double w(double health) => SabusScoring.rustPressure(1 - health);
    expect(w(0.9), 0.0);
    expect(w(0.8), 0.0);
    expect(w(0.7), closeTo(0.125, 1e-9)); // una sola mancata
    expect(w(0.5), closeTo(0.375, 1e-9));
    expect(w(0.3), closeTo(0.625, 1e-9));
    expect(w(0.0), closeTo(1.0, 1e-9));
  });

  test('le number sono libere: l eccedenza va nel bonus, non nella base', () {
    final seed = buildProxyData();
    final today = Dates.today();
    final measure = seed.tasksInScope().firstWhere((t) =>
        t.kind == TaskKind.measure && seed.taskDayExpected(t, today) > 0);
    AppData at(double v) {
      final log = {for (final e in seed.log.entries) e.key: {...e.value}};
      log[Dates.key(today)] = {measure.id: v};
      return seed.copyWith(log: log);
    }
    final atTarget = at(measure.target);
    final big = at(measure.target * 5);
    // La curva non satura piu'.
    expect(big.taskPoints(measure, today),
        greaterThan(atTarget.taskPoints(measure, today) * 2));
    // La base non cambia: conta al massimo il target.
    expect(big.dayPoints(today), closeTo(atTarget.dayPoints(today), 1e-9));
    expect(big.dayPoints(today), lessThan(big.expectedPointsFor(today)));
    // L'eccedenza entra nel bonus, che resta sotto il tetto.
    expect(big.daySurplusFraction(today), greaterThan(0));
    expect(big.dayBonusFraction(today),
        greaterThan(atTarget.dayBonusFraction(today)));
    expect(big.dayBonusFraction(today),
        lessThanOrEqualTo(SabusScoring.bonusCap));
  });

  test('superare il target accelera il derust, con un tetto', () {
    final seed = buildProxyData();
    final today = Dates.today();
    final measure = seed.tasks.firstWhere((t) => t.kind == TaskKind.measure);
    AppData at(double v) {
      final log = {for (final e in seed.log.entries) e.key: {...e.value}};
      log[Dates.key(today)] = {...?log[Dates.key(today)], measure.id: v};
      return seed.copyWith(log: log);
    }
    expect(at(measure.target).repairBoost(measure, today), closeTo(1.0, 1e-9));
    expect(at(measure.target * 2).repairBoost(measure, today), greaterThan(1.0));
    expect(at(measure.target * 10).repairBoost(measure, today),
        lessThanOrEqualTo(1 + SabusScoring.repairBoostCap + 1e-9));
  });

  test('la ruggine scende subito a ogni completamento', () {
    var seed = buildProxyData();
    final today = Dates.today();
    final y = Dates.addDays(today, -1);
    final task = seed.tasks.firstWhere((t) =>
        t.kind == TaskKind.complete &&
        t.triggerId == null &&
        t.period == DomainPeriod.daily &&
        seed.tasksInScope().any((x) => x.id == t.id));
    final everyDay = task.copyWith(days: const [0, 1, 2, 3, 4, 5, 6], rust: 0.5);
    final log = {for (final e in seed.log.entries) e.key: {...e.value}};
    log[Dates.key(y)] = {...?log[Dates.key(y)], task.id: 1};
    log[Dates.key(today)] = {...?log[Dates.key(today)], task.id: 0};
    seed = seed.copyWith(
      tasks: [for (final t in seed.tasks) t.id == task.id ? everyDay : t],
      log: log,
    );
    expect(seed.derivedRust(everyDay), closeTo(0.5, 1e-9));
    final done = {for (final e in log.entries) e.key: {...e.value}};
    done[Dates.key(today)]![task.id] = 1;
    final after = seed.copyWith(log: done);
    expect(after.derivedRust(everyDay),
        closeTo(0.5 - SabusScoring.rustRepairK, 1e-9));
    // Anche il primo dopo una mancata toglie qualcosa, ma meno.
    final broken = {for (final e in done.entries) e.key: {...e.value}};
    broken[Dates.key(y)]![task.id] = 0;
    expect(seed.copyWith(log: broken).derivedRust(everyDay),
        closeTo(0.5 - SabusScoring.rustRepairFirst, 1e-9));
  });

  test('il timer della finestra e compatto', () {
    expect(fmtLeft(21), '21m');
    expect(fmtLeft(60), '1h');
    expect(fmtLeft(65), '1h 05m');
  });

  group('ancore condivise risolte all applicazione del pack', () {
    Future<ProviderContainer> make() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        bootstrapProvider.overrideWithValue(Bootstrap(
            mode: PrototypeMode.zero, data: buildEmptyData())),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Task bySeed(AppData d, String pack, String key) =>
        d.tasks.firstWhere((t) => t.packId == pack && t.packSeedKey == key);

    test('il secondo pack aggancia l ancora del primo, senza doppioni',
        () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.applyPack(habitPackById('circadian')!);
      n.applyPack(habitPackById('morning')!);
      final d = c.read(appProvider);
      final wake = bySeed(d, 'circadian', 'wake');
      expect(bySeed(d, 'morning', 'shower').triggerId, wake.id);
      expect(d.tasks.where((t) => t.anchorKey == 'wake').length, 1);
    });

    test('l ancora che arriva dopo collega chi la aspettava', () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.applyPack(habitPackById('morning')!);
      var shower = bySeed(c.read(appProvider), 'morning', 'shower');
      expect(shower.triggerId, isNull);
      expect(shower.triggerAnchorKey, 'wake');
      n.applyPack(habitPackById('circadian')!);
      final d = c.read(appProvider);
      shower = bySeed(d, 'morning', 'shower');
      expect(shower.triggerId, bySeed(d, 'circadian', 'wake').id);
      expect(shower.triggerAnchorKey, isNull);
    });

    test('togliendo il pack, l ancora usata da un altro pack resta', () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.applyPack(habitPackById('circadian')!);
      n.applyPack(habitPackById('morning')!);
      final wakeId = bySeed(c.read(appProvider), 'circadian', 'wake').id;
      n.removePack('circadian');
      final d = c.read(appProvider);
      expect(d.taskById(wakeId)?.packId, 'morning');
      expect(d.tasksInScope().any((t) => t.id == wakeId), isTrue);
    });

    test('i salvataggi vecchi tengono la primaria scelta', () {
      final d = buildEmptyData();
      final j = d.toJson();
      Map<String, dynamic> task(String id, {String? anchor, String? trig}) =>
          Task(
            id: id,
            name: id,
            iconKey: 'check',
            description: '',
            days: const [0, 1, 2, 3, 4, 5, 6],
            criteria: const [],
            kind: TaskKind.complete,
            reward: RewardCurve.linear,
            target: 1,
            startMin: 0,
            endMin: 23 * 60,
            period: DomainPeriod.daily,
            tau: 14,
            packId: 'p',
            level: 0,
            anchorKey: anchor,
            triggerAnchorKey: trig,
          ).toJson();
      j['tasks'] = [
        task('a', anchor: 'wake'),
        task('b', anchor: 'wake'),
        task('dep', trig: 'wake'),
      ];
      j['anchorPrimary'] = {'wake': 'b'};
      final back = AppData.fromJson(j);
      expect(back.tasks.map((t) => t.id), ['b', 'dep']);
      expect(back.taskById('dep')!.triggerId, 'b');
    });
  });

  group('level up: storia col target di allora e task compagne', () {
    final today = Dates.today();
    Task mk(String id,
            {TaskKind kind = TaskKind.measure, double target = 5}) =>
        Task(
          id: id,
          name: id,
          iconKey: 'check',
          description: '',
          days: const [0, 1, 2, 3, 4, 5, 6],
          criteria: const [],
          kind: kind,
          reward: RewardCurve.linear,
          target: target,
          startMin: 0,
          endMin: 23 * 60,
          createdOn: Dates.addDays(today, -30),
          streakSince: Dates.addDays(today, -30),
          level: 0,
        );

    // 20 giorni passati sempre a 5, presenti; la task e' in un ambiente.
    AppData base({bool inCore = false, List<Task> extra = const []}) {
      final main = mk('main');
      final log = <String, Map<String, double>>{
        for (var i = 1; i <= 20; i++)
          Dates.key(Dates.addDays(today, -i)): {'main': 5},
      };
      return buildEmptyData().copyWith(
        tasks: [main, ...extra],
        coreIds: inCore ? ['main'] : const [],
        places: [
          Place(
            id: 'casa',
            name: 'Casa',
            glyphKey: 'pin',
            description: '',
            useCore: true,
            taskIds: inCore ? const [] : ['main'],
          ),
        ],
        activePlaceId: 'casa',
        log: log,
        presentDays: log.keys.toSet(),
        onboarding: OnboardingState.finished,
      );
    }

    Future<ProviderContainer> make(AppData d) async {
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

    void upgradeTo6(ProviderContainer c, {Task? companion}) {
      final t = c.read(appProvider).taskById('main')!;
      c.read(appProvider.notifier).applyUpgrade(
            t,
            requirements: const [],
            days: t.days,
            startMin: t.startMin,
            endMin: t.endMin,
            period: t.period,
            kind: TaskKind.measure,
            target: 6,
            companion: companion,
          );
    }

    test('alzare il target non rende mancati i giorni gia riusciti', () async {
      final c = await make(base());
      final before = c.read(appProvider);
      final t0 = before.taskById('main')!;
      expect(before.foldRust(t0), 0);
      upgradeTo6(c);
      final d = c.read(appProvider);
      final t = d.taskById('main')!;
      expect(t.target, 6);
      expect(t.levelHistory.last['until'], Dates.key(today));
      // I giorni passati si valutano col target di allora (5).
      for (var i = 1; i <= 20; i++) {
        expect(d.taskCounts(t, Dates.addDays(today, -i)), isTrue);
      }
      expect(d.foldRust(t), 0);
      expect(d.taskHealth(t), 1);
      // Da oggi vale il target nuovo.
      expect(t.configOn(today).target, 6);
      expect(t.configOn(Dates.addDays(today, -1)).target, 5);
    });

    test('il giorno dell upgrade resta riuscito col target vecchio', () async {
      final d0 = base();
      final log = {for (final e in d0.log.entries) e.key: {...e.value}};
      log[Dates.key(today)] = {'main': 5};
      final c = await make(d0.copyWith(log: log));
      upgradeTo6(c);
      final d = c.read(appProvider);
      expect(d.taskCounts(d.taskById('main')!, today), isTrue);
    });

    test('gli snapshot vecchi senza data usano streakSince', () {
      final t = mk('x', target: 6).copyWith(
        level: 1,
        streakSince: Dates.addDays(today, -3),
        levelHistory: [
          {
            ...mk('x').levelSnapshot(),
          }
        ],
      );
      expect(t.configOn(Dates.addDays(today, -4)).target, 5);
      expect(t.configOn(Dates.addDays(today, -3)).target, 6);
    });

    test('la compagna entra nell ambiente della principale', () async {
      final c = await make(base());
      upgradeTo6(c,
          companion: mk('comp', kind: TaskKind.complete, target: 1));
      final d = c.read(appProvider);
      final comp = d.tasks.firstWhere((t) => t.name == 'comp');
      expect(comp.companionOf, 'main');
      expect(comp.companionLevel, 1);
      expect(d.places.single.taskIds, contains(comp.id));
      expect(d.coreIds, isNot(contains(comp.id)));
      expect(d.tasksInScope().any((t) => t.id == comp.id), isTrue);
    });

    test('se la principale e del Core la compagna va nel Core', () async {
      final c = await make(base(inCore: true));
      upgradeTo6(c,
          companion: mk('comp', kind: TaskKind.complete, target: 1));
      final d = c.read(appProvider);
      final comp = d.tasks.firstWhere((t) => t.name == 'comp');
      expect(d.coreIds, contains(comp.id));
      expect(d.places.single.taskIds, isNot(contains(comp.id)));
    });

    test('col level down la compagna esce da ambiente e Core', () async {
      for (final inCore in [false, true]) {
        final c = await make(base(inCore: inCore));
        upgradeTo6(c,
            companion: mk('comp', kind: TaskKind.complete, target: 1));
        final n = c.read(appProvider.notifier);
        n.levelDown(c.read(appProvider).taskById('main')!);
        final d = c.read(appProvider);
        final comp = d.tasks.firstWhere((t) => t.name == 'comp');
        expect(comp.companionOf, isNull);
        expect(d.coreIds, isNot(contains(comp.id)));
        expect(d.places.single.taskIds, isNot(contains(comp.id)));
        expect(d.taskById('main')!.target, 5);
        expect(d.taskById('main')!.level, 0);
      }
    });

    test('una compagna in cattiva salute blocca il prossimo upgrade', () {
      final main = mk('main').copyWith(level: 1);
      final sick = mk('comp', kind: TaskKind.complete, target: 1)
          .copyWith(companionOf: 'main', companionLevel: 1, rust: 0.5);
      var d = base(extra: [sick]);
      d = d.copyWith(tasks: [main, sick]);
      expect(d.upgradeBlockedBy(main).map((t) => t.id), ['comp']);
      expect(d.upgradeReady(main), isFalse);
      expect(d.earlyUpgradeAvailable(main), isFalse);
      // In salute (sopra l'80%) non blocca piu'.
      final healthy = sick.copyWith(rust: 0.1);
      d = d.copyWith(tasks: [main, healthy]);
      expect(d.upgradeBlockedBy(main), isEmpty);
      expect(d.upgradeReady(main), isTrue);
    });

    test('la compagna si serializza', () {
      final t = mk('comp').copyWith(companionOf: 'main', companionLevel: 2);
      final back = Task.fromJson(t.toJson());
      expect(back.companionOf, 'main');
      expect(back.companionLevel, 2);
    });
  });

  group('level up anticipato: 4 giorni al 100% piu un margine', () {
    final today = Dates.today();
    Task mk(String id,
            {TaskKind kind = TaskKind.measure,
            double target = 10,
            int start = 6,
            int end = 16,
            int sinceDays = 5}) =>
        Task(
          id: id,
          name: id,
          iconKey: 'check',
          description: '',
          days: const [0, 1, 2, 3, 4, 5, 6],
          criteria: const [],
          kind: kind,
          reward: RewardCurve.linear,
          target: target,
          startMin: start * 60,
          endMin: end * 60,
          createdOn: Dates.addDays(today, -sinceDays),
          streakSince: Dates.addDays(today, -sinceDays),
          level: 0,
        );

    // [values] dal piu' vecchio a ieri; [minutes] orario di completamento.
    AppData with1(Task t, List<double> values, {List<int>? minutes}) {
      final n = values.length;
      final log = <String, Map<String, double>>{};
      final doneAt = <String, Map<String, int>>{};
      for (var i = 0; i < n; i++) {
        final k = Dates.key(Dates.addDays(today, -(n - i)));
        log[k] = {t.id: values[i]};
        if (minutes != null) doneAt[k] = {t.id: minutes[i]};
      }
      return buildEmptyData().copyWith(
        tasks: [t],
        coreIds: [t.id],
        log: log,
        doneAt: doneAt,
        presentDays: log.keys.toSet(),
        onboarding: OnboardingState.finished,
      );
    }

    test('il minimo sale a 4', () {
      expect(SabusScoring.upgradeFloor, 4);
    });

    test('tre giorni non bastano, anche oltre il 150%', () {
      final t = mk('n', sinceDays: 3);
      final d = with1(t, [15, 15, 15]);
      expect(d.earlyUpgradeProgress(t).days, 3);
      expect(d.earlyUpgradeAvailable(t), isFalse);
    });

    test('number: 4 giorni al 100% e sempre +50% sbloccano', () {
      final t = mk('n', start: 0, end: 0); // nessuna finestra fissa utile
      final d = with1(t, [15, 16, 15, 20]);
      expect(d.earlyMarginOf(t), EarlyMargin.overTarget);
      expect(d.earlyUpgradeAvailable(t), isTrue);
      expect(d.levelUpOpen(t), isTrue);
    });

    test('number: un giorno solo al target non basta', () {
      final t = mk('n', start: 0, end: 0);
      final d = with1(t, [15, 16, 10, 20]);
      expect(d.earlyUpgradeProgress(t).days, 1);
      expect(d.earlyUpgradeAvailable(t), isFalse);
    });

    test('a orario: serve il primo 30% della finestra', () {
      // Finestra 6-16: il primo 30% finisce alle 9:00 (540).
      final t = mk('c', kind: TaskKind.complete, target: 1);
      final early = with1(t, [1, 1, 1, 1], minutes: [400, 420, 540, 380]);
      expect(early.earlyMarginOf(t), EarlyMargin.window);
      expect(early.earlyUpgradeAvailable(t), isTrue);
      final late = with1(t, [1, 1, 1, 1], minutes: [400, 420, 700, 380]);
      expect(late.earlyUpgradeAvailable(t), isFalse);
    });

    test('number a orario: basta uno dei due margini', () {
      final t = mk('n');
      final d = with1(t, [15, 10, 10, 15], minutes: [800, 400, 400, 800]);
      expect(d.earlyMarginOf(t), EarlyMargin.overOrWindow);
      expect(d.earlyUpgradeAvailable(t), isTrue);
    });

    test('mantenimento: bastano 4 giorni al 100% di salute', () {
      final t = mk('m', kind: TaskKind.maintenance, target: 0);
      final d = with1(t, [0, 0, 0, 0]);
      expect(d.earlyMarginOf(t), EarlyMargin.none);
      expect(d.earlyUpgradeAvailable(t), isTrue);
    });

    test('la salute sotto il 100% blocca l anticipato', () {
      final t = mk('m', kind: TaskKind.maintenance, target: 0, sinceDays: 10)
          .copyWith(rustSince: Dates.addDays(today, -10));
      // Un mancato 5 giorni fa: la ruggine non e' ancora tornata a zero.
      final d = with1(t, [0, 0, 0, 0, 0, 1, 0, 0, 0, 0]);
      expect(d.healthOn(t, Dates.addDays(today, -4)), lessThan(0.995));
      expect(d.earlyUpgradeProgress(t).days, 3);
      expect(d.earlyUpgradeAvailable(t), isFalse);
    });

    test('il target proposto parte dal valore reale', () {
      final t = mk('n', start: 0, end: 0);
      expect(with1(t, [15, 16, 15.5, 20]).suggestedTarget(t), 15);
      // Sotto il +50% resta la regola standard.
      expect(with1(t, [15, 12, 15, 20]).suggestedTarget(t), isNull);
    });

    test('fuori orario la task col level up resta nei Disponibili', () {
      final now = DateTime.now().hour;
      // Finestra gia' chiusa (o non ancora aperta) adesso.
      final t = now >= 2
          ? mk('n', start: 0, end: 1)
          : mk('n', start: 22, end: 23);
      final d = with1(t, [15, 16, 15, 20]);
      expect(d.inWindowNow(t), isFalse);
      expect(d.earlyUpgradeAvailable(t), isTrue);
      expect(d.evolvePending(t), isTrue);
      expect(d.tasksForFilter(HomeFilter.disponibili).map((x) => x.id),
          contains('n'));
    });
  });

  group('salute: le task fuori scope non arrugginiscono', () {
    final today = Dates.today();
    Task mk(String id, {List<int> days = const [0, 1, 2, 3, 4, 5, 6]}) => Task(
          id: id,
          name: id,
          iconKey: 'check',
          description: '',
          days: days,
          criteria: const [],
          kind: TaskKind.complete,
          reward: RewardCurve.linear,
          target: 1,
          startMin: 0,
          endMin: 60,
          createdOn: Dates.addDays(today, -10),
          streakSince: Dates.addDays(today, -10),
          level: 0,
        );
    // Ultimi 6 giorni presenti; si fa solo la task "a" (nell'ambiente attivo).
    AppData base(Task a, Task b, {Map<String, List<String>>? scope}) {
      final log = <String, Map<String, double>>{};
      for (var i = 1; i <= 6; i++) {
        log[Dates.key(Dates.addDays(today, -i))] = {a.id: 1};
      }
      return buildEmptyData().copyWith(
        tasks: [a, b],
        coreIds: const [],
        places: [
          Place(id: 'p1', name: 'Casa', glyphKey: 'home', description: '', useCore: false, taskIds: [a.id]),
          Place(id: 'p2', name: 'Ufficio', glyphKey: 'home', description: '', useCore: false, taskIds: [b.id]),
        ],
        activePlaceId: 'p1',
        log: log,
        presentDays: log.keys.toSet(),
        scopeDays: scope,
        onboarding: OnboardingState.finished,
      );
    }

    test('una task di un ambiente non attivo resta in salute', () {
      final a = mk('a'), b = mk('b');
      final scope = {
        for (var i = 1; i <= 6; i++)
          Dates.key(Dates.addDays(today, -i)): ['a'],
      };
      final d = base(a, b, scope: scope);
      expect(d.foldRust(b), 0);
      expect(d.healthOn(b, Dates.addDays(today, -1)), 1.0);
    });

    test('se era in scope e non e fatta, arrugginisce', () {
      final a = mk('a'), b = mk('b');
      final scope = {
        for (var i = 1; i <= 6; i++)
          Dates.key(Dates.addDays(today, -i)): ['a', 'b'],
      };
      expect(base(a, b, scope: scope).foldRust(b), greaterThan(0));
    });

    test('i giorni non previsti non arrugginiscono', () {
      final a = mk('a');
      // Prevista solo in un giorno della settimana che non e' tra gli ultimi 6.
      final skip = Dates.weekdayIndex(today);
      final b = mk('b', days: [skip]);
      final scope = {
        for (var i = 1; i <= 6; i++)
          Dates.key(Dates.addDays(today, -i)): ['a', 'b'],
      };
      expect(base(a, b, scope: scope).foldRust(b), 0);
    });

    test('lo scope di oggi si registra e si serializza', () {
      final a = mk('a'), b = mk('b');
      final d = base(a, b).withScopeRecorded();
      expect(d.scopeDays[Dates.key(today)], ['a']);
      final back = AppData.fromJson(d.toJson());
      expect(back.scopeDays[Dates.key(today)], ['a']);
      // Cambio ambiente in giornata: lo scope si somma.
      final d2 = d.copyWith(activePlaceId: 'p2').withScopeRecorded();
      expect(d2.scopeDays[Dates.key(today)]!.toSet(), {'a', 'b'});
    });
  });

  group('grafico: un punto per giorno, i giorni senza dati esclusi', () {
    final d0 = DateTime(2026, 12, 1);
    test('i buchi diventano un taglio con i giorni mancanti', () {
      final pts = buildDayPoints(
        first: d0,
        last: DateTime(2026, 12, 8),
        value: (d) => (d.day == 3 || d.day == 4 || d.day == 5) ? null : 50,
      );
      expect(pts.map((p) => p.day.day), [1, 2, 6, 7, 8]);
      expect(pts[2].cutBefore, 3);
      expect(pts.where((p) => p.cutBefore > 0).length, 1);
    });

    test('i giorni non previsti non sono un taglio', () {
      final pts = buildDayPoints(
        first: d0,
        last: DateTime(2026, 12, 7),
        expected: (d) => d.day.isOdd,
        value: (d) => d.day.isOdd ? 10 : null,
      );
      expect(pts.length, 4);
      expect(pts.every((p) => p.cutBefore == 0), isTrue);
    });
  });

  test('il grafico usa i punti del giorno, bonus incluso', () {
    final seed = buildProxyData();
    final y = Dates.addDays(Dates.today(), -1);
    final pts = seed.dayTotalPoints(y);
    if (pts != null) {
      final base = seed.ledger[Dates.key(y)] ?? seed.dayPoints(y);
      expect(pts, closeTo(base * (1 + seed.dayBonusEffective(y)), 1e-9));
      expect(pts, greaterThanOrEqualTo(base));
    }
    expect(buildEmptyData().dayTotalPoints(Dates.today()), isNull);
  });

  test('bonus lineare a tratti: 30% a 0.4, 60% a 1.2, massimo 80%', () {
    double f(double g) => SabusScoring.bonusCurve(g);
    expect(f(0), 0);
    expect(f(0.2), closeTo(0.15, 1e-9));
    expect(f(0.4), closeTo(0.30, 1e-9));
    expect(f(0.8), closeTo(0.45, 1e-9));
    expect(f(1.2), closeTo(0.60, 1e-9));
    expect(f(2), 0.80);
    expect(f(3), 0.80);
  });
}
