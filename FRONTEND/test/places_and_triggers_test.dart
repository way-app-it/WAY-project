import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/screens/places_screen.dart';
import 'package:way/screens/task_wizard.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

// Font veri: con quello di test (caratteri larghi quanto alti) le schermate
// sbordano.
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

Task _task(String id) => Task(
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
      editableUntil: DateTime.now().add(const Duration(hours: 1)),
    );

Place _place(String id, {List<String> tasks = const []}) => Place(
      id: id,
      name: id,
      glyphKey: 'pin',
      description: '',
      useCore: true,
      taskIds: tasks,
    );

const _s = S(AppLang.it);

Future<ProviderContainer> _open(WidgetTester tester, AppData data, Widget page,
    {bool push = false}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(Bootstrap(
        mode: PrototypeMode.zero,
        data: data.copyWith(onboarding: OnboardingState.finished))),
  ]);
  addTearDown(c.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: L10nScope(
      strings: _s,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: WayTheme.build(),
        home: Scaffold(
          body: !push
              ? page
              : Builder(
                  builder: (context) => TextButton(
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => page)),
                    child: const Text('apri'),
                  ),
                ),
        ),
      ),
    ),
  ));
  if (push) await tester.tap(find.text('apri'));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('la leva accende un ambiente alla volta e lo spegne',
      (tester) async {
    final c = await _open(
        tester,
        buildEmptyData().copyWith(places: [_place('Casa'), _place('Mare')]),
        const PlacesScreen());
    String? active() => c.read(appProvider).activePlaceId;
    final levers = find.byType(Switch);
    expect(levers, findsNWidgets(2));

    await tester.tap(levers.at(0));
    await tester.pumpAndSettle();
    expect(active(), 'Casa');
    await tester.tap(levers.at(1));
    await tester.pumpAndSettle();
    expect(active(), 'Mare');
    expect(tester.widget<Switch>(levers.at(0)).value, isFalse);
    await tester.tap(levers.at(1));
    await tester.pumpAndSettle();
    expect(active(), isNull);
    await tester.pump(const Duration(seconds: 5)); // toast e backup
  });

  testWidgets('dall\'ambiente si rinomina una task e si torna li\'',
      (tester) async {
    final c = await _open(
        tester,
        buildEmptyData().copyWith(
            tasks: [_task('Nuotare')],
            places: [_place('Mare', tasks: ['Nuotare'])]),
        const PlacesScreen());
    await tester.tap(find.text('Mare'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuotare'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(_s.renameTask));
    await tester.tap(find.text(_s.renameTask));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Nuotare 1 km');
    await tester.pump();
    await tester.tap(find.text(_s.save));
    await tester.pumpAndSettle();
    expect(find.text(_s.renameTask), findsNothing);
    expect(find.text('Nuotare 1 km'), findsOneWidget);

    await tester.tap(find.byTooltip(_s.removeFromEnv));
    await tester.pumpAndSettle();
    final d = c.read(appProvider);
    expect(d.places.single.taskIds, isEmpty);
    expect(d.tasks.single.name, 'Nuotare 1 km'); // tolta, non eliminata
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('codipendente senza altre task: il trigger si crea al volo',
      (tester) async {
    final c = await _open(
        tester,
        buildEmptyData().copyWith(places: [_place('Casa')]),
        const TaskWizard(),
        push: true);
    Future<void> next() async {
      await tester.tap(find.text(_s.continueLabel));
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField).first, 'Doccia');
    await tester.pump();
    await next(); // identita'
    await next(); // tipo
    await tester.tap(find.text(_s.tfCodep));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_s.codepCreateTrigger));
    await tester.pumpAndSettle();

    // Wizard del trigger: solo i tipi adatti e niente passo "Dove".
    expect(find.text(_s.codepCreatingTrigger('Doccia')), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Corsa');
    await tester.pump();
    await next();
    expect(find.text(_s.kindComplete), findsOneWidget);
    expect(find.text(_s.kindMaintain), findsNothing);
    expect(find.text(_s.kindAbstinence), findsNothing);
    await next();
    await tester.tap(find.byKey(const ValueKey('days-every')));
    await tester.pump();
    await next();
    await tester.tap(find.text(_s.createTask));
    await tester.pumpAndSettle();

    // Di nuovo sulla codipendente, col trigger gia' scelto.
    expect(find.text(_s.tfCodep), findsOneWidget);
    expect(find.text('Corsa'), findsOneWidget);
    await next(); // durata
    await next(); // criteri
    await tester.tap(find.text(_s.placeToCoreCaption));
    await tester.pump();
    await tester.tap(find.text('Casa'));
    await tester.pump();
    await tester.tap(find.text(_s.createTask));
    await tester.pump(const Duration(seconds: 1));

    final d = c.read(appProvider);
    final run = d.tasks.singleWhere((t) => t.name == 'Corsa');
    final shower = d.tasks.singleWhere((t) => t.name == 'Doccia');
    expect(shower.triggerId, run.id);
    expect(shower.days, [0, 1, 2, 3, 4, 5, 6]);
    // Il trigger segue la codipendente.
    expect(d.coreIds, containsAll([run.id, shower.id]));
    expect(d.places.single.taskIds, containsAll([run.id, shower.id]));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  group('codipendente: solo i posti della task check', () {
    Place place(String id, List<String> tasks, {bool useCore = false}) =>
        _place(id, tasks: tasks).copyWith(useCore: useCore);

    /// Porta il wizard al passo "Dove" con [trigger] come task check.
    Future<void> toPlacement(WidgetTester tester, String trigger) async {
      Future<void> next() async {
        await tester.tap(find.text(_s.continueLabel));
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField).first, 'Doccia');
      await tester.pump();
      await next();
      await next();
      await tester.tap(find.text(_s.tfCodep));
      await tester.pumpAndSettle();
      await tester.tap(find.text(trigger));
      await tester.pumpAndSettle();
      await next();
      await next();
    }

    Future<void> create(WidgetTester tester) async {
      await tester.tap(find.text(_s.createTask));
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> settle(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    testWidgets('restano solo gli ambienti che la contengono', (tester) async {
      final c = await _open(
          tester,
          buildEmptyData().copyWith(tasks: [
            _task('Corsa'),
            _task('Yoga'),
          ], places: [
            place('Casa', ['Corsa']),
            place('Mare', ['Corsa']),
            place('Ufficio', ['Yoga'], useCore: true),
          ]),
          const TaskWizard(),
          push: true);
      await toPlacement(tester, 'Corsa');
      expect(find.text(_s.codepPlacementHint('Corsa')), findsOneWidget);
      expect(find.text('Casa'), findsOneWidget);
      expect(find.text('Mare'), findsOneWidget);
      expect(find.text('Ufficio'), findsNothing);
      expect(find.text(_s.placeToCoreCaption), findsNothing);

      await tester.tap(find.text('Mare'));
      await tester.pump();
      await create(tester);
      final d = c.read(appProvider);
      final id = d.tasks.singleWhere((t) => t.name == 'Doccia').id;
      expect([for (final p in d.places) if (p.taskIds.contains(id)) p.id],
          ['Mare']);
      expect(d.coreIds, isEmpty);
      await settle(tester);
    });

    testWidgets('cambiando task check le scelte non piu\' ammesse cadono',
        (tester) async {
      final c = await _open(
          tester,
          buildEmptyData().copyWith(tasks: [
            _task('Corsa'),
            _task('Yoga'),
          ], coreIds: [
            'Corsa'
          ], places: [
            place('Casa', const [], useCore: true),
            place('Ufficio', ['Yoga']),
          ]),
          const TaskWizard(),
          push: true);
      await toPlacement(tester, 'Corsa');
      // Nel nucleo: il nucleo e gli ambienti che lo includono.
      expect(find.text('Casa'), findsOneWidget);
      expect(find.text('Ufficio'), findsNothing);
      await tester.tap(find.text(_s.placeToCoreCaption));
      await tester.tap(find.text('Casa'));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yoga'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_s.continueLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_s.continueLabel));
      await tester.pumpAndSettle();
      expect(find.text('Casa'), findsNothing);
      await tester.tap(find.text('Ufficio'));
      await tester.pump();
      await create(tester);

      final d = c.read(appProvider);
      final id = d.tasks.singleWhere((t) => t.name == 'Doccia').id;
      expect(d.coreIds, ['Corsa']);
      expect([for (final p in d.places) if (p.taskIds.contains(id)) p.id],
          ['Ufficio']);
      await settle(tester);
    });

    testWidgets('vale anche una variante, che resta al suo posto',
        (tester) async {
      final c = await _open(
          tester,
          buildEmptyData().copyWith(tasks: [
            _task('Corsa'),
            _task('Corsa lenta').copyWith(variantOf: 'Corsa'),
          ], places: [
            place('Casa', ['Corsa lenta']),
            place('Mare', const []),
          ]),
          const TaskWizard(),
          push: true);
      await toPlacement(tester, 'Corsa');
      expect(find.text('Mare'), findsNothing);
      await tester.tap(find.text('Casa'));
      await tester.pump();
      await create(tester);
      final d = c.read(appProvider);
      final id = d.tasks.singleWhere((t) => t.name == 'Doccia').id;
      expect(d.places.first.taskIds, ['Corsa lenta', id]);
      await settle(tester);
    });

    test('task check non ancora collocata: decide la sua, o nessun limite', () {
      final d = buildEmptyData().copyWith(tasks: [
        _task('a'),
        _task('b').copyWith(triggerId: 'a'),
        _task('x'),
      ], places: [
        place('Casa', ['a']),
        place('Mare', const []),
      ]);
      expect(d.triggerSpots('b')?.placeIds, {'Casa'});
      expect(d.triggerSpots('x'), isNull);
      expect(d.triggerSpots(null), isNull);
    });
  });
}
