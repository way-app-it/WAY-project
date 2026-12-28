import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/services/notifications.dart';
import 'package:way/sheets/sheets.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

// Priorita' tra varianti: in un posto ne sta una sola, e quella dell'ambiente
// attivo prende il posto di quella del nucleo.

final _today = Dates.today();
final _k = Dates.key(_today);

Task _task(String id, {String? variantOf, String? triggerId, int level = 0}) =>
    Task(
      id: id,
      name: 'Task $id',
      iconKey: 'broom',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [Criterion(id: 'c1', text: 'tutto')],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: level,
      startMin: 0,
      endMin: dayEndMin,
      createdOn: Dates.addDays(_today, -30),
      variantOf: variantOf,
      triggerId: triggerId,
      windowMinutes: 0,
    );

Place _place(String id, List<String> tasks, {bool useCore = true}) => Place(
    id: id, name: id, glyphKey: 'pin', description: '',
    useCore: useCore, taskIds: tasks);

/// Nucleo: 'a' e 'x'. Ufficio: 'b', variante di 'a'. Casa: niente di suo.
AppData _data({
  List<Task>? tasks,
  List<String> core = const ['a', 'x'],
  List<Place>? places,
  String? active = 'office',
}) =>
    buildEmptyData().copyWith(
      tasks: tasks ?? [_task('a', level: 3), _task('b', variantOf: 'a'), _task('x')],
      coreIds: core,
      places: places ?? [_place('home', []), _place('office', ['b'])],
      activePlaceId: active,
      clearActivePlace: active == null,
    );

Future<ProviderContainer> _container(AppData data) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(
        Bootstrap(mode: PrototypeMode.zero, data: data)),
  ]);
  addTearDown(c.dispose);
  return c;
}

List<String> _scope(AppData d) => [for (final t in d.tasksInScope()) t.id];

