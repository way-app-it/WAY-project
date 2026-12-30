import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/screens/task_editor_screen.dart';
import 'package:way/screens/task_wizard.dart';
import 'package:way/services/notifications.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/time_window_picker.dart';

Task _task(String id,
        {String? trigger, int window = 0, int deadline = 0, int start = 0}) =>
    Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      startMin: start,
      endMin: dayEndMin,
      triggerId: trigger,
      windowMinutes: window,
      windowEndMin: deadline,
      createdOn: Dates.addDays(Dates.today(), -30),
      editableUntil: DateTime.now().add(const Duration(hours: 2)),
    );

Future<ProviderContainer> _container(List<Task> tasks) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(Bootstrap(
      mode: PrototypeMode.zero,
      data: buildEmptyData().copyWith(
        tasks: tasks,
        coreIds: [for (final t in tasks) t.id],
        onboarding: OnboardingState.finished,
      ),
    )),
  ]);
  addTearDown(c.dispose);
  return c;
}

Future<void> _pump(
    WidgetTester tester, ProviderContainer c, Widget child) async {
  tester.view.physicalSize = const Size(1170, 4200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: L10nScope(
      strings: const S(AppLang.it),
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: WayTheme.build(),
          home: child),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _loadFonts() async {
  final byFamily = <String, FontLoader>{};
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!name.endsWith('.ttf')) continue;
    final family = name.split('-').first;
    (byFamily[family] ??= FontLoader(family))
        .addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  for (final l in byFamily.values) {
    await l.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  final today = Dates.today();
  final key = Dates.key(today);
  final now = DateTime.now();
  final nowMin = now.hour * 60 + now.minute;
  // Servono scadenze prima e dopo adesso, nella stessa giornata.
  final skip = nowMin < 60 || nowMin > 22 * 60
      ? 'troppo vicino alla mezzanotte'
      : false;

  AppData data(Task dep, {int? trigDone, int trigStart = 0}) =>
      buildEmptyData().copyWith(
        tasks: [_task('a', start: trigStart), dep],
        coreIds: const ['a', 'b'],
        log: trigDone == null
            ? const {}
            : {
                key: {'a': 1.0},
              },
        doneAt: trigDone == null
            ? const {}
            : {
                key: {'a': trigDone},
              },
        presentDays: {key},
      );

  group('finestra di oggi', () {
    test('chiude alla scadenza, a qualunque ora sia fatto il trigger', () {
      final dep = _task('b', trigger: 'a', deadline: nowMin + 60);
      for (final done in [nowMin - 50, nowMin]) {
        final d = data(dep, trigDone: done);
        expect(d.windowNow(dep), (open: true, closesAt: nowMin + 60));
        expect(d.windowPassedToday(dep), isFalse);
      }
    });

    test('prima del trigger resta chiusa ma non persa', () {
      final dep = _task('b', trigger: 'a', deadline: nowMin + 60);
      final d = data(dep);
      expect(d.windowNow(dep).open, isFalse);
      expect(d.windowPassedToday(dep), isFalse);
    });

    test('scadenza passata: persa, col trigger fatto o no', () {
      final dep = _task('b', trigger: 'a', deadline: nowMin - 5);
      expect(data(dep).windowPassedToday(dep), isTrue);
      expect(
          data(dep, trigDone: nowMin - 30).windowPassedToday(dep), isTrue);
      // Trigger fatto dopo la scadenza: non si apre.
      final late = data(dep, trigDone: nowMin);
      expect(late.windowNow(dep).open, isFalse);
      expect(late.windowPassedToday(dep), isTrue);
    });

    test('promemoria 30 e 10 minuti prima della scadenza', () {
      final dep = _task('b', trigger: 'a', deadline: nowMin + 60);
      final close =
          DateTime(today.year, today.month, today.day, 0, nowMin + 60);
      final r = NotificationService()
          .reminders(data(dep, trigDone: nowMin - 20))
          .where((r) => r.taskId == 'b');
      expect(r.map((x) => x.when).toList(), [
        close.subtract(const Duration(minutes: 30)),
        close.subtract(const Duration(minutes: 10)),
      ]);
    });
  }, skip: skip);

  test('tempestivita\' e margine si misurano fino alla scadenza', () {
    final dep = _task('b', trigger: 'a', deadline: 600);
    AppData at(int done) => data(dep, trigDone: 500).copyWith(log: {
          key: {'a': 1.0, 'b': 1.0},
        }, doneAt: {
          key: {'a': 500, 'b': done},
        });
    expect(at(550).promptnessOn(dep, today), closeTo(0.75, 1e-9));
    expect(at(530).earlyInWindowOn(dep, today), isTrue);
    expect(at(531).earlyInWindowOn(dep, today), isFalse);
  });

  group('salvataggio', () {
    test('andata e ritorno; i salvataggi vecchi restano senza scadenza', () {
      final t = _task('b', trigger: 'a', deadline: 615);
      expect(Task.fromJson(t.toJson()).windowEndMin, 615);
      final old = _task('b', trigger: 'a', window: 60).toJson();
      expect(old.containsKey('windowEndMin'), isFalse);
      expect(Task.fromJson(old).windowEndMin, 0);
      expect(Task.fromJson(old).linkedCloseMin(500), 560);
    });

    test('il level down riporta la finestra del livello prima', () async {
      final c = await _container(
          [_task('a'), _task('b', trigger: 'a', window: 60)]);
      final n = c.read(appProvider.notifier);
      Task b() => c.read(appProvider).taskById('b')!;
      n.applyUpgrade(b(),
          requirements: const [],
          days: b().days,
          startMin: 0,
          endMin: dayEndMin,
          period: DomainPeriod.daily,
          triggerId: 'a',
          windowMinutes: 0,
          windowEndMin: 600);
      expect(b().linkedCloseMin(500), 600);
      n.levelDown(b());
      expect(b().windowEndMin, 0);
      expect(b().linkedCloseMin(500), 560);
    });
  });

  test('la scadenza non precede l\'inizio del trigger', () {
    final trig = _task('a', start: 9 * 60);
    expect(clampDeadline(8 * 60, trig), 9 * 60 + 5);
    expect(clampDeadline(dayEndMin, trig), dayEndMin - 5);
    expect(clampDeadline(0, _task('x', trigger: 'a')), 5);
  });

  testWidgets('modifica: dalla durata alla scadenza fissa', (tester) async {
    final c =
        await _container([_task('a'), _task('b', trigger: 'a', window: 60)]);
    await _pump(tester, c,
        const TaskEditorScreen(taskId: 'b', mode: TaskEditMode.edit));
    expect(find.byKey(const ValueKey('time-deadline')), findsNothing);
    await tester.tap(find.text('Entro un orario'));
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('time-deadline'));
    expect(find.descendant(of: tile, matching: find.text('12:00')),
        findsOneWidget);
    await tester.tap(
        find.descendant(of: tile, matching: find.byIcon(Icons.remove_rounded)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(const S(AppLang.it).save));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5)); // salvataggio ritardato
    final b = c.read(appProvider).taskById('b')!;
    expect((b.windowEndMin, b.windowMinutes), (11 * 60 + 45, 0));
  });

  testWidgets('creazione: scadenza fissa dopo un\'altra task', (tester) async {
    final c = await _container([_task('Colazione', start: 7 * 60)]);
    await _pump(tester, c, const TaskWizard());
    final s = const S(AppLang.it);
    await tester.enterText(find.byType(TextField).first, 'Vitamine');
    await tester.pumpAndSettle();
    Future<void> next() async {
      await tester.tap(find.text(s.continueLabel));
      await tester.pumpAndSettle();
    }

    await next();
    await next();
    await tester.tap(find.text(s.tfCodep));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.winFixedEnd));
    await tester.pumpAndSettle();
    expect(find.textContaining('fino alle 12:00'), findsOneWidget);
    // Tornare a una durata toglie la scadenza.
    await tester.tap(find.text('30 min'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('time-deadline')), findsNothing);
  });
}
