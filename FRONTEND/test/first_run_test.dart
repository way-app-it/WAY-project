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
import 'package:way/onboarding/onboarding_flow.dart';
import 'package:way/services/notifications.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

// Primo avvio: lingua del telefono, promemoria tradotti, "Parto da zero".

// Font veri: con quello di test (caratteri larghi quanto alti) i passi del
// wizard sbordano.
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

Future<ProviderContainer> _container() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(
        Bootstrap(mode: PrototypeMode.zero, data: buildEmptyData())),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  setUpAll(_loadFonts);
  const s = S(AppLang.it);

  group('lingua', () {
    test('la prima supportata tra quelle del telefono, poi inglese', () {
      AppLang of(List<String> codes) =>
          AppLang.fromDevice([for (final c in codes) Locale(c)]);
      expect(of(['it']), AppLang.it);
      expect(of(['de', 'fr', 'it']), AppLang.fr);
      expect(of(['de']), AppLang.en);
      expect(of([]), AppLang.en);
      expect(AppLang.fromDevice(const [Locale('es', 'MX')]), AppLang.es);
    });

    test('segue il telefono finche\' non la scegli in Account', () async {
      const device = [Locale('es', 'ES')];
      SharedPreferences.setMockInitialValues({});
      var prefs = await SharedPreferences.getInstance();
      expect(startLang(prefs, device: device), AppLang.es);
      SharedPreferences.setMockInitialValues({'way.locale': 'fr'});
      prefs = await SharedPreferences.getInstance();
      expect(startLang(prefs, device: device), AppLang.fr);
    });
  });

  test('i promemoria escono nella lingua dell\'app', () {
    final data = buildEmptyData().copyWith(
      tasks: [
        Task(
          id: 'a',
          name: 'Read',
          iconKey: 'book',
          description: '',
          days: const [0, 1, 2, 3, 4, 5, 6],
          criteria: const [],
          kind: TaskKind.complete,
          reward: RewardCurve.linear,
          target: 1,
          level: 0,
          createdOn: Dates.today(),
        ),
      ],
      coreIds: const ['a'],
    );
    Set<String> texts(AppLang l) =>
        {for (final r in NotificationService(l).reminders(data)) r.text};
    expect(texts(AppLang.en),
        {'Read: it’s time', 'Read: 30 minutes left', 'Read: 10 minutes left'});
    expect(texts(AppLang.it), {
      'Read: è il momento',
      'Read: scade tra 30 minuti',
      'Read: scade tra 10 minuti',
    });
  });

  group('primo avvio senza pacchetti', () {
    Future<ProviderContainer> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final c = await _container();
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: L10nScope(
          strings: s,
          child: MaterialApp(
            theme: WayTheme.build(),
            home: const Scaffold(body: OnboardingOverlay()),
          ),
        ),
      ));
      await tester.tap(find.text(s.obStart));
      await tester.pumpAndSettle();
      // Pack spenti: niente scelta del pacchetto, si va alla prima task.
      expect(find.text(s.obPickTitle), findsNothing);
      expect(find.text(s.obOwnTitle), findsOneWidget);
      return c;
    }

    testWidgets('crea la prima task, attiva da subito e senza pacchetti',
        (tester) async {
      final c = await open(tester);
      await tester.tap(find.text(s.obOwnCreate));
      await tester.pumpAndSettle();
      expect(find.text(s.firstTaskName), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Leggere 10 minuti');
      await tester.pump();
      for (final tip in [
        s.firstTaskKind,
        s.firstTaskDays,
        s.firstTaskCriteria,
        s.firstTaskPlace,
      ]) {
        await tester.tap(find.text(s.continueLabel));
        await tester.pumpAndSettle();
        expect(find.text(tip), findsOneWidget);
      }
      await tester.tap(find.text(s.createTask));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(s.obPlacesTitle), findsOneWidget);

      final d = c.read(appProvider);
      final t = d.tasks.single;
      expect(t.name, 'Leggere 10 minuti');
      expect(t.packId, isNull);
      expect(d.tasksFor(Dates.today()), [t]);

      await tester.pump(const Duration(seconds: 5)); // toast e backup
      await tester.tap(find.text(s.obPlacesOk));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.obNotNow));
      await tester.pumpAndSettle();
      expect(find.text(s.obPromiseTitle), findsOneWidget);
      await tester.tap(find.text(s.obGo));
      await tester.pumpAndSettle();
      expect(c.read(appProvider).onboarding.active, isFalse);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('dalla prima task si torna al benvenuto', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip(s.obBack));
      await tester.pumpAndSettle();
      expect(find.text(s.obWelcomeTitle), findsOneWidget);
    });

    testWidgets('annullando il wizard si puo\' rimandare', (tester) async {
      final c = await open(tester);
      await tester.tap(find.text(s.obOwnCreate));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.cancel));
      await tester.pumpAndSettle();
      expect(find.text(s.obOwnTitle), findsOneWidget);
      await tester.tap(find.text(s.obOwnLater));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.obNotNow));
      await tester.pumpAndSettle();
      expect(find.text(s.obPromiseEmptyTitle), findsOneWidget);
      expect(c.read(appProvider).tasks, isEmpty);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
