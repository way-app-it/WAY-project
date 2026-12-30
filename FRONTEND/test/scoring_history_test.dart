import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/state/providers.dart';
import 'package:way/widgets/time_window_picker.dart';

Task _task(String id,
        {List<int> days = const [0, 1, 2, 3, 4, 5, 6],
        DomainPeriod period = DomainPeriod.daily,
        int level = 0,
        int sinceDays = 120}) =>
    Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: days,
      criteria: const [],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      period: period,
      level: level,
      startMin: 0,
      endMin: 24 * 60,
      createdOn: Dates.addDays(Dates.today(), -sinceDays),
    );

/// Storico perfetto: ogni task fatta in ogni suo giorno attivo per [days]
/// giorni (le settimanali una volta a settimana, il primo giorno utile).
Map<String, Map<String, double>> _perfectLog(List<Task> tasks, int days) {
  final log = <String, Map<String, double>>{};
  final doneWeek = <String>{};
  for (var i = days; i >= 0; i--) {
    final d = Dates.addDays(Dates.today(), -i);
    for (final t in tasks) {
      if (!t.activeOn(d)) continue;
      if (t.period == DomainPeriod.weekly) {
        final wk = '${t.id}|${Dates.key(Dates.mondayOf(d))}';
        if (!doneWeek.add(wk)) continue;
      }
      (log[Dates.key(d)] ??= {})[t.id] = 1;
    }
  }
  return log;
}

Set<String> _present(int days) => {
      for (var i = days; i >= 0; i--)
        Dates.key(Dates.addDays(Dates.today(), -i)),
    };

