import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/state/providers.dart';

// Varianti delle task (issue #46): la stessa abitudine in ambienti diversi.

Task _task(String id, {String? name, String icon = 'broom', int level = 0}) =>
    Task(
      id: id,
      name: name ?? id,
      iconKey: icon,
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [Criterion(id: 'c1', text: 'tutto')],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: level,
      startMin: 8 * 60,
      endMin: 9 * 60,
      createdOn: Dates.addDays(Dates.today(), -30),
    );

const _home = Place(
    id: 'home', name: 'Casa', glyphKey: 'pin', description: '',
    useCore: false, taskIds: ['a']);
const _office = Place(
    id: 'office', name: 'Ufficio', glyphKey: 'pin', description: '',
    useCore: false, taskIds: []);

AppData _data(List<Task> tasks, {String active = 'office'}) =>
    buildEmptyData().copyWith(
      tasks: tasks,
      coreIds: const [],
      places: const [_home, _office],
      activePlaceId: active,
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

void main() {
  test('variantOf si serializza', () {
    final t = _task('b').copyWith(variantOf: 'a');
    expect(Task.fromJson(t.toJson()).variantOf, 'a');
    expect(Task.fromJson(_task('a').toJson()).variantOf, isNull);
    final d = _data([_task('a'), t])
        .copyWith(variantHintsDismissed: {'x|broom'});
    final back = AppData.fromJson(d.toJson());
    expect(back.variantHintsDismissed, {'x|broom'});
    expect(back.taskById('b')!.variantOf, 'a');
  });

  test('fuori ambiente: il gruppo e spento, nell ambiente si mostra la sua variante', () {
    final d = _data([_task('a', level: 3), _task('b').copyWith(variantOf: 'a')]);
    final groups = d.variantGroups();
    expect(groups.length, 1);
    expect(groups.single.map((t) => t.id), ['a', 'b']);
    // Ufficio attivo, nessuna variante dentro: spento.
    expect(d.groupOutsidePlace(groups.single), isTrue);
    // Casa attiva: c'e' 'a'.
    final h = d.copyWith(activePlaceId: 'home');
    expect(h.groupOutsidePlace(groups.single), isFalse);
    expect(h.variantShown(groups.single).id, 'a');
    // 'b' in Ufficio: in Ufficio si mostra 'b' col suo livello.
    final o = d.copyWith(places: [
      _home,
      _office.copyWith(taskIds: ['b']),
    ]);
    expect(o.variantShown(o.variantGroups().single).id, 'b');
  });

  test('creare una variante: livello 0, config del livello 0, nell ambiente', () async {
    final base = _task('a', level: 2).copyWith(levelHistory: [
      _task('a').copyWith(startMin: 7 * 60).levelSnapshot(),
      _task('a').levelSnapshot(),
    ]);
    final c = await _container(_data([base]));
    final id = c.read(appProvider.notifier).createVariant(base, 'office');
    final d = c.read(appProvider);
    final v = d.taskById(id)!;
    expect(v.variantOf, 'a');
    expect(v.level, 0);
    expect(v.startMin, 7 * 60);
    expect(v.name, base.name);
    expect(v.editable, isTrue);
    expect(d.places.firstWhere((p) => p.id == 'office').taskIds, [id]);
    expect(d.groupOutsidePlace(d.variantGroupOf(base)), isFalse);
  });

  test('eliminare la principale promuove la prima variante', () async {
    final c = await _container(_data([
      _task('a'),
      _task('b').copyWith(variantOf: 'a'),
      _task('c').copyWith(variantOf: 'a'),
    ]));
    c.read(appProvider.notifier).deleteTask('a');
    final d = c.read(appProvider);
    expect(d.taskById('b')!.variantOf, isNull);
    expect(d.taskById('c')!.variantOf, 'b');
    expect(d.variantGroups().single.map((t) => t.id), ['b', 'c']);
  });

  test('collegare e scollegare', () async {
    final c = await _container(_data([
      _task('a', name: 'Pulizie mattina'),
      _task('b', name: 'Pulizie sera'),
      _task('x').copyWith(variantOf: 'b'),
    ]));
    final n = c.read(appProvider.notifier);
    n.linkVariant(c.read(appProvider).taskById('b')!,
        c.read(appProvider).taskById('a')!);
    var d = c.read(appProvider);
    // b porta con se' la sua variante x, senza catene.
    expect(d.taskById('b')!.variantOf, 'a');
    expect(d.taskById('x')!.variantOf, 'a');
    expect(d.variantGroups().length, 1);
    n.unlinkVariant(d.taskById('a')!);
    d = c.read(appProvider);
    expect(d.taskById('a')!.variantOf, isNull);
    expect(d.taskById('b')!.variantOf, isNull);
    expect(d.taskById('x')!.variantOf, 'b');
    expect(d.variantGroups().length, 2);
  });

  test('suggerimenti: task gemelle create prima delle varianti', () async {
    final c = await _container(_data([
      _task('a', name: 'Pulizie'),
      _task('b', name: ' pulizie '),
      _task('c', name: 'Pulizie', icon: 'book'),
      _task('d', name: 'Lettura'),
    ]));
    var d = c.read(appProvider);
    final hints = d.variantSuggestions();
    expect(hints.length, 1);
    expect(hints.single.map((t) => t.id), ['a', 'b']);
    c.read(appProvider.notifier).mergeVariants(hints.single);
    d = c.read(appProvider);
    expect(d.taskById('b')!.variantOf, 'a');
    expect(d.variantSuggestions(), isEmpty);

    final c2 = await _container(_data([
      _task('a', name: 'Pulizie'),
      _task('b', name: 'Pulizie'),
    ]));
    c2.read(appProvider.notifier).dismissVariantHint(
        AppStats.variantHintKey(c2.read(appProvider).taskById('a')!));
    expect(c2.read(appProvider).variantSuggestions(), isEmpty);
  });

  test('trend number: il grafico unisce le varianti (issue #63)', () {
    final today = Dates.today();
    final y1 = Dates.addDays(today, -1);
    final y2 = Dates.addDays(today, -2);
    Task m(String id) => _task(id, name: 'Flessioni').copyWith(
        kind: TaskKind.measure, target: 20);
    final a = m('a');
    final b = m('b').copyWith(variantOf: 'a');
    final other = m('z').copyWith(name: 'Altro');
    final d = _data([a, b, other]).copyWith(log: {
      Dates.key(y2): {'a': 10},
      Dates.key(y1): {'a': 5, 'b': 7},
      Dates.key(today): {'b': 3, 'z': 99},
    });
    final group = d.measureVariantsOf(b);
    expect(group.map((t) => t.id), ['a', 'b']);
    expect(d.variantGroupValueOn(group, y2), 10);
    expect(d.variantGroupValueOn(group, y1), 12);
    expect(d.variantGroupValueOn(group, today), 3);
    // una task senza varianti resta da sola
    expect(d.measureVariantsOf(other).map((t) => t.id), ['z']);
    expect(d.variantGroupValueOn([other], today), 99);
  });

  test('trend number: giorni non previsti e prima della creazione', () {
    final today = Dates.today();
    final tomorrowIdx = Dates.weekdayIndex(Dates.addDays(today, 1));
    final a = _task('a').copyWith(
        kind: TaskKind.measure,
        days: [for (var i = 0; i < 7; i++) if (i != tomorrowIdx) i]);
    final b = _task('b').copyWith(
        kind: TaskKind.measure,
        variantOf: 'a',
        createdOn: today,
        days: const [0, 1, 2, 3, 4, 5, 6]);
    final d = _data([a, b]);
    final group = d.measureVariantsOf(a);
    // 6 giorni fa e' lo stesso giorno della settimana di domani: a non e'
    // prevista e b non esisteva ancora
    expect(d.variantGroupValueOn(group, Dates.addDays(today, -6)), isNull);
    expect(d.variantGroupValueOn(group, today), 0);
    expect(d.variantGroupFirstDay(group),
        Dates.dayOf(Dates.addDays(today, -30)));
  });
}