void main() {
  test('la variante dell ambiente ha la priorita su quella del nucleo', () {
    final d = _data();
    expect(_scope(d), ['x', 'b']);
    expect([for (final t in d.tasksFor(_today)) t.id], ['x', 'b']);
    expect([for (final t in d.tasksOf(d.activePlace!)) t.id], ['x', 'b']);
    expect(d.variantShown(d.variantGroupOf(d.taskById('a')!)).id, 'b');
    expect(d.coveredBy(d.taskById('a')!, d.activePlace)!.id, 'b');
    // altrove, o senza ambiente, torna quella del nucleo
    expect(_scope(d.copyWith(activePlaceId: 'home')), ['a', 'x']);
    expect(_scope(d.copyWith(clearActivePlace: true)), ['a', 'x']);
  });

  test('una variante archiviata non copre quella del nucleo', () {
    final d = _data(tasks: [
      _task('a'),
      _task('b', variantOf: 'a').copyWith(archived: true),
      _task('x'),
    ]);
    expect([for (final t in d.tasksFor(_today)) t.id], ['a', 'x']);
  });

  test('due varianti gia nello stesso posto: vale la prima, niente si perde', () async {
    final d = _data(
      tasks: [_task('a'), _task('b', variantOf: 'a'), _task('c', variantOf: 'a')],
      core: const ['a'],
      places: [_place('office', ['c', 'b'])],
    );
    expect(_scope(d), ['c']);
    expect(d.places.single.taskIds, ['c', 'b']);
    expect(d.variantsOverlap(d.taskById('b')!), isTrue);
    // scollegarla la rimette in gioco
    final c = await _container(d);
    c.read(appProvider.notifier).unlinkVariant(d.taskById('b')!);
    expect(_scope(c.read(appProvider)), ['c', 'b']);
  });

  test('aggiungere una variante prende il posto di quella che c era', () async {
    final c = await _container(_data(
      tasks: [_task('a'), _task('b', variantOf: 'a'), _task('c', variantOf: 'a')],
      core: const ['a'],
    ));
    final n = c.read(appProvider.notifier);
    n.addTaskToPlace('office', 'c');
    var d = c.read(appProvider);
    expect(d.places.last.taskIds, ['c']);
    expect(d.taskById('b'), isNotNull);
    n.addToCore('b');
    d = c.read(appProvider);
    expect(d.coreIds, ['b']);
    expect(_scope(d), ['c']);
  });

  test('un trigger non scalza la sua variante gia nell ambiente', () async {
    final c = await _container(_data(
      tasks: [
        _task('a'),
        _task('b', variantOf: 'a'),
        _task('dep', triggerId: 'a'),
      ],
      core: const [],
    ));
    c.read(appProvider.notifier)
        .addTaskToPlace('office', 'dep', alsoTrigger: 'a');
    expect(c.read(appProvider).places.last.taskIds, ['b', 'dep']);
  });

  test('la variante coperta e neutra: niente mancate, streak fermo', () {
    final past = [for (var i = 1; i <= 6; i++) Dates.key(Dates.addDays(_today, -i))];
    AppData with3(List<String> scope) => _data().copyWith(
          presentDays: {...past, _k},
          // fatta 4-6 giorni fa, poi tre giorni in ufficio
          log: {for (final k in past.skip(3)) k: {'a': 1.0}},
          scopeDays: {
            for (final k in past.take(3)) k: scope,
            for (final k in past.skip(3)) k: ['a', 'x'],
          },
        );
    final covered = with3(['x', 'b']);
    final a = covered.taskById('a')!;
    expect(covered.outcomeOn(a, Dates.addDays(_today, -1)), isNull);
    expect(covered.derivedStreak(a), 3);
    expect(covered.foldRust(a), 0);
    // controprova: in vista e non fatta, sarebbe mancata
    final missed = with3(['a', 'x']);
    expect(missed.derivedStreak(a), 0);
    expect(missed.foldRust(a), greaterThan(0));
  });

  test('cambio ambiente in giornata: la coperta esce da oggi, se non fatta', () async {
    final c = await _container(_data(active: 'home'));
    final n = c.read(appProvider.notifier);
    n.setValue(c.read(appProvider).taskById('x')!, 1); // registra lo scope
    expect(c.read(appProvider).scopeDays[_k], containsAll(['a', 'x']));
    n.activatePlace('office');
    var d = c.read(appProvider);
    expect(d.scopeDays[_k]!.toSet(), {'x', 'b'});
    expect(d.inScopeOn(d.taskById('a')!, _today), isFalse);

    // gia' fatta nel nucleo prima di arrivare in ufficio: il giorno le resta
    n.activatePlace('home');
    n.setValue(c.read(appProvider).taskById('a')!, 1);
    n.activatePlace('office');
    d = c.read(appProvider);
    expect(d.scopeDays[_k], contains('a'));
    expect(d.outcomeOn(d.taskById('a')!, _today), isTrue);
    expect(_scope(d), ['x', 'b']);
  });

  test('il trigger coperto passa alla variante dell ambiente', () async {
    final c = await _container(_data(
      tasks: [
        _task('a'),
        _task('b', variantOf: 'a'),
        _task('dep', triggerId: 'a'),
      ],
      core: const ['a', 'dep'],
    ));
    final n = c.read(appProvider.notifier);
    AppData d() => c.read(appProvider);
    expect(d().triggerOn(d().taskById('dep')!, _today)!.id, 'b');
    expect(d().windowNow(d().taskById('dep')!).open, isFalse);
    n.setValue(d().taskById('b')!, 1);
    expect(d().windowNow(d().taskById('dep')!).open, isTrue);
    expect(d().appliesOn(d().taskById('dep')!, _today), isTrue);
    // togliere la spunta alla variante la toglie anche alla dipendente
    n.setValue(d().taskById('dep')!, 1);
    n.setValue(d().taskById('b')!, 0);
    expect(d().valueOf(d().taskById('dep')!, _today), 0);
  });

  test('fatta in ufficio, spento l ambiente: il nucleo non la richiede', () async {
    final c = await _container(_data(tasks: [
      _task('a', level: 3),
      _task('b', variantOf: 'a'),
      _task('x'),
      _task('dep', triggerId: 'a'),
    ], core: const ['a', 'x', 'dep']));
    final n = c.read(appProvider.notifier);
    AppData d() => c.read(appProvider);
    n.setValue(d().taskById('b')!, 1);
    final points = d().dayPoints(_today);
    for (final leave in [n.clearActivePlace, () => n.activatePlace('home')]) {
      leave();
      expect(_scope(d()), ['b', 'x', 'dep']);
      expect(d().dayPoints(_today), points);
      expect(d().scopeDays[_k], isNot(contains('a')));
      expect(d().scopeLast[_k]!.toSet(), {'b', 'x', 'dep'});
      expect(d().outcomeOn(d().taskById('a')!, _today), isNull);
      expect(d().outcomeOn(d().taskById('b')!, _today), isTrue);
      expect(d().doneInsteadOf(d().taskById('a')!)!.id, 'b');
      expect(d().windowNow(d().taskById('dep')!).open, isTrue);
    }
    // tolta la spunta, quella del nucleo torna da fare
    n.setValue(d().taskById('b')!, 0);
    expect(_scope(d()), ['a', 'x', 'dep']);
  });

  test('non fatta in ufficio: spento l ambiente, il nucleo la richiede', () async {
    final c = await _container(_data());
    c.read(appProvider.notifier).clearActivePlace();
    expect(_scope(c.read(appProvider)), ['a', 'x']);
  });

  test('un numero a meta non vale come fatto, e vale solo per oggi', () {
    Task m(String id, {String? variantOf}) => _task(id, variantOf: variantOf)
        .copyWith(kind: TaskKind.measure, target: 20);
    final base = _data(
        tasks: [m('a'), m('b', variantOf: 'a')], core: const ['a'], active: null);
    AppData on(DateTime day, double v) => base.copyWith(log: {
          Dates.key(day): {'b': v}
        });
    expect(_scope(on(_today, 10)), ['a']);
    expect(_scope(on(_today, 20)), ['b']);
    expect(_scope(on(Dates.addDays(_today, -1), 20)), ['a']);
  });

  group('variante dell ambiente non prevista oggi', () {
    final wd = Dates.weekdayIndex(_today);
    final otherDays = [for (var i = 0; i < 7; i++) if (i != wd) i];
    AppData off({List<int>? coreDays, DomainPeriod? period, bool useCore = true}) =>
        _data(
          tasks: [
            _task('a').copyWith(days: coreDays, startMin: 480, endMin: 600),
            _task('b', variantOf: 'a').copyWith(
                days: otherDays, period: period, startMin: 540, endMin: 660),
            _task('x'),
          ],
          places: [
            _place('home', []),
            _place('office', ['b'], useCore: useCore),
          ],
          active: 'home',
        );

    test('attivando l ambiente la task del nucleo resta in lista', () async {
      final c = await _container(off());
      c.read(appProvider.notifier).activatePlace('office');
      final d = c.read(appProvider);
      expect(_scope(d), ['a', 'x']);
      expect([for (final t in d.tasksForFilter(HomeFilter.tutte)) t.id],
          ['a', 'x']);
      expect(d.scopeDays[_k], ['a', 'x']);
      expect(d.coveredBy(d.taskById('a')!, d.activePlace), isNull);
      // domani la variante e' prevista e torna a coprire
      expect([for (final t in d.tasksInScope(Dates.addDays(_today, 1))) t.id],
          ['x', 'b']);
    });

    test('se nemmeno quella del nucleo e prevista, resta la variante', () {
      final d = off(coreDays: otherDays).copyWith(activePlaceId: 'office');
      expect(_scope(d), ['x', 'b']);
      expect([for (final t in d.tasksFor(_today)) t.id], ['x']);
    });

    test('una settimanale copre anche nei giorni non previsti', () {
      final d = off(period: DomainPeriod.weekly)
          .copyWith(activePlaceId: 'office');
      expect(_scope(d), ['x', 'b']);
    });

    test('un ambiente senza nucleo non la fa rientrare', () {
      final d = off(useCore: false).copyWith(activePlaceId: 'office');
      expect(_scope(d), ['b']);
    });

    test('i promemoria seguono la variante di ogni giorno', () {
      final d = off().copyWith(activePlaceId: 'office');
      final byDay = <String, Set<String>>{};
      for (final r in NotificationService().reminders(d)) {
        if (r.taskId == null || r.taskId == 'x') continue;
        (byDay[Dates.key(r.when)] ??= {}).add(r.taskId!);
      }
      // oggi solo quella del nucleo (o niente, se l'orario e' gia' passato)
      expect(byDay.remove(_k) ?? {'a'}, {'a'});
      expect(byDay.length, 6);
      expect(byDay.values, everyElement({'b'}));
    });
  });

  testWidgets('i fogli dicono quale variante vale', (tester) async {
    final c = await _container(_data());
    late BuildContext ctx;
    late WidgetRef ref;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: WayTheme.build(),
        home: Scaffold(body: Consumer(builder: (x, r, _) {
          ctx = x;
          ref = r;
          return const SizedBox.expand();
        })),
      ),
    ));
    final s = ctx.s;
    showCorePickerSheet(ctx, ref);
    await tester.pumpAndSettle();
    expect(find.text(s.variantCoveredIn('Task b', 0, 'office')), findsOneWidget);
    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    showPlaceDetailSheet(ctx, ref, c.read(appProvider).activePlace!);
    await tester.pumpAndSettle();
    expect(find.text(s.variantCoversCore('Task a', 3)), findsOneWidget);
    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    // da una task del nucleo si crea la variante per l'ambiente attivo
    showTaskContextSheet(ctx, ref, c.read(appProvider).taskById('x')!);
    await tester.pumpAndSettle();
    expect(find.text(s.createVariantFor('office')), findsOneWidget);
  });
}
