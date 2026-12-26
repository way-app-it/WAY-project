import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/day_cache.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/screens/home_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/day_chart.dart';
import 'package:way/widgets/week_glance.dart';

DateTime _ago(int n) => Dates.addDays(Dates.today(), -n);

/// Una task fatta nei giorni [done] (giorni fa), creata [age] giorni fa.
AppData _data(int age, Iterable<int> done) => buildEmptyData().copyWith(
      onboarding: OnboardingState.finished,
      tasks: [
        Task(
          id: 't',
          name: 'Lettura',
          iconKey: 'book',
          description: '',
          days: const [0, 1, 2, 3, 4, 5, 6],
          criteria: const [],
          kind: TaskKind.measure,
          reward: RewardCurve.linear,
          target: 10,
          level: 1,
          tau: 14,
          createdOn: _ago(age),
          streakSince: _ago(age),
        ),
      ],
      coreIds: const ['t'],
      log: {
        for (final i in done) Dates.key(_ago(i)): {'t': 10.0},
      },
    );

void main() {
  setUp(DayStatCache.clear);

  test('sette giorni chiusi, oggi escluso', () {
    final pts = lastWeekPoints(_data(30, [for (var i = 0; i <= 30; i++) i]));
    expect([for (final p in pts) p.day], [for (var i = 7; i >= 1; i--) _ago(i)]);
  });

  test('chi ha appena iniziato ha solo i suoi giorni', () {
    expect(lastWeekPoints(_data(0, [0])), isEmpty);
    expect(lastWeekPoints(_data(3, [0, 1, 2, 3])).length, 3);
  });

  Future<int> openHome(WidgetTester tester, AppData data,
      {bool tap = false}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var opened = 0;
    final box = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider
          .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: data)),
    ]);
    addTearDown(box.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: box,
      child: MaterialApp(
        theme: WayTheme.build(),
        builder: (context, child) =>
            L10nScope(strings: const S(AppLang.it), child: child!),
        home: Scaffold(
          body: HomeScreen(
              onOpenPlaces: () {}, onOpenTrend: () => opened++),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    if (tap) await tester.tap(find.byType(WeekGlance));
    return opened;
  }

  final full = [for (var i = 0; i <= 30; i++) i];

  testWidgets('al tocco apre Andamento; il grafico grande non c\'e\' piu\'',
      (tester) async {
    expect(await openHome(tester, _data(30, full), tap: true), 1);
    expect(find.byType(ScrollDayChart), findsNothing);
    expect(find.text('Ultimi 7 giorni'), findsOneWidget);
  });

  testWidgets('entra anche in uno schermo stretto col testo grande',
      (tester) async {
    for (final lang in AppLang.values) {
      await tester.pumpWidget(MaterialApp(
        theme: WayTheme.build(),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: L10nScope(
            strings: S(lang),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  // Card a 320 px, tolti i margini.
                  width: 248,
                  child: WeekGlance(
                      points: lastWeekPoints(_data(30, full)), onTap: () {}),
                ),
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('primo giorno: nessuna riga vuota', (tester) async {
    await openHome(tester, _data(0, [0]));
    expect(find.byType(WeekGlance), findsNothing);
  });
}
