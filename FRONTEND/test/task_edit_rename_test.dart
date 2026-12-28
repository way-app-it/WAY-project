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
import 'package:way/screens/task_editor_screen.dart';
import 'package:way/sheets/sheets.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

const _s = S(AppLang.it);
const _all = [0, 1, 2, 3, 4, 5, 6];

Task _task({required Duration left, String? packId, int level = 0}) => Task(
      id: 'a',
      name: 'Leggere',
      iconKey: 'book',
      description: '',
      days: _all,
      criteria: const [Criterion(id: 'c', text: 'Senza telefono')],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: level,
      startMin: 8 * 60,
      endMin: 22 * 60,
      packId: packId,
      createdOn: Dates.addDays(Dates.today(), -40),
      streakSince: Dates.addDays(Dates.today(), -40),
      editableUntil: DateTime.now().add(left),
    );

const _open = Duration(hours: 5);
const _closed = Duration(hours: -1);

Future<ProviderContainer> _container(Task task) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(Bootstrap(
        mode: PrototypeMode.zero,
        data: buildEmptyData().copyWith(
            tasks: [task],
            coreIds: [task.id],
            onboarding: OnboardingState.finished))),
  ]);
  addTearDown(c.dispose);
  return c;
}

Task _only(ProviderContainer c) => c.read(appProvider).tasks.single;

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

/// Una pagina vuota con il dettaglio (tocco) e il menu (pressione lunga).
Future<ProviderContainer> _host(WidgetTester tester, Task task) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final c = await _container(task);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: L10nScope(
      strings: _s,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: WayTheme.build(),
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => Center(
              child: GestureDetector(
                onTap: () => showTaskDetailSheet(context, ref, _only(c)),
                onLongPress: () =>
                    showTaskContextSheet(context, ref, _only(c)),
                child: const Text('apri'),
              ),
            ),
          ),
        ),
      ),
    ),
  ));
  return c;
}

void main() {
  setUpAll(_loadFonts);

  group('margine', () {
    void expectRestarted(Task t) {
      final left = t.editableUntil!.difference(DateTime.now());
      expect(left, greaterThan(Task.editMargin - const Duration(minutes: 1)));
      expect(left, lessThanOrEqualTo(Task.editMargin));
    }

    test('riparte con level up, level down e revisione', () async {
      var c = await _container(_task(left: _closed));
      c.read(appProvider.notifier).applyUpgrade(_only(c),
          requirements: const [],
          days: _all,
          startMin: 480,
          endMin: 600,
          period: DomainPeriod.daily);
      expectRestarted(_only(c));

      // Level down senza storico dei livelli.
      c = await _container(_task(left: _closed, level: 2));
      c.read(appProvider.notifier).levelDown(_only(c));
      expect(_only(c).level, 1);
      expectRestarted(_only(c));

      c = await _container(_task(left: _closed));
      c.read(appProvider.notifier).applyReconfig(_only(c),
          requirements: const [],
          days: _all,
          startMin: 480,
          endMin: 600,
          period: DomainPeriod.daily);
      expectRestarted(_only(c));
    });

    test('non riparte con una modifica o una rinomina', () async {
      final c = await _container(_task(left: _open));
      final until = _only(c).editableUntil;
      final ctrl = c.read(appProvider.notifier);
      ctrl.applyTaskEdit(_only(c),
          requirements: const ['Nuovo'],
          days: _all,
          startMin: 480,
          endMin: 600,
          period: DomainPeriod.daily);
      ctrl.renameTask(_only(c), name: 'Studiare', iconKey: 'book');
      expect(_only(c).criteria.single.text, 'Nuovo');
      expect(_only(c).name, 'Studiare');
      expect(_only(c).editableUntil, until);
    });
  });

  for (final (name, task, canEdit) in [
    ('nel margine', _task(left: _open), true),
    ('fuori dal margine', _task(left: _closed), false),
    ('task di un pack', _task(left: _open, packId: 'p'), false),
  ]) {
    testWidgets('$name: Rinomina sempre, Modifica ${canEdit ? 'si' : 'no'}',
        (tester) async {
      await _host(tester, task);
      final edit = canEdit ? findsOneWidget : findsNothing;
      await tester.tap(find.text('apri'));
      await tester.pumpAndSettle();
      expect(find.text(_s.renameTask), findsOneWidget);
      expect(find.text(_s.editTask), edit);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('apri'));
      await tester.pumpAndSettle();
      expect(find.text(_s.renameTask), findsOneWidget);
      expect(find.text(_s.editTask), edit);
    });
  }

  testWidgets('Rinomina cambia nome e icona, anche fuori dal margine',
      (tester) async {
    final c = await _host(tester, _task(left: _closed));
    await tester.longPress(find.text('apri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_s.renameTask));
    await tester.pumpAndSettle();
    expect(find.text('Senza telefono'), findsNothing);
    await tester.enterText(find.byType(TextField), '  ');
    await tester.tap(find.text(_s.save));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget); // senza nome non si salva
    await tester.enterText(find.byType(TextField), 'Studiare');
    await tester.tap(find.byIcon(Icons.shower));
    await tester.tap(find.text(_s.save));
    await tester.pumpAndSettle();
    expect(_only(c).name, 'Studiare');
    expect(_only(c).iconKey, 'shower');
    expect(_only(c).criteria.single.text, 'Senza telefono');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Modifica apre solo i requisiti e li salva', (tester) async {
    final c = await _host(tester, _task(left: _open));
    await tester.longPress(find.text('apri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_s.editTask));
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorScreen), findsOneWidget);
    expect(find.text(_s.nameHint), findsNothing);
    expect(find.widgetWithText(TextField, 'Leggere'), findsNothing);
    await tester.enterText(
        find.widgetWithText(TextField, 'Senza telefono'), 'Dieci pagine');
    await tester.tap(find.text(_s.save));
    await tester.pumpAndSettle();
    expect(_only(c).criteria.single.text, 'Dieci pagine');
    expect(_only(c).name, 'Leggere');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('senza giorni non si salva', (tester) async {
    await _host(tester, _task(left: _open));
    await tester.longPress(find.text('apri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_s.editTask));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('days-every')));
    await tester.pump();
    expect(find.text(_s.pickOneDay), findsOneWidget);
    await tester.tap(find.text(_s.save));
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorScreen), findsOneWidget);
  });

  testWidgets('margine scaduto con l\'editor aperto: non si salva',
      (tester) async {
    final c = await _host(tester, _task(left: _open));
    await tester.longPress(find.text('apri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_s.editTask));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Senza telefono'), 'Tardi');
    c.read(appProvider.notifier).updateTask(_only(c).copyWith(
        editableUntil: DateTime.now().subtract(const Duration(minutes: 1))));
    await tester.tap(find.text(_s.save));
    await tester.pumpAndSettle();
    expect(find.byType(TaskEditorScreen), findsNothing);
    expect(_only(c).criteria.single.text, 'Senza telefono');
    await tester.pump(const Duration(seconds: 5));
  });
}
