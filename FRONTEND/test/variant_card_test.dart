import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

// Sezione Task: le varianti stanno dentro la card, chiuse finche' non si
// tocca il contatore.

Task _task(String id, String name,
        {String? variantOf,
        int level = 0,
        String icon = 'gym',
        TaskKind kind = TaskKind.complete}) =>
    Task(
      id: id,
      name: name,
      iconKey: icon,
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [Criterion(id: 'c1', text: 'tutto')],
      kind: kind,
      reward: RewardCurve.linear,
      target: 1,
      level: level,
      startMin: 0,
      endMin: dayEndMin,
      createdOn: Dates.addDays(Dates.today(), -30),
      variantOf: variantOf,
      windowMinutes: 0,
    );

Place _place(String name, String glyph, List<String> tasks) => Place(
    id: name,
    name: name,
    glyphKey: glyph,
    description: '',
    useCore: true,
    taskIds: tasks);

AppData _data({String? active = 'Palestra'}) => buildEmptyData().copyWith(
      tasks: [
        _task('a', 'Allenamento', level: 3),
        _task('b', 'Allenamento pesi', variantOf: 'a', level: 5),
        _task('c', 'Corpo libero', variantOf: 'a', level: 1),
        _task('x', 'Bere acqua', level: 2, icon: 'water'),
      ],
      coreIds: const ['x'],
      places: [
        _place('Casa', 'home', const ['a']),
        _place('Palestra', 'gym', const ['b']),
        _place('Viaggio', 'travel', const ['c']),
      ],
      activePlaceId: active,
      clearActivePlace: active == null,
    );

Future<void> _pump(WidgetTester tester, AppData data,
    {double textScale = 1, double width = 390}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(
          Bootstrap(mode: PrototypeMode.zero, data: data)),
    ],
    child: MaterialApp(
      theme: WayTheme.build(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const Scaffold(body: TasksScreen()),
    ),
  ));
  await tester.pumpAndSettle();
}

final _toggle = find.byIcon(Icons.expand_more_rounded);

/// Caratteri veri: con quelli di prova (quadrati) le righe strette
/// strariperebbero anche dove nell'app ci stanno.
Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(File('assets/fonts/$f.ttf')
          .readAsBytes()
          .then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }

  await load('Manrope', ['Manrope-Regular', 'Manrope-SemiBold']);
  await load('SpaceMono', ['SpaceMono-Regular', 'SpaceMono-Bold']);
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('chiusa: alta come una card senza varianti', (tester) async {
    await _pump(tester, _data());
    final strips = find.byType(TaskStrip);
    expect(strips, findsNWidgets(2));
    expect(tester.getSize(strips.at(0)).height,
        tester.getSize(strips.at(1)).height);
    // Mostra la variante dell'ambiente attivo e il contatore, non le altre.
    expect(find.text('Allenamento pesi'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Corpo libero'), findsNothing);
    expect(_toggle, findsOneWidget);
  });

  testWidgets('il contatore apre e richiude le varianti', (tester) async {
    await _pump(tester, _data());
    await tester.tap(_toggle);
    await tester.pumpAndSettle();
    for (final place in ['Casa', 'Palestra', 'Viaggio']) {
      expect(find.text(place), findsOneWidget);
    }
    expect(find.text('Corpo libero'), findsOneWidget);
    // Una sola vale qui.
    expect(
        find.text('qui').evaluate().length +
            find.text('here').evaluate().length,
        1);

    await tester.tap(_toggle);
    await tester.pumpAndSettle();
    expect(find.text('Corpo libero'), findsNothing);
  });

  testWidgets('il tocco su una riga apre quella variante', (tester) async {
    await _pump(tester, _data());
    await tester.tap(_toggle);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(find.text('Viaggio'));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(BottomSheet), matching: find.text('Corpo libero')),
        findsOneWidget);
  });

  testWidgets('senza ambiente attivo nessuna riga e\' "qui"', (tester) async {
    await _pump(tester, _data(active: null));
    await tester.tap(_toggle);
    await tester.pumpAndSettle();
    expect(find.text('qui'), findsNothing);
    expect(find.text('here'), findsNothing);
  });

  testWidgets('le varianti di un\'astinenza non mostrano il livello',
      (tester) async {
    await _pump(
        tester,
        _data().copyWith(tasks: [
          _task('a', 'Niente zucchero', level: 3, kind: TaskKind.abstinence),
          _task('b', 'Niente dolci',
              variantOf: 'a', level: 5, kind: TaskKind.abstinence),
        ]));
    await tester.tap(_toggle);
    await tester.pumpAndSettle();
    expect(find.text('Niente zucchero'), findsOneWidget);
    expect(find.byType(LevelTag), findsNothing);
  });

  testWidgets('testo grande su schermo stretto: niente overflow',
      (tester) async {
    await _pump(tester, _data(), textScale: 1.5, width: 320);
    await tester.tap(_toggle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
