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
import 'package:way/services/notifications.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

Task _task({required int startMin, required int endMin}) => Task(
      id: 'a',
      name: 'a',
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      startMin: startMin,
      endMin: endMin,
      createdOn: Dates.addDays(Dates.today(), -30),
    );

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
    await next(); // tipo

    final allDay = find.byKey(const ValueKey('time-all-day'));
    await tester.ensureVisible(allDay);
    expect(find.text('06:00'), findsOneWidget);
    expect(find.text('23:00'), findsOneWidget);

    await tester.tap(allDay);
    await tester.pump();
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('24:00'), findsOneWidget);

    // Ritoccarlo riporta all'orario di prima.
    await tester.tap(allDay);
    await tester.pump();
    expect(find.text('06:00'), findsOneWidget);
    expect(find.text('23:00'), findsOneWidget);

    await tester.tap(allDay);
    await tester.ensureVisible(find.text(Dates.dayShort[0]).first);
    await tester.tap(find.text(Dates.dayShort[0]).first);
    await tester.pumpAndSettle();
    await next(); // durata
    await next(); // criteri
    await tester.tap(find.text(const S(AppLang.it).createTask));
    await tester.pump();

    final t = c.read(appProvider).tasks.singleWhere((t) => t.name == 'Bere acqua');
    expect(t.startMin, 0);
    expect(t.endMin, 24 * 60);
    await tester.pump(const Duration(seconds: 5)); // toast e backup
    await tester.pumpAndSettle();
  });

  test('tutto il giorno: niente "è il momento" a mezzanotte', () {
    bool hasStart(Task t) => NotificationService()
        .reminders(buildEmptyData().copyWith(tasks: [t], coreIds: const ['a']))
        .any((r) => r.text.contains('è il momento'));
    expect(hasStart(_task(startMin: 0, endMin: dayEndMin)), isFalse);
    expect(hasStart(_task(startMin: 6 * 60, endMin: 23 * 60)), isTrue);
  });
}
