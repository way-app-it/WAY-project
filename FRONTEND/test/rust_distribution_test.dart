import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/theme/way_colors.dart';
import 'package:way/data/dates.dart';
import 'package:way/widgets/bonus_distribution_card.dart';
import 'package:way/widgets/rust_distribution_card.dart';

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

  test('oltre le prime fette il resto finisce in "Altre"', () {
    const c = WayColors.dark;
    final dist = [
      for (var i = 0; i < kRustDistSlices + 2; i++)
        (task: scope[0], rust: 0.9, impact: 1.0, share: 1 / (kRustDistSlices + 2)),
    ];
    final s = rustSlices(c, dist);
    expect(s.length, kRustDistSlices + 1);
    expect(s.last.task, isNull);
    expect(s.last.share, closeTo(2 / (kRustDistSlices + 2), 1e-9));
  });

  test('una quota che arrotonda a 0% non ha fetta e sta con le leggere', () {
    const c = WayColors.dark;
    final dist = [
      (task: scope[0], rust: 0.9, impact: 1.0, share: 0.996),
      (task: scope[1], rust: 0.25, impact: 0.004, share: 0.004),
      (task: scope[2], rust: 0.1, impact: 0.0, share: 0.0),
    ];
    expect(rustDistWeighs(0.004), isFalse);
    expect(rustDistWeighs(0.005), isTrue);
    final s = rustSlices(c, dist);
    expect(s.length, 1);
    expect(s.single.task, scope[0]);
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

  testWidgets('la card si costruisce con e senza ruggine', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final data in [
      withRust({}),
      withRust({
        for (var i = 0; i < scope.length; i++)
          scope[i].id: [0.9, 0.7, 0.5, 0.1][i % 4],
      }),
    ]) {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        bootstrapProvider.overrideWithValue(
            Bootstrap(mode: PrototypeMode.zero, data: data)),
      ]);
      addTearDown(c.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: L10nScope(
          strings: const S(AppLang.it),
          child: MaterialApp(
            theme: WayTheme.build(),
            home: const Scaffold(
                body: SingleChildScrollView(
                    padding: EdgeInsets.all(18),
                    child: RepaintBoundary(
                        child: Column(children: [
                      BonusDistributionCard(),
                      RustDistributionCard(),
                    ])))),
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(RustDistributionCard), findsOneWidget);
      expect(find.byType(BonusDistributionCard), findsOneWidget);
    }
    await tester.pump(const Duration(seconds: 3));
  });
}
