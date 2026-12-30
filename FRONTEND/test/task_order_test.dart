import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/screens/tasks_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/task_strip.dart';

// Sezione Task: in cima il nucleo, poi le task accese nell'ambiente attivo,
// in fondo quelle spente.

Task _task(String id, {String? variantOf, bool archived = false}) => Task(
      id: id,
      name: 'Task $id',
      iconKey: 'gym',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [Criterion(id: 'c1', text: 'tutto')],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      startMin: 0,
      endMin: dayEndMin,
      createdOn: Dates.addDays(Dates.today(), -30),
      variantOf: variantOf,
      archived: archived,
      windowMinutes: 0,
    );

Place _place(String name, List<String> tasks, {bool useCore = true}) => Place(
    id: name,
    name: name,
    glyphKey: 'home',
    description: '',
    useCore: useCore,
    taskIds: tasks);

AppData _data(String? active) => buildEmptyData().copyWith(
      tasks: [
        _task('casa1'),
        _task('uff1'),
        _task('arch', archived: true),
        _task('core1'),
        _task('casa2'),
        _task('uff2'),
        _task('core2'),
      ],
      coreIds: const ['core2', 'core1', 'arch'],
      places: [
        _place('Casa', const ['casa2', 'casa1']),
        _place('Ufficio', const ['uff1', 'uff2']),
        _place('Ferie', const ['casa1'], useCore: false),
      ],
      activePlaceId: active,
      clearActivePlace: active == null,
    );

List<String> _ids(AppData d) =>
    [for (final g in d.taskListGroups()) g.first.id];

void main() {
  test('nucleo, ambiente attivo, spente; dentro la fascia resta l\'ordine', () {
    expect(_ids(_data('Casa')),
        ['core1', 'core2', 'casa1', 'casa2', 'uff1', 'arch', 'uff2']);
  });

  test('cambiando ambiente l\'ordine segue', () {
    expect(_ids(_data('Ufficio')),
        ['core1', 'core2', 'uff1', 'uff2', 'casa1', 'arch', 'casa2']);
  });

  test('ambiente senza nucleo: le task del nucleo sono spente, in fondo', () {
    expect(_ids(_data('Ferie')).first, 'casa1');
  });

  test('senza ambiente attivo: nucleo in cima, archiviate in fondo', () {
    expect(_ids(_data(null)),
        ['core1', 'core2', 'casa1', 'uff1', 'casa2', 'uff2', 'arch']);
  });

  test('varianti: conta quella che vale nell\'ambiente attivo', () {
    final base = _data('Casa');
    final d = base.copyWith(
      tasks: [...base.tasks, _task('v', variantOf: 'uff2')],
      places: [
        _place('Casa', const ['v']),
        _place('Ufficio', const ['uff1', 'uff2']),
      ],
    );
    expect(_ids(d).take(3), ['core1', 'core2', 'uff2']);
  });

  testWidgets('la schermata mostra le card in quest\'ordine', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    // Nomi diversi: nessun suggerimento di varianti in lista.
    await tester.pumpWidget(ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        bootstrapProvider.overrideWithValue(
            Bootstrap(mode: PrototypeMode.zero, data: _data('Casa'))),
      ],
      child: MaterialApp(
        theme: WayTheme.build(),
        home: const Scaffold(body: TasksScreen()),
      ),
    ));
    await tester.pumpAndSettle();
    final cards = tester.widgetList<TaskStrip>(find.byType(TaskStrip));
    expect([for (final c in cards) c.task.id],
        ['core1', 'core2', 'casa1', 'casa2', 'uff1', 'arch', 'uff2']);
  });
}
