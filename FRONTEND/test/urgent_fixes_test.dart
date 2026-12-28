import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/app.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/screens/goals_screen.dart';
import 'package:way/screens/home_screen.dart';
import 'package:way/services/notifications.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/common.dart';
import 'package:way/widgets/task_strip.dart';

// Problemi urgenti (P0) della revisione UI/UX.

final _today = Dates.today();
final _todayKey = Dates.key(_today);
DateTime _ago(int n) => Dates.addDays(_today, -n);

Task _task(TaskKind kind,
        {int target = 1, int tau = 14, bool open = true, int days = 30}) =>
    Task(
      id: 't',
      name: 'Prova',
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: kind,
      reward: RewardCurve.linear,
      target: target.toDouble(),
      tau: tau,
      level: 0,
      // Finestra lunga tutto il giorno, o non ancora aperta a qualunque ora.
      startMin: open ? 0 : 24 * 60,
      endMin: 24 * 60,
      createdOn: _ago(days),
    );

/// Dati con una sola task e lo stesso valore in ognuno degli ultimi [days]
/// giorni chiusi.
AppData _data(Task t, {int days = 0, double value = 1}) =>
    buildEmptyData().copyWith(
      onboarding: OnboardingState.finished,
      tasks: [t],
      coreIds: const ['t'],
      log: {
        for (var i = 1; i <= days; i++) Dates.key(_ago(i)): {'t': value},
      },
      presentDays: {for (var i = 0; i <= days; i++) Dates.key(_ago(i))},
    );

Future<ProviderContainer> _container(AppData data) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider
        .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: data)),
  ]);
  addTearDown(c.dispose);
  return c;
}

Future<void> _pump(WidgetTester tester, ProviderContainer c, Widget home) async {
  tester.view.physicalSize = const Size(1080, 4200);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: L10nScope(
      strings: const S(AppLang.it),
      child: MaterialApp(
        theme: WayTheme.build(),
        builder: (_, child) => NoticeLayer(child: child!),
        home: Scaffold(body: home),
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 600));
}

/// Lascia finire i timer (capsula, backup automatico).
Future<void> _settle(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 5));

