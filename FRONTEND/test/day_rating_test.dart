import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/day_cache.dart';
import 'package:way/data/seed.dart';
import 'package:way/fx/progress_alerts.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/day_rating.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/trend_parts.dart';

/// Rumore gaussiano ripetibile.
double Function() _noise(int seed, double sd) {
  final r = math.Random(seed);
  return () =>
      math.sqrt(-2 * math.log(1 - r.nextDouble())) *
      math.cos(2 * math.pi * r.nextDouble()) *
      sd;
}

/// Quota di giorni per voto, su molte serie di 140 giorni fatte da [level].
Map<DayRating, double> _shares(double Function(int day) level, double sd) {
  final count = {for (final r in DayRating.values) r: 0};
  var n = 0;
  for (var seed = 0; seed < 60; seed++) {
    final noise = _noise(seed, sd);
    final v = [for (var i = 0; i < 140; i++) math.max(0.0, level(i) + noise())];
    for (var i = 70; i < 140; i++) {
      final r = ratingOf(DayReference.of(v.sublist(0, i))!.score(v[i]));
      count[r] = count[r]! + 1;
      n++;
    }
  }
  return {for (final e in count.entries) e.key: e.value / n};
}

double _ramp(int i) => ((i - 60) / 79).clamp(0.0, 1.0);

Task _task(String id) => Task(
      id: id,
      name: id,
      iconKey: 'book',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: 1,
      createdOn: Dates.addDays(Dates.today(), -30),
      streakSince: Dates.addDays(Dates.today(), -30),
    );

/// Quattro task: due fatte ogni giorno passato, [today] quelle fatte oggi.
AppData _data(int today, {int days = 20}) {
  final tasks = [for (var i = 0; i < 4; i++) _task('t$i')];
  return buildEmptyData().copyWith(
    onboarding: OnboardingState.finished,
    tasks: tasks,
    coreIds: [for (final t in tasks) t.id],
    log: {
      for (var d = days; d >= 1; d--)
        Dates.key(Dates.addDays(Dates.today(), -d)): {
          't${d % 4}': 1.0,
          't${(d + 1) % 4}': 1.0,
        },
      Dates.key(Dates.today()): {
        for (var i = 0; i < today; i++) 't$i': 1.0,
      },
    },
  );
}

