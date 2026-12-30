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

  group('oggi in tempo reale', () {
    // Ieri e prima: t0 alle 9, t1 alle 21, le altre mai.
    AppData usual(int today, {bool times = true}) {
      final d = _data(0);
      final days = [
        for (var i = 1; i <= 20; i++) Dates.addDays(Dates.today(), -i),
      ];
      return d.copyWith(tasks: [
        // La ruggine di chi non e' mai stata fatta: nell'app la salva l'avvio.
        for (final t in d.tasks)
          t.id == 't0' || t.id == 't1' ? t : t.copyWith(rust: 1.0),
      ], log: {
        for (final x in days) Dates.key(x): {'t0': 1.0, 't1': 1.0},
        Dates.key(Dates.today()): {for (var i = 0; i < today; i++) 't$i': 1.0},
      }, doneAt: {
        if (times)
          for (final x in days) Dates.key(x): {'t0': 9 * 60, 't1': 21 * 60},
      });
    }

    DayPace at(AppData d, int hour) {
      DayStatCache.clear();
      return d.todayPace(now: DateTime(2026, 1, 1, hour))!;
    }

    test('una mattina come le altre e\' nella norma, anche a zero punti', () {
      final p = at(usual(0), 8);
      expect(p.points, 0);
      expect(p.change!, closeTo(0, 8));
      expect(ratingOf(p.score), DayRating.usual);
    });

    test('se a quest\'ora di solito era fatta, il voto scende', () {
      expect(at(usual(0), 12).projected, lessThan(at(usual(0), 8).projected));
      expect(ratingOf(at(usual(0), 23).score), DayRating.farBelow);
      expect(at(usual(1), 12).change!, closeTo(0, 8));
    });

    test('fare di piu\' del solito alza il voto, e a task finite e\' definitivo',
        () {
      final scores = [for (var n = 0; n <= 4; n++) at(usual(n), 12).score];
      for (var i = 1; i < scores.length; i++) {
        // Un filo di margine: cambia il ritmo comune fra le task.
        expect(scores[i], greaterThan(scores[i - 1] - 0.05));
      }
      expect(scores.last, greaterThan(scores.first + 1));
      final full = at(usual(4), 12);
      expect(full.rest, 0);
      expect(full.score, closeTo(full.reference.score(full.points), 1e-9));
      expect(ratingOf(full.score), DayRating.farAbove);
    });

    test('senza orari nello storico non inventa un brutto voto', () {
      expect(ratingOf(at(usual(0, times: false), 20).score), DayRating.usual);
    });

    test('poco storico: nessun voto', () {
      expect(_data(1, days: 3).todayPace(), isNull);
    });

    test('su giornate casuali il voto a meta\' giornata regge fino a sera', () {
      var said = 0, held = 0, opposite = 0;
      for (var seed = 0; seed < 80; seed++) {
        final r = math.Random(seed);
        final tasks = [for (var i = 0; i < 8; i++) _task('t$i')];
        final prob = [for (final _ in tasks) .4 + r.nextDouble() * .5];
        final hour = [for (final _ in tasks) 8 + r.nextInt(14)];
        final log = <String, Map<String, double>>{};
        final doneAt = <String, Map<String, int>>{};
        for (var d = 20; d >= 0; d--) {
          final k = Dates.key(Dates.addDays(Dates.today(), -d));
          final mood = (r.nextDouble() - .5) * .6;
          log[k] = {};
          doneAt[k] = {};
          for (final (i, t) in tasks.indexed) {
            if (r.nextDouble() > prob[i] + mood) continue;
            log[k]![t.id] = 1;
            doneAt[k]![t.id] = hour[i] * 60 + r.nextInt(90) - 45;
          }
        }
        final k = Dates.key(Dates.today());
        AppData until(int minute) => _data(0).copyWith(
              tasks: tasks,
              coreIds: [for (final t in tasks) t.id],
              doneAt: doneAt,
              log: {
                ...log,
                k: {
                  for (final e in log[k]!.entries)
                    if (doneAt[k]![e.key]! <= minute) e.key: e.value,
                },
              },
            );
        final noon = at(until(14 * 60), 14).score;
        final end = at(until(24 * 60), 23);
        final last = ratingOf(end.reference.score(end.points)).index - 2;
        final now = ratingOf(noon).index - 2;
        if (now == 0) continue;
        said++;
        if (now.sign == last.sign) held++;
        if (now.sign == -last.sign) opposite++;
      }
      printOnFailure('$said detti, $held tenuti, $opposite opposti');
      expect(said, greaterThan(12));
      expect(held / said, greaterThan(0.75));
      expect(opposite / said, lessThan(0.05));
    });
  });

  group('riga sotto il numero', () {
    const s = S(AppLang.it);
    Future<String> line(WidgetTester tester, double? change,
        {bool running = false}) async {
      await tester.pumpWidget(MaterialApp(
        theme: WayTheme.build(),
        home: L10nScope(
          strings: s,
          child: AverageLine(change: change, running: running),
        ),
      ));
      return tester
          .widget<RichText>(find
              .descendant(
                  of: find.byType(AverageLine), matching: find.byType(RichText))
              .first)
          .text
          .toPlainText(includePlaceholders: false);
    }

    testWidgets('percentuale rispetto alla media', (tester) async {
      expect(await line(tester, 12.3), '+12% rispetto alla media');
      expect(await line(tester, -12.3), '\u221212% rispetto alla media');
      expect(await line(tester, 0.4), 'In linea con la media');
      expect(await line(tester, 12.3, running: true),
          '+12% rispetto alla media, a questo ritmo');
      expect(await line(tester, null), s.trendNoCompare);
    });
  });
}
