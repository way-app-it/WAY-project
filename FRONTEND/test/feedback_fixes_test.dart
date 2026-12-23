import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/packs.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/screens/goals_screen.dart';
import 'package:way/screens/weekly_recap_screen.dart';
import 'package:way/services/notifications.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/domain_editor.dart';

Task _task(String id,
        {String? trigger,
        int window = 0,
        int start = 0,
        int end = dayEndMin,
        TaskKind kind = TaskKind.complete,
        double target = 1}) =>
    Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: kind,
      reward: RewardCurve.linear,
      target: target,
      level: 0,
      startMin: start,
      endMin: end,
      triggerId: trigger,
      windowMinutes: window,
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

Widget _wrap(ProviderContainer c, Widget child) => UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: const S(AppLang.it),
        child:
            MaterialApp(theme: WayTheme.build(), home: Scaffold(body: child)),
      ),
    );

void main() {
  final today = Dates.today();

  group('annullare il trigger richiude la codipendente', () {
    for (final window in [0, 120]) {
      test('finestra di $window minuti', () async {
        final a = _task('a'), b = _task('b', trigger: 'a', window: window);
        final c = await _container([a, b]);
        final n = c.read(appProvider.notifier);
        AppData d() => c.read(appProvider);

        n.setValue(a, 1);
        expect(d().windowNow(b).open, isTrue);
        final firstDone = d().doneMinute('a', today);

        n.setValue(a, 0);
        expect(d().windowNow(b).open, isFalse);
        expect(d().windowPassedToday(b), isFalse); // in attesa, non fallita
        expect(d().tasksForFilter(HomeFilter.disponibili).map((t) => t.id),
            ['a']);
        expect(
            NotificationService().reminders(d()).where((r) =>
                r.taskId == 'b' && Dates.key(r.when) == Dates.key(today)),
            isEmpty);

        // Rifatto: si riapre, ma la finestra parte ancora dal primo check.
        n.setValue(a, 1);
        expect(d().windowNow(b).open, isTrue);
        expect(d().doneMinute('a', today), firstDone);
      });
    }

    test('trigger a numero sceso sotto il target', () async {
      final a = _task('a', kind: TaskKind.measure, target: 3);
      final b = _task('b', trigger: 'a');
      final c = await _container([a, b]);
      final n = c.read(appProvider.notifier);
      n.setValue(a, 3);
      expect(c.read(appProvider).windowNow(b).open, isTrue);
      n.setValue(a, 2);
      expect(c.read(appProvider).windowNow(b).open, isFalse);
    });

    test('la catena si annulla fino in fondo', () async {
      final a = _task('a');
      final b = _task('b', trigger: 'a');
      final x = _task('x', trigger: 'b');
      final c = await _container([a, b, x]);
      final n = c.read(appProvider.notifier);
      for (final t in [a, b, x]) {
        n.setValue(t, 1);
      }
      n.setValue(a, 0);
      final d = c.read(appProvider);
      expect(d.valueOf(b, today), 0);
      expect(d.valueOf(x, today), 0);
      expect(d.windowNow(x).open, isFalse);
    });
  });

  group('"Disponibili" vuota: il motivo', () {
    AppData data(List<Task> tasks, {Map<String, double> log = const {}}) =>
        buildEmptyData().copyWith(
          tasks: tasks,
          coreIds: [for (final t in tasks) t.id],
          log: {Dates.key(today): log},
        );
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;

    test('tutto fatto', () {
      final d = data([_task('a')], log: {'a': 1});
      expect(d.emptyAvailableReason().reason, EmptyAvailable.allDone);
    });

    test('la prossima si apre piu\' tardi', () {
      final d = data([
        _task('chiusa', start: 0, end: 1),
        _task('dopo', start: 24 * 60 - 5),
      ]);
      expect(d.emptyAvailableReason(),
          (reason: EmptyAvailable.later, opensAt: 24 * 60 - 5));
    }, skip: nowMin >= 24 * 60 - 5);

    test('orario finito', () {
      final d = data([
        _task('a', start: 0, end: 1),
        _task('b', trigger: 'a'),
      ]);
      expect(d.emptyAvailableReason().reason, EmptyAvailable.closed);
    }, skip: nowMin < 1);

    test('nascoste con lo swipe', () async {
      final c = await _container([_task('a')]);
      c.read(appProvider.notifier).hideTaskToday('a');
      final d = c.read(appProvider);
      expect(d.tasksForFilter(HomeFilter.disponibili), isEmpty);
      expect(d.emptyAvailableReason().reason, EmptyAvailable.hidden);
    });
  });

  test('task di un pack: di default fino alle 24, gli orari scelti restano',
      () async {
    final c = await _container([]);
    c.read(appProvider.notifier).applyPack(habitPackById('starter')!);
    for (final t in c.read(appProvider).tasks) {
      expect((t.startMin, t.endMin), (defaultStartMin, defaultEndMin));
    }
  });

  testWidgets('"Tutti i giorni" accende i mancanti e poi spegne tutto',
      (tester) async {
    final days = <int>[2, 4];
    await tester.pumpWidget(_wrap(
      await _container([]),
      StatefulBuilder(
        builder: (context, setState) => SingleChildScrollView(
          child: DomainEditor(
            days: days,
            period: DomainPeriod.daily,
            startMin: defaultStartMin,
            endMin: defaultEndMin,
            onToggleDay: (i) => setState(
                () => days.contains(i) ? days.remove(i) : days.add(i)),
            onPeriod: (_) {},
            onWindow: (_, __) {},
          ),
        ),
      ),
    ));
    final every = find.byKey(const ValueKey('days-every'));
    await tester.tap(every);
    await tester.pump();
    expect(days.toList()..sort(), [0, 1, 2, 3, 4, 5, 6]);
    await tester.tap(every);
    await tester.pump();
    expect(days, isEmpty);
  });

  testWidgets('il riepilogo settimanale si riapre', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final a = _task('a');
    final c = await _container([a]);
    c.read(appProvider.notifier).setValue(a, 1,
        day: c.read(appProvider).lastClosedMonday);
    await tester.pumpWidget(_wrap(c, const GoalsScreen()));
    await tester.pump();

    Future<void> openAndClose(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(WeeklyRecapScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await openAndClose('Il riepilogo della settimana è pronto');
    expect(find.text('Il riepilogo della settimana è pronto'), findsNothing);
    await openAndClose('Riepilogo della scorsa settimana');
    await openAndClose('Riepilogo della scorsa settimana');
    await tester.pump(const Duration(seconds: 3)); // backup automatico
  });
}
