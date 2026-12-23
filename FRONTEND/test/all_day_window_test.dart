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
import 'package:way/screens/task_wizard.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

// Font veri: con quello di test (caratteri larghi quanto alti) le caselle
// dell'orario sbordano.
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

  testWidgets('wizard: "Tutto il giorno" si accende, si annulla e si salva',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(Bootstrap(
          mode: PrototypeMode.zero,
          data:
              buildEmptyData().copyWith(onboarding: OnboardingState.finished))),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: const S(AppLang.it),
        child: MaterialApp(
          theme: WayTheme.build(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const TaskWizard())),
                child: const Text('apri'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('apri'));
    await tester.pumpAndSettle();

    Future<void> next() async {
      await tester.tap(find.text('Continua'));
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField).first, 'Bere acqua');
    await tester.pump();
    await next(); // identita'
    const l = S(AppLang.it);
    final allDay = find.byKey(const ValueKey('time-all-day'));

    // Completa e Numero: orario si', pulsante no.
    for (final kind in [l.kindComplete, l.kindMeasure]) {
      await tester.tap(find.text(kind));
      await tester.pumpAndSettle();
      await next();
      expect(find.byKey(const ValueKey('time-start')), findsOneWidget);
      expect(allDay, findsNothing);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text(l.kindMaintain));
    await tester.pumpAndSettle();
    await next(); // tipo

    await tester.ensureVisible(allDay);
    expect(find.text('06:00'), findsOneWidget);
    expect(find.text('24:00'), findsOneWidget);

    await tester.tap(allDay);
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('24:00'), findsOneWidget);

    // Ritoccarlo riporta all'orario di prima.
    await tester.tap(allDay);
    await tester.pump();
    expect(find.text('06:00'), findsOneWidget);
    expect(find.text('24:00'), findsOneWidget);

    await tester.tap(allDay);
    await tester.ensureVisible(find.text(Dates.dayShort[0]).first);
    await tester.tap(find.text(Dates.dayShort[0]).first);
    await tester.pumpAndSettle();
    await next(); // durata
    await next(); // criteri
    await tester.tap(find.text(l.createTask));
    await tester.pump();

    final t = c.read(appProvider).tasks.singleWhere((t) => t.name == 'Bere acqua');
    expect(t.startMin, 0);
    expect(t.endMin, 24 * 60);
    await tester.pump(const Duration(seconds: 5)); // toast e backup
    await tester.pumpAndSettle();
  });

  test('cambio di tipo: "tutto il giorno" resta solo al mantenimento', () {
    const m = TaskKind.maintenance;
    for (final k in [TaskKind.complete, TaskKind.measure]) {
      expect(windowOnKindChange(m, k, 0, dayEndMin),
          (start: 6 * 60, end: dayEndMin));
      // Gli altri orari non si toccano, nemmeno 00-24 messo a mano.
      expect(windowOnKindChange(m, k, 480, 600), (start: 480, end: 600));
      expect(windowOnKindChange(k, k, 0, dayEndMin),
          (start: 0, end: dayEndMin));
    }
  });
}
