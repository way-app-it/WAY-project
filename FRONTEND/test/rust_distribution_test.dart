import 'package:flutter_test/flutter_test.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/data/dates.dart';

void main() {
  final seed = buildProxyData();
  // Task la cui ruggine salvata non viene toccata dal giorno vivo.
  final scope = seed
      .tasksInScope()
      .where((t) =>
          !t.archived &&
          seed.derivedRust(t.copyWith(rust: 0.9)) == 0.9 &&
          seed.derivedRust(t.copyWith(rust: 0.5)) == 0.5 &&
          seed.derivedRust(t.copyWith(rust: 0.1)) == 0.1)
      .toList();

  AppData withRust(Map<String, double> rust) => seed.copyWith(tasks: [
        for (final t in seed.tasks) t.copyWith(rust: rust[t.id] ?? 0.0)
      ]);

  test('nessuna ruggine: distribuzione vuota', () {
    expect(withRust({}).rustDistribution(), isEmpty);
  });

  test('ordinata per peso, quote che sommano a 1, leggera a 0', () {
    expect(scope.length, greaterThanOrEqualTo(3));
    final d = withRust({
      scope[0].id: 0.5,
      scope[1].id: 0.9,
      scope[2].id: 0.1, // salute 90%: ruggine leggera, non pesa
    }).rustDistribution();
    expect(d.map((e) => e.task.id), [scope[1].id, scope[0].id, scope[2].id]);
    expect(d.last.share, 0.0);
    expect(d.last.impact, 0.0);
    final sum = d.fold(0.0, (a, e) => a + e.share);
    expect(sum, closeTo(1.0, 1e-9));
    expect(d.first.share, greaterThan(d[1].share));
  });

  test('il peso e\' lo stesso della ruggine dell\'ambiente', () {
    final data = withRust({scope[0].id: 0.5, scope[1].id: 0.7});
    final total =
        data.rustDistribution().fold(0.0, (a, e) => a + e.impact);
    expect(data.environmentRust(),
        closeTo((total / SabusScoring.rustBonusSpan).clamp(0.0, 1.0), 1e-9));
  });

  test('bonus: quote che sommano a 1, coerenti con il grezzo del giorno', () {
    final day = Dates.today();
    final d = seed.bonusDistribution(day);
    final raw = seed.dayConsistencyRaw(day) + seed.daySurplusFraction(day);
    final sum = d.fold(0.0, (a, e) => a + e.consistency + e.surplus);
    expect(sum, closeTo(raw, 1e-9));
    if (d.isNotEmpty) {
      expect(d.fold(0.0, (a, e) => a + e.share), closeTo(1.0, 1e-9));
      for (var i = 1; i < d.length; i++) {
        expect(d[i - 1].share, greaterThanOrEqualTo(d[i].share));
      }
    }
  });
}
