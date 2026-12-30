import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/screens/task_editor_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/rust_dot.dart';

/// La review (riconfigura / scendi di livello) si sblocca con la ruggine, non
/// coi fallimenti di fila, e la ripulisce.
void main() {
  final today = Dates.today();
  DateTime ago(int n) => Dates.addDays(today, -n);

  Task mk(
          {TaskKind kind = TaskKind.complete,
          int level = 0,
          int endMin = 24 * 60,
          String? packId}) =>
      Task(
        id: 'a',
        name: 'Leggere',
        iconKey: 'check',
        description: '',
        days: const [0, 1, 2, 3, 4, 5, 6],
        criteria: const [],
        kind: kind,
        reward: RewardCurve.linear,
        target: 1,
        level: level,
        startMin: 0,
        endMin: endMin,
        packId: packId,
        createdOn: ago(40),
        streakSince: ago(40),
      );

  /// [days] = esiti dal piu' vecchio a ieri: '1' fatta, '0' saltata.
  AppData data(Task t, String days) => buildEmptyData().copyWith(
        tasks: [t],
        coreIds: ['a'],
        log: {
          for (var i = 0; i < days.length; i++)
            Dates.key(ago(days.length - i)): {
              'a': days[i] == '1' ? 1.0 : 0.0,
            },
        },
        presentDays: {
          for (var i = 0; i <= days.length; i++) Dates.key(ago(i)),
        },
        onboarding: OnboardingState.finished,
      );

  /// Avvio vero dell'app: lo stato salvato passa dal consolidamento.
  Future<ProviderContainer> start(AppData d) async {
    SharedPreferences.setMockInitialValues({
      storageKeyFor(PrototypeMode.zero): jsonEncode(d.toJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(Bootstrap(
          mode: PrototypeMode.zero,
          data: Bootstrap.readData(prefs, PrototypeMode.zero))),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<bool> ready(String days, {Task? task}) async {
    final d = (await start(data(task ?? mk(), days))).read(appProvider);
    return d.reconfigReady(d.tasks.single);
  }

  void review(ProviderContainer c) {
    final t = c.read(appProvider).tasks.single;
    c.read(appProvider.notifier).applyReconfig(t,
        requirements: const [],
        days: t.days,
        startMin: t.startMin,
        endMin: t.endMin,
        period: t.period);
  }

  group('soglia', () {
    test('tre mancate di fila la sbloccano, due no', () async {
      expect(await ready('1100'), isFalse);
      expect(await ready('11000'), isTrue);
    });

    test('giornate alternate: si sblocca al settimo giorno', () async {
      expect(await ready('110'), isFalse);
      expect(await ready('110101'), isFalse);
      expect(await ready('1101010'), isFalse);
      expect(await ready('110101010'), isTrue);
    });

    test('ogni riuscita si vede e i passi sono al massimo 0,2', () async {
      Future<(double, int)> at(String days) async {
        final d = (await start(data(mk(), days))).read(appProvider);
        final t = d.tasks.single;
        return (d.derivedRust(t), d.rustRepairsLeft(t));
      }

      // Due mancate: 0,51. Poi 0,41, 0,21, 0,01, pulita.
      final expected = [0.51, 0.41, 0.21, 0.01, 0.0];
      for (var i = 0; i < expected.length; i++) {
        final (rust, left) = await at('1100${'1' * i}');
        expect(rust, closeTo(expected[i], 1e-9));
        expect(left, expected.length - 1 - i);
      }
    });

    test('due riuscite di fila riparano: due si e un no non la sblocca',
        () async {
      expect(await ready('110110110110110'), isFalse);
    });

    test('pack, astinenza e archiviate restano escluse', () async {
      for (final t in [
        mk(packId: 'p'),
        mk(kind: TaskKind.abstinence),
        mk().copyWith(archived: true),
      ]) {
        final d = data(t, '1').copyWith(tasks: [t.copyWith(rust: 0.9)]);
        expect(d.reconfigReady(d.tasks.single), isFalse);
      }
    });
  });

  group('la review ripulisce la ruggine', () {
    test('anche dopo un riavvio, lasciando intatto il passato', () async {
      final c = await start(data(mk(), '11000'));
      final before = c.read(appProvider);
      final past = before.foldRustUpTo(before.tasks.single, ago(1));
      expect(past, greaterThan(SabusScoring.reviewRust));
      review(c);
      final d = c.read(appProvider);
      expect(d.derivedRust(d.tasks.single), 0);
      expect(d.reconfigReady(d.tasks.single), isFalse);

      final e = (await start(d)).read(appProvider);
      expect(e.derivedRust(e.tasks.single), 0);
      expect(e.foldRustUpTo(e.tasks.single, ago(1)), closeTo(past, 1e-9));
    });

    test('una mancata di oggi gia nella review non ricompare', () async {
      // Finestra gia' chiusa a inizio giornata: oggi e' gia' fallita.
      final c = await start(data(mk(endMin: 0), '1100'));
      final d0 = c.read(appProvider);
      expect(d0.reconfigReady(d0.tasks.single), isTrue);
      review(c);
      final d = c.read(appProvider);
      expect(d.derivedRust(d.tasks.single), 0);
      expect(d.tasks.single.rustSince, Dates.addDays(today, 1));
    });

    test('vale anche scendendo di livello', () async {
      final c = await start(data(mk(level: 2), '000'));
      c
          .read(appProvider.notifier)
          .levelDown(c.read(appProvider).tasks.single);
      final d = c.read(appProvider);
      expect(d.tasks.single.level, 1);
      expect(d.derivedRust(d.tasks.single), 0);
    });

    test('due review: ogni periodo riparte dalla sua', () {
      final t =
          mk().withCleanRust(ago(6)).withCleanRust(ago(3));
      final d = data(t, '000000000');
      expect(d.foldRustUpTo(t, ago(7)), closeTo(0.657, 1e-9));
      expect(d.foldRustUpTo(t, ago(4)), closeTo(0.657, 1e-9));
      expect(d.foldRustUpTo(t, ago(3)), closeTo(0.3, 1e-9));
      final back = Task.fromJson(
          jsonDecode(jsonEncode(t.toJson())) as Map<String, dynamic>);
      expect(back.rustResets, t.rustResets);
      expect(back.rustSince, t.rustSince);
    });
  });

  testWidgets('la spia scorre fino al nuovo valore a ogni completamento',
      (tester) async {
    final c = (await tester.runAsync(() => start(data(mk(), '1100'))))!;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: WayTheme.build(),
        home: Scaffold(
            body: Center(
                child: RustDot(task: c.read(appProvider).tasks.single))),
      ),
    ));
    expect(find.text('×1.51'), findsOneWidget);
    c
        .read(appProvider.notifier)
        .setValue(c.read(appProvider).tasks.single, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('×1.41'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('×1.41'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3)); // timer degli avvisi
  });

  testWidgets('la spia dice quando si sblocca la review', (tester) async {
    for (final (days, text) in [
      ('110', 'Se la salute scende al 40%'),
      ('11000', 'tocca Rivedi'),
    ]) {
      final c = (await tester.runAsync(() => start(data(mk(), days))))!;
      await tester.pumpWidget(UncontrolledProviderScope(
        key: ValueKey(days),
        container: c,
        child: MaterialApp(
          theme: WayTheme.build(),
          home: Scaffold(
              body: Center(child: RustDot(task: c.read(appProvider).tasks.single))),
        ),
      ));
      await tester.tap(find.byType(RustDot));
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsOneWidget);
    }
  });

  testWidgets('confermare la review dall editor azzera la ruggine',
      (tester) async {
    final c = (await tester.runAsync(() => start(data(mk(), '11000'))))!;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: WayTheme.build(),
        home: const TaskEditorScreen(taskId: 'a', mode: TaskEditMode.reconfig),
      ),
    ));
    expect(find.textContaining('la ruggine si azzera'), findsOneWidget);
    await tester.tap(find.text('Conferma'));
    await tester.pump(const Duration(seconds: 3));
    final d = c.read(appProvider);
    expect(d.derivedRust(d.tasks.single), 0);
  });
}