void main() {
  group('risposte dalla notifica', () {
    ReminderReply reply(ReminderAnswer a, {String? day}) =>
        (taskId: 't', answer: a, dayKey: day ?? _todayKey);

    test('mantenimento: domanda e pulsanti dicono "rispettata"', () {
      // Infranta ogni giorno: riuscita bassa, quindi check serale.
      final d = _data(_task(TaskKind.maintenance), days: 14);
      final r = NotificationService().reminders(d);
      expect(r, isNotEmpty);
      for (final x in r) {
        expect(x.maintenance, isTrue);
        expect(x.text, 'Prova: rispettata oggi?');
        expect(
            NotificationService.parseReply(
                ReminderAnswer.kept.actionId, x.payload),
            (
              taskId: 't',
              answer: ReminderAnswer.kept,
              dayKey: Dates.key(x.when)
            ));
      }
    });

    test('payload delle versioni precedenti e tocco senza pulsante', () {
      expect(NotificationService.parseReply('check_done', 't'),
          (taskId: 't', answer: ReminderAnswer.done, dayKey: null));
      expect(NotificationService.parseReply(null, '$_todayKey|t'), isNull);
      expect(NotificationService.parseReply('check_done', null), isNull);
    });

    test('mantenimento: Rispettata lascia il 100%, Infranta lo toglie',
        () async {
      final c = await _container(_data(_task(TaskKind.maintenance)));
      final n = c.read(appProvider.notifier);
      double pct() {
        final d = c.read(appProvider);
        return d.percentOf(d.tasks.single, _today).toDouble();
      }

      n.answerReminder(reply(ReminderAnswer.kept));
      expect(pct(), 100);
      // "Fatto" di una notifica programmata prima dell'aggiornamento.
      n.answerReminder((taskId: 't', answer: ReminderAnswer.done, dayKey: null));
      expect(pct(), 100);
      n.answerReminder(reply(ReminderAnswer.broken));
      expect(pct(), 0);
    });

    test('Fatto segna completa e misura', () async {
      for (final (kind, value) in [
        (TaskKind.complete, 1.0),
        (TaskKind.measure, 5.0),
      ]) {
        final c = await _container(_data(_task(kind, target: 5)));
        c.read(appProvider.notifier).answerReminder(reply(ReminderAnswer.done));
        final d = c.read(appProvider);
        expect(d.valueOf(d.tasks.single, _today), value);
      }
    });

    test('toccata il giorno dopo non segna oggi', () async {
      final c = await _container(_data(_task(TaskKind.complete)));
      c
          .read(appProvider.notifier)
          .answerReminder(reply(ReminderAnswer.done, day: Dates.key(_ago(1))));
      final d = c.read(appProvider);
      expect(d.valueOf(d.tasks.single, _today), 0);
    });
  });

  group('la giornata si segna anche con un\'azione in sospeso', () {
    testWidgets('level up pronto: spunta e Level up insieme', (tester) async {
      final c = await _container(_data(_task(TaskKind.complete), days: 25));
      expect(c.read(appProvider).upgradeReady(c.read(appProvider).tasks.single),
          isTrue);
      await _pump(tester, c, HomeScreen(onOpenPlaces: () {}, onOpenTrend: () {}));
      expect(find.text('Level up'), findsOneWidget);
      await tester.tap(find.byType(CheckButton));
      await tester.pump();
      final d = c.read(appProvider);
      expect(d.valueOf(d.tasks.single, _today), 1);
      expect(find.text('Level up'), findsOneWidget);
      await _settle(tester);
    });

    testWidgets('misura: contatore e Level up insieme', (tester) async {
      final c = await _container(
          _data(_task(TaskKind.measure, target: 5), days: 25, value: 5));
      await _pump(tester, c, HomeScreen(onOpenPlaces: () {}, onOpenTrend: () {}));
      expect(find.text('Level up'), findsOneWidget);
      expect(find.byType(StepperControl), findsOneWidget);
      await _settle(tester);
    });

    testWidgets('fuori orario Level up resta, la spunta e\' bloccata',
        (tester) async {
      final c = await _container(
          _data(_task(TaskKind.complete, open: false), days: 25));
      await _pump(tester, c, HomeScreen(onOpenPlaces: () {}, onOpenTrend: () {}));
      expect(find.text('Level up'), findsOneWidget);
      await tester.tap(find.byType(CheckButton), warnIfMissed: false);
      await tester.pump();
      final d = c.read(appProvider);
      expect(d.valueOf(d.tasks.single, _today), 0);
      await _settle(tester);
    });

    testWidgets('Rivedi non toglie la spunta', (tester) async {
      final c = await _container(_data(_task(TaskKind.complete), days: 25, value: 0));
      expect(
          c.read(appProvider).reconfigReady(c.read(appProvider).tasks.single),
          isTrue);
      await _pump(tester, c, HomeScreen(onOpenPlaces: () {}, onOpenTrend: () {}));
      expect(find.text('Rivedi'), findsOneWidget);
      expect(find.byType(CheckButton), findsOneWidget);
      await _settle(tester);
    });
  });

  group('astinenza conclusa', () {
    Task abst() => _task(TaskKind.abstinence, tau: 3, days: 12);

    Future<(ProviderContainer, String)> withGoal() async {
      final c = await _container(_data(abst(), days: 12, value: 0));
      final n = c.read(appProvider.notifier);
      final id = n.createGoal(
          name: 'Senza fumo', unit: GoalUnit.abstinence, start: 0, target: 30);
      n.setGoalSource(id, 't');
      return (c, id);
    }

    testWidgets('Ricaduta resta accanto ad Archivia', (tester) async {
      final c = await _container(_data(abst(), days: 12, value: 0));
      // Una giornata pulita e' gia' fatta: sta in "Tutte".
      c.read(homeFilterProvider.notifier).state = HomeFilter.tutte;
      await _pump(tester, c, HomeScreen(onOpenPlaces: () {}, onOpenTrend: () {}));
      expect(find.text('Archivia'), findsOneWidget);
      expect(find.text('Ricaduta'), findsOneWidget);
      await _settle(tester);
    });

    testWidgets('l\'astinenza non mostra il livello, le altre si\'',
        (tester) async {
      final home = HomeScreen(onOpenPlaces: () {}, onOpenTrend: () {});
      for (final (t, levels) in [
        (abst().copyWith(level: 2), findsNothing),
        (_task(TaskKind.maintenance).copyWith(level: 2), findsWidgets),
      ]) {
        final c = await _container(_data(t, days: 5, value: 0));
        c.read(homeFilterProvider.notifier).state = HomeFilter.tutte;
        await _pump(
            tester,
            c,
            Column(children: [
              TaskStrip(task: t, progress: 0.5),
              Expanded(child: home),
            ]));
        expect(find.text('Prova'), findsNWidgets(2));
        expect(find.textContaining('LV2'), levels);
        await _settle(tester);
        await tester.pumpWidget(const SizedBox());
      }
      const s = S(AppLang.it);
      expect(s.variantCovered('Prova', abst().shownLevel),
          'In pausa: qui vale "Prova"');
      expect(s.variantCovered('Prova', 2), 'In pausa: qui vale "Prova" (LV2)');
    });

    test('con un obiettivo aperto non propone di archiviare', () async {
      final (c, id) = await withGoal();
      final d = c.read(appProvider);
      expect(d.abstinenceConcluded(d.tasks.single), isTrue);
      expect(d.archiveSuggested(d.tasks.single), isFalse);
      expect(d.goalById(id)!.active, isTrue);
    });

    test('archiviata: l\'obiettivo smette di contare da solo', () async {
      final (c, id) = await withGoal();
      final before = c.read(appProvider);
      final v = before.goalValue(before.goalById(id)!);
      c.read(appProvider.notifier).archiveTask(before.tasks.single);
      final d = c.read(appProvider);
      final g = d.goalById(id)!;
      expect(g.sourceTaskId, isNull);
      expect(d.goalValue(g), v);
      expect(d.goalValue(g, Dates.addDays(_today, 5)), v);
    });
  });

  group('rilevazione sbagliata', () {
    Goal kg(AppData d) => d.goals.single;

    Future<(ProviderContainer, AppController, String)> goal() async {
      final c = await _container(buildEmptyData()
          .copyWith(onboarding: OnboardingState.finished));
      final n = c.read(appProvider.notifier);
      final id =
          n.createGoal(name: 'Peso', unit: GoalUnit.kg, start: 85, target: 75);
      n.addGoalReading(id, 84, day: _ago(3));
      return (c, n, id);
    }

    test('chiede conferma solo per i salti strani', () async {
      final (c, _, __) = await goal();
      final g = kg(c.read(appProvider));
      for (final v in [7.5, 840.0, 0.0, 8.4]) {
        expect(readingLooksOff(g, 84, v), isTrue, reason: '$v');
      }
      for (final v in [84.0, 83.0, 80.0, 86.5, 75.0, 74.0]) {
        expect(readingLooksOff(g, 84, v), isFalse, reason: '$v');
      }
    });

    test('corretta riapre l\'obiettivo e toglie i badge', () async {
      final (c, n, id) = await goal();
      n.addGoalReading(id, 7.5);
      expect(kg(c.read(appProvider)).awaitingChoice, isTrue);
      expect(c.read(appProvider).badges, isNotEmpty);

      expect(n.correctGoalReading(id, _todayKey, 83.5), isTrue);
      final d = c.read(appProvider);
      expect(kg(d).active, isTrue);
      expect(kg(d).reachedOn, isNull);
      expect(kg(d).reached, isEmpty);
      expect(d.badges, isEmpty);
      expect(d.goalValue(kg(d)), 83.5);
    });

    test('eliminata, anche da un obiettivo gia\' archiviato', () async {
      final (c, n, id) = await goal();
      n.addGoalReading(id, 7.5);
      n.archiveGoal(id);
      expect(n.correctGoalReading(id, _todayKey, null), isTrue);
      final d = c.read(appProvider);
      expect(kg(d).active, isTrue);
      expect(d.goalValue(kg(d)), 84);
    });

    test('un traguardo vero resta, anche correggendo il valore', () async {
      final (c, n, id) = await goal();
      n.addGoalReading(id, 74.5);
      expect(n.correctGoalReading(id, _todayKey, 74.8), isFalse);
      expect(kg(c.read(appProvider)).awaitingChoice, isTrue);
      expect(c.read(appProvider).badges.keys, contains('goal:$id'));
      // Correggere una rilevazione che non c'entra non cambia niente.
      expect(n.correctGoalReading(id, Dates.key(_ago(3)), 84.5), isFalse);
      expect(kg(c.read(appProvider)).awaitingChoice, isTrue);
    });

    testWidgets('conferma, poi correzione dalla card del traguardo',
        (tester) async {
      final (c, _, id) = await goal();
      await _pump(tester, c, GoalPage(goalId: id));
      await tester.enterText(find.byType(TextField), '7,5');
      await tester.tap(find.text('Salva'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(kg(c.read(appProvider)).active, isTrue, reason: 'non ancora');
      await tester.tap(find.text('Sì, salva'));
      await tester.pump(const Duration(seconds: 1));
      expect(kg(c.read(appProvider)).awaitingChoice, isTrue);

      await tester.tap(find.textContaining('per sbaglio? Correggi'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), '83,5');
      await tester.tap(find.text('Salva'));
      await tester.pump(const Duration(seconds: 1));
      final d = c.read(appProvider);
      expect(kg(d).active, isTrue);
      expect(d.goalValue(kg(d)), 83.5);
      expect(find.text('Corretta: obiettivo riaperto'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _settle(tester);
    });
  });

  testWidgets('gli avvisi si vedono sopra una schermata aperta', (tester) async {
    final c = await _container(buildEmptyData());
    await _pump(tester, c, const SizedBox());
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(
      builder: (ctx) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => showToast(ctx, 'Backup salvato'),
            child: const Text('Tocca'),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Tocca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Backup salvato'), findsOneWidget);
    // Davvero in cima: e' l'ultimo a dipingere, fuori dal Navigator.
    expect(
        find.descendant(
            of: find.byType(Navigator), matching: find.text('Backup salvato')),
        findsNothing);
    await _settle(tester);
    expect(find.text('Backup salvato'), findsNothing);
  });
}