void main() {
  setUp(DayStatCache.clear);

  group('voto della giornata', () {
    test('premia chi sale e non chi scende', () {
      final up = _shares((i) => 18 + 14 * _ramp(i), 3);
      final down = _shares((i) => 32 - 14 * _ramp(i), 3);
      expect(up[DayRating.farAbove]!, greaterThan(up[DayRating.farBelow]! * 2));
      expect(
          down[DayRating.farBelow]!, greaterThan(down[DayRating.farAbove]! * 2));
      // Simmetrico: ne' severo coi buoni ne' gentile coi cattivi.
      expect(up[DayRating.farAbove]!, closeTo(down[DayRating.farBelow]!, 0.03));
    });

    test('chi e\' stabile prende un voto estremo di rado, anche se oscilla',
        () {
      for (final sd in [3.0, 7.0]) {
        final s = _shares((_) => 25, sd);
        expect(s[DayRating.farAbove]!, lessThan(0.12));
        expect(s[DayRating.farBelow]!, lessThan(0.12));
        expect(s[DayRating.usual]!, greaterThan(0.3));
      }
    });

    test('un calo minimo di chi e\' molto regolare resta nella norma', () {
      final r = DayReference.of(List.filled(20, 30.0))!;
      expect(ratingOf(r.score(29)), DayRating.usual);
      expect(ratingOf(r.score(20)), DayRating.farBelow);
    });

    test('contano solo gli ultimi 14 giorni, e ne servono almeno 7', () {
      expect(DayReference.of(List.filled(kReferenceMinDays - 1, 5)), isNull);
      final r = DayReference.of(
          [...List.filled(30, 100.0), ...List.filled(kReferenceDays, 10.0)])!;
      expect(r.mean, 10);
      expect(r.swing, closeTo(0.8, 1e-9));
    });

    test('tutti zeri: nessun errore, nella norma', () {
      final r = DayReference.of(List.filled(10, 0.0))!;
      expect(ratingOf(r.score(0)), DayRating.usual);
    });
  });

  group('obiettivo di oggi', () {
    test('la media non cambia mentre si fanno le task', () {
      final a = _data(0).averageGoal()!, b = _data(4).averageGoal()!;
      expect(a.average, b.average);
      expect(a.beaten, isFalse);
      expect(b.beaten, isTrue);
      expect(a.percent, inInclusiveRange(1, 100));
    });

    test('la tacca e la percentuale dell\'anello si superano insieme', () {
      for (var n = 0; n <= 4; n++) {
        DayStatCache.clear();
        final d = _data(n), g = d.averageGoal()!;
        final pct = d.dayPercentSabus(Dates.today())!;
        if (g.beaten) {
          expect(pct, greaterThanOrEqualTo(g.percent!.floor()));
        } else {
          expect(pct, lessThanOrEqualTo(g.percent!.ceil()));
        }
      }
    });

    test('poco storico: nessun obiettivo', () {
      expect(_data(1, days: 3).averageGoal(), isNull);
    });

    test('giorno con troppe poche task per arrivarci: nessun obiettivo', () {
      final d = _data(0);
      final short = d.copyWith(tasks: [
        for (final t in d.tasks)
          t.id == 't0'
              ? t
              : t.copyWith(days: [
                  for (var i = 0; i < 7; i++)
                    if (i != Dates.weekdayIndex(Dates.today())) i,
                ]),
      ]);
      expect(short.averageGoal(), isNull);
    });

    test('il sorpasso si annuncia una volta al giorno', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const s = S(AppLang.it);
      final low = _data(1), high = _data(4);
      expect(ProgressAlerts(prefs).average(low, low, s), isEmpty);
      final out = ProgressAlerts(prefs).average(low, high, s);
      expect(out.single.notification.title, s.alertAverageBeaten);
      // Tolta e rimessa la spunta, anche dopo un riavvio: silenzio.
      expect(ProgressAlerts(prefs).average(low, high, s), isEmpty);
    });
  });

  group('riga sotto il numero', () {
    const s = S(AppLang.it);
    const ref = DayReference(20, 4);
    Future<String> line(WidgetTester tester, double v,
        {DayReference? reference = ref,
        bool running = true,
        bool points = true}) async {
      await tester.pumpWidget(MaterialApp(
        theme: WayTheme.build(),
        home: L10nScope(
          strings: s,
          child: AverageLine(
              value: v, reference: reference, running: running, points: points),
        ),
      ));
      return tester
          .widget<RichText>(find.descendant(
              of: find.byType(AverageLine), matching: find.byType(RichText)).first)
          .text
          .toPlainText(includePlaceholders: false);
    }

    testWidgets('oggi sotto la media: quanto manca, senza voto',
        (tester) async {
      expect(await line(tester, 5),
          'Ancora 15 punti per superare la media di 20');
      // Alla pari non e' superata.
      expect(await line(tester, 20),
          'Ancora 0.1 punti per superare la media di 20');
    });

    testWidgets('superata o giorno chiuso: scarto e voto', (tester) async {
      expect(await line(tester, 23), '3 sopra la media di 20');
      expect(await line(tester, 21), '1 sopra la media di 20 · nella norma');
      expect(await line(tester, 5, running: false),
          '15 sotto la media di 20 · molto sotto');
      expect(await line(tester, 20, running: false),
          'In linea con la media di 20 · nella norma');
      expect(await line(tester, 5, points: false), '15% sotto la media di 20%');
      expect(await line(tester, 5, reference: null), s.trendNoCompare);
    });
  });
}