void main() {
  group('finestra oraria a 5 minuti', () {
    test('il JSON vecchio in ore diventa minuti', () {
      final t = Task.fromJson({
        'id': 'a',
        'name': 'a',
        'start': 7,
        'end': 9,
        'levelHistory': [
          {
            'criteria': const [],
            'kind': 'complete',
            'target': 1,
            'days': const [0],
            'start': 6,
            'end': 8,
            'period': 'daily',
            'windowMinutes': 120,
          }
        ],
      });
      expect(t.startMin, 7 * 60);
      expect(t.endMin, 9 * 60);
      final old = t.restoredFrom(t.levelHistory.first);
      expect(old.startMin, 6 * 60);
      expect(old.endMin, 8 * 60);
    });

    test('i minuti fanno il giro del JSON (con le ore per le versioni vecchie)',
        () {
      final t = _task('a').copyWith(startMin: 7 * 60 + 35, endMin: 9 * 60 + 5);
      final j = t.toJson();
      expect(j['startMin'], 455);
      expect(j['endMin'], 545);
      expect(j['start'], 7);
      expect(j['end'], 10); // fine arrotondata per eccesso: non accorcia
      final back = Task.fromJson(j);
      expect(back.startMin, 455);
      expect(back.endMin, 545);
      final snap = t.levelSnapshot();
      expect(t.copyWith(startMin: 0, endMin: 60).restoredFrom(snap).startMin,
          455);
    });

    test('hhmm e passi da 5 minuti', () {
      expect(hhmm(0), '00:00');
      expect(hhmm(7 * 60 + 5), '07:05');
      expect(hhmm(24 * 60), '24:00');
      expect(snapMinute(7 * 60 + 7), 7 * 60 + 5);
      expect(snapMinute(7 * 60 + 8), 7 * 60 + 10);
      expect(snapMinute(-20), 0);
      expect(snapMinute(25 * 60), 24 * 60);
    });

    test('inizio e fine non si incrociano mai', () {
      // L'inizio oltre la fine spinge avanti la fine.
      var w = withStart(10 * 60, 9 * 60);
      expect(w.start, 10 * 60);
      expect(w.end, 10 * 60 + 5);
      // La fine prima dell'inizio tira indietro l'inizio.
      w = withEnd(10 * 60, 8 * 60 + 30);
      expect(w.end, 8 * 60 + 30);
      expect(w.start, 8 * 60 + 25);
      // Ai bordi della giornata resta almeno un passo.
      w = withStart(24 * 60, 24 * 60);
      expect(w.start, 24 * 60 - 5);
      expect(w.end, 24 * 60);
      w = withEnd(0, 0);
      expect(w.start, 0);
      expect(w.end, 5);
    });

    test('il margine anticipato usa i minuti della finestra', () {
      final today = Dates.today();
      final y = Dates.addDays(today, -1);
      // Finestra 07:30-08:10 (40 min): il primo 30% finisce alle 07:42.
      final t = _task('a').copyWith(startMin: 450, endMin: 490);
      AppData at(int minute) => buildEmptyData().copyWith(
            tasks: [t],
            coreIds: ['a'],
            log: {
              Dates.key(y): {'a': 1}
            },
            doneAt: {
              Dates.key(y): {'a': minute}
            },
          );
      expect(at(460).earlyInWindowOn(t, y), isTrue);
      expect(at(445).earlyInWindowOn(t, y), isNull); // prima dell'apertura
      expect(at(470).earlyInWindowOn(t, y), isFalse);
    });
  });

  group('bonus proporzionato alla frequenza settimanale', () {
    test('a parita di costanza nel tempo, il bonus di una settimana segue la '
        'frequenza', () {
      final daily = _task('daily');
      final three = _task('three', days: const [0, 2, 4]);
      final weekly = _task('weekly', period: DomainPeriod.weekly);
      final tasks = [daily, three, weekly];
      // 3 settimane piene di storico: tutte sotto il tetto dei 30 giorni.
      final data = buildEmptyData().copyWith(
        tasks: tasks,
        coreIds: [for (final t in tasks) t.id],
        log: _perfectLog(tasks, 27),
        presentDays: _present(27),
      );
      // Streak in giorni equivalenti: stessa durata di costanza.
      final today = Dates.today();
      double weekSum(Task t) {
        var s = 0.0;
        final monday = Dates.addDays(Dates.mondayOf(today), -7);
        for (var i = 0; i < 7; i++) {
          final d = Dates.addDays(monday, i);
          if (t.activeOn(d)) s += data.taskConsistencyOn(t, d);
        }
        return s;
      }

      final wDaily = weekSum(daily);
      final wThree = weekSum(three);
      final wWeekly = weekSum(weekly);
      expect(wDaily, greaterThan(0));
      // Stessa settimana, streak diversi giorno per giorno: tolleranza larga
      // sul rapporto, ma l'ordine di grandezza e' quello della frequenza
      // (prima del fix la settimanale stava a ~1/49 e la 3 giorni a ~9/49).
      expect(wThree / wDaily, closeTo(3 / 7, 0.08));
      expect(wWeekly / wDaily, closeTo(1 / 7, 0.05));
    });

    test('la quota per giorno: giornaliera piena, settimanale spalmata', () {
      final data = buildEmptyData();
      final d = Dates.today();
      expect(data.bonusFreq(_task('a'), d), 1);
      expect(data.bonusFreq(_task('b', days: const [0, 3]), d), 1);
      expect(
          data.bonusFreq(_task('c', period: DomainPeriod.weekly), d), 1 / 7);
      expect(
          data.bonusFreq(
              _task('d', days: const [5, 6], period: DomainPeriod.weekly), d),
          1 / 2);
      // Streak in giorni: 6 occorrenze di una task a 3 giorni = 2 settimane.
      expect(data.streakDays(_task('e', days: const [0, 2, 4]), d, 6), 14);
      expect(data.streakDays(_task('f', period: DomainPeriod.weekly), d, 3),
          21);
    });

    test('il tetto dei 30 vale in giorni anche per le task poco frequenti', () {
      final weekly = _task('w', period: DomainPeriod.weekly, sinceDays: 400);
      final data = buildEmptyData().copyWith(
        tasks: [weekly],
        coreIds: ['w'],
        log: _perfectLog([weekly], 300),
        presentDays: _present(300),
      );
      final d = Dates.today();
      final s = data.derivedStreak(weekly, asOf: d);
      expect(s, greaterThan(5));
      expect(data.taskConsistencyOn(weekly, d),
          closeTo(30 * SabusScoring.bonusK / 7, 1e-9));
    });
  });

  group('lo storico resta quello dell\'ambiente di quel giorno', () {
    // Due ambienti: Casa (task fatte con costanza) e Palestra (task mai
    // fatte, quindi arrugginita). Lo storico e' stato vissuto in Casa.
    final home = _task('home');
    final gym = _task('gym');
    const placeHome = Place(
        id: 'pHome',
        name: 'Casa',
        glyphKey: 'home',
        description: '',
        useCore: false,
        taskIds: ['home']);
    const placeGym = Place(
        id: 'pGym',
        name: 'Palestra',
        glyphKey: 'home',
        description: '',
        useCore: false,
        taskIds: ['gym']);

    AppData lived() {
      final days = 20;
      return buildEmptyData().copyWith(
        tasks: [home, gym],
        coreIds: const [],
        places: const [placeHome, placeGym],
        activePlaceId: 'pHome',
        log: _perfectLog([home], days),
        presentDays: _present(days),
        scopeDays: {
          for (var i = days; i >= 1; i--)
            Dates.key(Dates.addDays(Dates.today(), -i)): const ['home'],
        },
        scopeLast: {
          for (var i = days; i >= 1; i--)
            Dates.key(Dates.addDays(Dates.today(), -i)): const ['home'],
        },
      );
    }

    test('cambiare ambiente non cambia punti, bonus e ruggine dei giorni '
        'passati', () {
      final before = lived();
      final after = before.copyWith(activePlaceId: 'pGym');
      for (var i = 1; i <= 10; i++) {
        final d = Dates.addDays(Dates.today(), -i);
        expect(after.dayPoints(d), before.dayPoints(d));
        expect(after.expectedPointsFor(d), before.expectedPointsFor(d));
        expect(after.dayBonusEffective(d), before.dayBonusEffective(d));
        expect(after.bonusHealthOn(d), before.bonusHealthOn(d));
        expect(after.dayPercentSabus(d), before.dayPercentSabus(d));
        expect(after.dayTotalPoints(d), before.dayTotalPoints(d));
      }
      // Giorni passati in Casa: tutto fatto, bonus attivo, nessuna ruggine.
      final y = Dates.addDays(Dates.today(), -1);
      expect(after.dayPercentSabus(y), greaterThanOrEqualTo(100));
      expect(after.dayBonusEffective(y), greaterThan(0));
      expect(after.bonusHealthOn(y), 1);
      // Oggi invece segue l'ambiente attivo.
      expect(after.tasksFor(Dates.today()).map((t) => t.id), ['gym']);
    });

    test('a meta giornata conta lo scope con cui il giorno si e chiuso', () {
      final y = Dates.addDays(Dates.today(), -1);
      final k = Dates.key(y);
      final d = lived().copyWith(
        // Ieri: prima Palestra (unione), poi chiuso in Casa.
        scopeDays: {...lived().scopeDays, k: const ['gym', 'home']},
        scopeLast: {...lived().scopeLast, k: const ['home']},
      );
      expect(d.tasksInScopeOn(y).map((t) => t.id), ['home']);
      // Senza scopeLast (salvataggi di prima) si usa l'unione registrata.
      final legacy = d.copyWith(scopeLast: const {});
      expect(legacy.tasksInScopeOn(y).map((t) => t.id).toSet(),
          {'gym', 'home'});
    });

    test('il bonus sigillato di un giorno passato non si ricalcola', () {
      final y = Dates.addDays(Dates.today(), -1);
      final d = lived().copyWith(ledgerBonus: {Dates.key(y): 0.123});
      expect(d.dayBonusEffective(y), 0.123);
      // Oggi non e' mai sigillato.
      final t = Dates.today();
      final live = lived().copyWith(ledgerBonus: {Dates.key(t): 0.9});
      expect(live.dayBonusEffective(t), isNot(0.9));
    });

    test('il salvataggio registra lo scope di fine giornata', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        bootstrapProvider.overrideWithValue(
            Bootstrap(mode: PrototypeMode.zero, data: lived())),
      ]);
      addTearDown(c.dispose);
      final n = c.read(appProvider.notifier);
      final today = Dates.key(Dates.today());
      // All'avvio i giorni passati vengono sigillati, bonus compreso.
      final y = Dates.key(Dates.addDays(Dates.today(), -1));
      expect(c.read(appProvider).ledgerBonus.containsKey(y), isTrue);
      final sealedBonus = c.read(appProvider).ledgerBonus[y];

      n.activatePlace('pGym');
      expect(c.read(appProvider).scopeLast[today], ['gym']);
      n.activatePlace('pHome');
      expect(c.read(appProvider).scopeLast[today], ['home']);
      expect(c.read(appProvider).scopeDays[today]!.toSet(), {'gym', 'home'});
      // Il sigillo di ieri non si e' mosso coi cambi d'ambiente.
      expect(c.read(appProvider).ledgerBonus[y], sealedBonus);
    });
  });

  group('ruggine del mantenimento pesata sui requisiti violati (#45)', () {
    final today = Dates.today();
    String day(int ago) => Dates.key(Dates.addDays(today, -ago));
    Criterion cr(String t) => Criterion(id: t, text: t);
    // Livello 2: "a" c'e' dal livello 0, "b" dal livello 1, "c" e' nuovo.
    final mant = _task('m', sinceDays: 30).copyWith(
      kind: TaskKind.maintenance,
      level: 2,
      criteria: [cr('a'), cr('B '), cr('c')],
      levelHistory: [
        {
          ...const {'kind': 'maintenance', 'target': 1.0, 'period': 'daily'},
          'days': const [0, 1, 2, 3, 4, 5, 6],
          'windowMinutes': 120,
          'criteria': [cr('a').toJson()],
          'until': day(20),
        },
        {
          ...const {'kind': 'maintenance', 'target': 1.0, 'period': 'daily'},
          'days': const [0, 1, 2, 3, 4, 5, 6],
          'windowMinutes': 120,
          'criteria': [cr('a').toJson(), cr('b').toJson()],
          'until': day(10),
        },
      ],
    );
    double rustWith(int mask) => buildEmptyData()
        .copyWith(
          tasks: [mant],
          coreIds: const ['m'],
          log: {
            day(3): {'m': mask.toDouble()},
          },
          // Pochi giorni alle spalle: nessuna serie che attutisce.
          presentDays: _present(4),
        )
        .foldRustUpTo(mant, Dates.addDays(today, -3));

    test('anzianita\' dei requisiti per livello', () {
      expect(mant.criteriaAgeOn(Dates.addDays(today, -3)), [2, 1, 0]);
      expect(mant.criteriaAgeOn(Dates.addDays(today, -15)), [1, 0]);
      expect(mant.criteriaAgeOn(Dates.addDays(today, -25)), [0]);
    });

    test('un solo requisito nuovo violato = passo base', () {
      expect(rustWith(4), closeTo(SabusScoring.rustGrowK, 1e-9));
    });

    test('piu\' requisiti violati = piu\' ruggine', () {
      expect(rustWith(4 | 2), greaterThan(rustWith(2)));
      expect(rustWith(7), greaterThan(rustWith(4 | 2)));
      expect(rustWith(7), lessThan(1));
    });

    test('i requisiti piu\' vecchi pesano di piu\'', () {
      expect(rustWith(1), greaterThan(rustWith(2)));
      expect(rustWith(2), greaterThan(rustWith(4)));
    });

    test('settimanale: conta il giorno migliore (logica OR)', () {
      final w = mant.copyWith(period: DomainPeriod.weekly);
      final sunday = Dates.addDays(
          Dates.mondayOf(Dates.addDays(today, -7)), 6);
      final log = <String, Map<String, double>>{
        for (var i = 0; i < 7; i++)
          Dates.key(Dates.addDays(sunday, -i)): {'m': 7.0},
      };
      // Un solo giorno con un solo requisito (nuovo) violato.
      log[Dates.key(Dates.addDays(sunday, -2))] = {'m': 4.0};
      final d = buildEmptyData().copyWith(
        tasks: [w],
        coreIds: const ['m'],
        log: log,
        presentDays: _present(30),
      );
      expect(d.missSeverity(w, sunday), 1);
    });

    test('le altre task restano al passo base', () {
      final t = _task('x', sinceDays: 30);
      final d = buildEmptyData().copyWith(
        tasks: [t],
        coreIds: const ['x'],
        log: {
          for (var i = 1; i <= 30; i++)
            if (i != 3) day(i): {'x': 1.0},
        },
        presentDays: _present(30),
      );
      expect(d.missSeverity(t, Dates.addDays(today, -3)), 1);
    });
  });

  group('una serie lunga attutisce la mancata', () {
    final today = Dates.today();
    String day(int ago) => Dates.key(Dates.addDays(today, -ago));
    final t = _task('x');

    /// Presente per gli ultimi [present] giorni, mancata solo nei [missed].
    AppData data(Task t, int present, Set<int> missed) =>
        buildEmptyData().copyWith(
          tasks: [t],
          coreIds: const ['x'],
          log: {
            for (var i = 0; i <= present; i++)
              if (!missed.contains(i)) day(i): {'x': 1.0},
          },
          presentDays: _present(present),
        );
    double rust(int run, {Task? task}) => data(task ?? t, run + 1, {1})
        .foldRustUpTo(task ?? t, Dates.addDays(today, -1));

    test('senza serie il passo resta quello base', () {
      expect(rust(0), closeTo(SabusScoring.rustGrowK, 1e-9));
      expect(rust(3), closeTo(SabusScoring.rustGrowK, 1e-9));
    });

    test('piu\' lunga la serie, meno pesa, ma si vede sempre', () {
      expect(rust(7), lessThan(rust(3)));
      expect(rust(16), lessThan(rust(7)));
      expect(rust(50), lessThan(rust(16)));
      expect(rust(50),
          closeTo(SabusScoring.rustGrow(0, SabusScoring.rustShieldFloor), 1e-9));
    });

    test('il peso si dimezza a 10 giorni di fila', () {
      final d = data(t, 1, const {});
      expect(d.rustShield(t, today, 10), closeTo(0.5, 1e-9));
    });

    test('un level up non toglie la protezione', () {
      final up = t.copyWith(streakSince: Dates.addDays(today, -4));
      expect(rust(16, task: up), closeTo(rust(16), 1e-9));
    });

    test('la seconda mancata di fila pesa tutta', () {
      final d = data(t, 18, {1, 2});
      final first = d.foldRustUpTo(t, Dates.addDays(today, -2));
      expect(d.foldRustUpTo(t, Dates.addDays(today, -1)),
          closeTo(SabusScoring.rustGrow(first, 1), 1e-9));
    });

    test('chi sbaglia un giorno su tre non e\' protetto', () {
      final missed = {for (var i = 1; i <= 30; i += 3) i};
      var r = 0.0;
      for (var i = 30; i >= 1; i--) {
        // Due riuscite, una mancata: ripara due passi, poi cresce intero.
        if (i % 3 == 0) r = SabusScoring.rustRepair(r, 1, 1);
        if (i % 3 == 2) r = SabusScoring.rustRepair(r, 2, 1);
        if (i % 3 == 1) r = SabusScoring.rustGrow(r, 1);
      }
      expect(
          data(t, 30, missed).foldRustUpTo(t, Dates.addDays(today, -1)),
          closeTo(r, 1e-9));
    });

    test('mancata di oggi: stessa ruggine oggi e domani', () {
      final m = t.copyWith(kind: TaskKind.complete, endMin: 0);
      final d = data(m, 16, {0});
      final live = m.copyWith(rust: d.foldRust(m));
      expect(d.derivedRust(live), closeTo(d.foldRustUpTo(m, today), 1e-9));
    });

    test('dopo una review la serie di prima non protegge', () {
      final m = t.copyWith(
          endMin: 0, rustSince: Dates.addDays(today, -1));
      final d = data(m, 16, {0});
      final live = m.copyWith(rust: d.foldRust(m));
      expect(d.derivedRust(live), closeTo(SabusScoring.rustGrowK, 1e-9));
      expect(d.foldRustUpTo(m, today), closeTo(d.derivedRust(live), 1e-9));
    });
  });

  test('level up senza data: una review non sposta lo storico', () {
    final today = Dates.today();
    DateTime ago(int n) => Dates.addDays(today, -n);
    Criterion cr(String t) => Criterion(id: t, text: t);
    // Salita 20 giorni fa (snapshot senza "until"), review 1 giorno fa.
    final t = _task('m').copyWith(
      kind: TaskKind.maintenance,
      level: 1,
      criteria: [cr('a'), cr('b')],
      streakSince: ago(1),
      editableUntil: ago(20).add(const Duration(hours: 25)),
      levelHistory: [
        {
          ...const {'kind': 'maintenance', 'target': 1.0, 'period': 'daily'},
          'days': const [0, 1, 2, 3, 4, 5, 6],
          'windowMinutes': 120,
          'criteria': [cr('a').toJson()],
        },
      ],
    );
    expect(t.configOn(ago(10)).criteria.length, 2);
    expect(t.configOn(ago(21)).criteria.length, 1);
    // Senza review i due indizi coincidono.
    expect(t.copyWith(streakSince: ago(20)).configOn(ago(20)).criteria.length, 2);
  });

  group('codipendente col trigger saltato', () {
    final today = Dates.today();
    final trig = _task('a', sinceDays: 30);
    final dep = _task('b', sinceDays: 30).copyWith(triggerId: 'a');
    AppData data(Map<String, Map<String, double>> log, {Task? trigger}) =>
        buildEmptyData().copyWith(
          tasks: [trigger ?? trig, dep],
          coreIds: const ['a', 'b'],
          log: log,
          presentDays: _present(10),
        );
    String day(int ago) => Dates.key(Dates.addDays(today, -ago));

    test('la ruggine sale anche se il trigger non e\' stato fatto', () {
      final d = data({});
      expect(d.foldRust(dep), greaterThan(0));
      // Stessi giorni mancati del trigger: stessa ruggine.
      expect(d.foldRust(dep), closeTo(d.foldRust(trig), 1e-9));
    });

    test('trigger archiviato: la codipendente resta neutra', () {
      final d = data({}, trigger: trig.copyWith(archived: true));
      expect(d.foldRust(dep), 0);
    });

    test('lo streak si spezza nel giorno col trigger saltato', () {
      final log = {
        for (final ago in [5, 4, 3, 1]) day(ago): {'a': 1.0, 'b': 1.0},
      };
      final d = data(log);
      final yesterday = Dates.addDays(today, -1);
      expect(d.derivedStreak(dep, asOf: yesterday), 1);
      expect(d.derivedStreak(trig, asOf: yesterday), 1);
    });
  });

  group('difficolta delle astinenze (issue 49)', () {
    Task abs(int days) => _task('abs', sinceDays: 120).copyWith(
          kind: TaskKind.abstinence,
          tau: 14,
          streakSince: Dates.addDays(Dates.today(), -days),
        );
    AppData data(Task t) => buildEmptyData().copyWith(
          tasks: [t],
          coreIds: [t.id],
          presentDays: _present(120),
        );

    test('terzi della campana', () {
      expect(SabusScoring.bellShare(0, 14), 0);
      expect(SabusScoring.bellShare(14, 14), closeTo(1, 1e-9));
      expect(SabusScoring.difficultyForBellShare(0.2), Difficulty.easy);
      expect(SabusScoring.difficultyForBellShare(0.5), Difficulty.media);
      expect(SabusScoring.difficultyForBellShare(0.9), Difficulty.hard);
    });

    test('il colore segue la campana: facile, media, difficile al picco',
        () {
      final start = abs(0);
      expect(data(start).difficultyOf(start), Difficulty.easy);
      final rising = abs(2);
      expect(data(rising).difficultyOf(rising), Difficulty.media);
      final peak = abs(14);
      expect(data(peak).difficultyOf(peak), Difficulty.hard);
      final late = abs(80);
      expect(data(late).difficultyOf(late), Difficulty.easy);
    });

    test('le task normali restano legate al livello', () {
      final t = _task('a', level: 5);
      expect(data(t).difficultyOf(t), Difficulty.hard);
    });
  });
}
