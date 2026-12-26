import 'package:flutter_test/flutter_test.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';

Task _task(String id,
        {int level = 0, double rust = 0, TaskKind kind = TaskKind.complete}) =>
    Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: kind,
      reward: RewardCurve.linear,
      target: 1,
      level: level,
      rust: rust,
      startMin: 0,
      endMin: 24 * 60,
      createdOn: Dates.addDays(Dates.today(), -120),
    );

/// [strong] fatte ogni giorno per 60 giorni (valore [value]); [rusty] mai.
AppData _data(List<Task> strong,
    {List<Task> rusty = const [], double value = 1}) {
  final keys = [
    for (var i = 60; i >= 0; i--) Dates.key(Dates.addDays(Dates.today(), -i)),
  ];
  final tasks = [...strong, ...rusty];
  return buildEmptyData().copyWith(
    tasks: tasks,
    coreIds: [for (final t in tasks) t.id],
    log: {
      for (final k in keys) k: {for (final t in strong) t.id: value},
    },
    presentDays: keys.toSet(),
  );
}

void main() {
  final today = Dates.today();
  List<Task> strong(int n) => [for (var i = 0; i < n; i++) _task('s$i', level: 5)];

  test('una task da sola si ferma al 30%, a qualunque livello', () {
    const expected = {0: 0.1125, 1: 0.225, 2: 0.30, 7: 0.30, 20: 0.30};
    expected.forEach((level, bonus) {
      final d = _data([_task('a', level: level)]);
      expect(d.dayBonusEffective(today), closeTo(bonus, 1e-9),
          reason: 'livello $level');
    });
  });

  test('servono tre task al tetto per il bonus massimo', () {
    expect(_data(strong(2)).dayBonusEffective(today), closeTo(0.45, 1e-9));
    expect(_data(strong(3)).dayBonusEffective(today), closeTo(0.60, 1e-9));
    expect(_data(strong(8)).dayBonusEffective(today), closeTo(0.60, 1e-9));
  });

  test('l\'eccedenza delle number sta sotto lo stesso tetto', () {
    final low = _data([_task('n', kind: TaskKind.measure)], value: 10);
    expect(low.dayConsistencyRaw(today), closeTo(0.15, 1e-9));
    expect(low.daySurplusFraction(today), closeTo(0.25, 1e-9));
    final high =
        _data([_task('n', level: 5, kind: TaskKind.measure)], value: 10);
    expect(high.daySurplusFraction(today), closeTo(0, 1e-9));
    final row = high.bonusDistribution(today).single;
    expect(row.consistency + row.surplus, closeTo(0.4, 1e-9));
  });

  test('il margine oltre il 60% assorbe la ruggine leggera, non quella forte',
      () {
    AppData withRust(int n, double r) =>
        _data(strong(n), rusty: [_task('r', level: 2, rust: r)]);
    // Una mancata: salute dell'ambiente ~92%.
    final light = withRust(5, 0.3);
    expect(light.bonusHealthOn(today), closeTo(1 - 0.125 / 1.5, 1e-9));
    expect(light.dayBonusEffective(today), closeTo(0.60, 1e-9));
    expect(light.dayBonusPaused(today), 0);
    // Senza margine la stessa mancata si sente.
    final bare = withRust(3, 0.3);
    expect(bare.dayBonusEffective(today), closeTo(0.55, 1e-9));
    expect(bare.dayBonusPaused(today), closeTo(0.05, 1e-9));
    // Il margine si ferma all'80%: otto task forti non coprono di piu'.
    final heavy = withRust(8, 1);
    expect(heavy.dayBonusEffective(today), closeTo(0.8 / 3, 1e-9));
    expect(withRust(5, 1).dayBonusEffective(today),
        closeTo(heavy.dayBonusEffective(today), 1e-9));
  });
}
