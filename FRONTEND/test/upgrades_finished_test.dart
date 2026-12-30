import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/packs.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/task_strip.dart';

// Task che non aspettano piu' upgrade: niente barra (restava al 100% anche a
// serie spezzata), al suo posto la streak, che si azzera davvero.

Task _task({bool locked = false, String? packId, String? seedKey, int level = 2}) =>
    Task(
      id: 't',
      name: 'Prova',
      iconKey: 'broom',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [Criterion(id: 'c1', text: 'tutto')],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: level,
      startMin: 0,
      endMin: 24 * 60,
      locked: locked,
      packId: packId,
      packSeedKey: seedKey,
      createdOn: Dates.addDays(Dates.today(), -40),
    );

/// 20 giorni riusciti; con [broken] ieri e' una mancata (giorno presente).
AppData _data(Task t, {bool broken = false}) => buildEmptyData().copyWith(
      tasks: [t],
      coreIds: [t.id],
      presentDays: {
        for (var i = 0; i <= 20; i++) Dates.key(Dates.addDays(Dates.today(), -i))
      },
      log: {
        for (var i = broken ? 2 : 1; i <= 20; i++)
          Dates.key(Dates.addDays(Dates.today(), -i)): {t.id: 1.0},
      },
    );

Future<void> _pump(WidgetTester tester, AppData d) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final t = d.tasks.single;
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(
          Bootstrap(mode: PrototypeMode.zero, data: d)),
    ],
    child: MaterialApp(
      theme: WayTheme.build(),
      home: Scaffold(body: TaskStrip(task: t, progress: d.upgradeProgress(t))),
    ),
  ));
  await tester.pump();
}

void main() {
  test('consolidata: nessun avanzamento, la streak si spezza', () {
    final t = _task(locked: true);
    final ok = _data(t), ko = _data(t, broken: true);
    expect(ok.upgradesFinished(t), isTrue);
    expect(ok.upgradeProgress(t), isNull);
    expect(ko.upgradeProgress(t), isNull);
    expect(ok.derivedStreak(t), 20);
    expect(ko.derivedStreak(t), 0);
  });

  test('ancora in crescita: la barra resta e segue la streak', () {
    final t = _task();
    expect(_data(t).upgradesFinished(t), isFalse);
    expect(_data(t).upgradeProgress(t), 1.0);
    expect(_data(t, broken: true).upgradeProgress(t), 0.0);
  });

  test('pack: finita solo all ultimo livello', () {
    final pack = habitPacks.firstWhere((p) => p.seeds.any((s) => s.upgrades.isNotEmpty));
    final seed = pack.seeds.firstWhere((s) => s.upgrades.isNotEmpty);
    Task at(int lv) => _task(packId: pack.id, seedKey: seed.localKey, level: lv);
    final last = at(seed.upgrades.length), first = at(0);
    expect(_data(first).upgradesFinished(first), isFalse);
    expect(_data(last).upgradesFinished(last), isTrue);
    expect(_data(last).upgradeProgress(last), isNull);
  });

  test('astinenza: non ha livelli ma tiene la barra verso la conclusione', () {
    final t = _task().copyWith(kind: TaskKind.abstinence);
    expect(_data(t).upgradesFinished(t), isFalse);
    expect(_data(t).upgradeProgress(t), isNotNull);
  });

  testWidgets('lista task: streak al posto della barra', (tester) async {
    await _pump(tester, _data(_task(locked: true)));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('100%'), findsNothing);
    expect(find.text('20'), findsOneWidget);

    await _pump(tester, _data(_task(locked: true), broken: true));
    expect(find.text('0'), findsOneWidget);

    await _pump(tester, _data(_task()));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(StreakTag), findsNothing);
  });
}
