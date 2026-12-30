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
import 'package:way/screens/home_screen.dart';
import 'package:way/services/review_prompt.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/contact_card.dart';

String _k(int ago) => Dates.key(Dates.addDays(Dates.today(), -ago));

/// Una task al giorno; [full] giorni passati al 100% su [history] chiusi.
AppData _data({int history = 10, int full = 2, bool doneToday = true}) {
  final t = Task(
    id: 'a',
    name: 'Leggere',
    iconKey: 'check',
    description: '',
    days: const [0, 1, 2, 3, 4, 5, 6],
    criteria: const [],
    kind: TaskKind.complete,
    reward: RewardCurve.linear,
    target: 1,
    level: 0,
    startMin: 0,
    endMin: dayEndMin,
    createdOn: Dates.addDays(Dates.today(), -60),
  );
  return buildEmptyData().copyWith(
    tasks: [t],
    coreIds: ['a'],
    onboarding: OnboardingState.finished,
    presentDays: {for (var i = 0; i <= history; i++) _k(i)},
    log: {
      if (doneToday) _k(0): {'a': 1.0},
    },
    ledger: {for (var i = 1; i <= history; i++) _k(i): 1.0},
    ledgerPct: {for (var i = 1; i <= history; i++) _k(i): i <= full ? 100 : 60},
  );
}

Future<SharedPreferences> _prefs([Map<String, Object> v = const {}]) async {
  SharedPreferences.setMockInitialValues(v);
  return SharedPreferences.getInstance();
}

void main() {
  group('quando chiedere la recensione', () {
    test('dalla terza giornata piena, con una settimana di storico', () async {
      final r = ReviewPrompt(await _prefs());
      expect(r.eligible(_data()), isTrue);
      expect(r.eligible(_data(full: 1)), isFalse);
      expect(r.eligible(_data(history: 6)), isFalse);
      expect(r.eligible(_data(doneToday: false)), isFalse);
    });

    test('non prima di 120 giorni dalla volta scorsa', () async {
      final now = DateTime.now();
      Future<bool> after(int days) async => ReviewPrompt(await _prefs({
            ReviewPrompt.lastAskedKey:
                now.subtract(Duration(days: days)).millisecondsSinceEpoch,
          })).eligible(_data(), now: now);
      expect(await after(119), isFalse);
      expect(await after(120), isTrue);
    });
  });

  group('come la chiede', () {
    late SharedPreferences prefs;
    late int asked;
    ReviewPrompt make({bool available = true}) => ReviewPrompt(prefs,
        isAvailable: () async => available,
        request: () async => asked++,
        firstWait: Duration.zero,
        retryWait: Duration.zero);

    setUp(() async {
      prefs = await _prefs();
      asked = 0;
    });

    test('aspetta lo schermo libero, poi chiede e lo segna', () async {
      var checks = 0;
      await make().afterFullDay(idle: () => ++checks > 3, valid: () => true);
      expect(asked, 1);
      expect(prefs.getInt(ReviewPrompt.lastAskedKey), isNotNull);
    });

    test('se non si puo\' mostrare non consuma il tentativo', () async {
      await make().afterFullDay(idle: () => false, valid: () => true);
      await make().afterFullDay(idle: () => true, valid: () => false);
      await make(available: false)
          .afterFullDay(idle: () => true, valid: () => true);
      expect(asked, 0);
      expect(prefs.getInt(ReviewPrompt.lastAskedKey), isNull);
    });
  });

  group('dalla Home', () {
    Future<int> run(WidgetTester t, {required PrototypeMode mode}) async {
      t.view.physicalSize = const Size(1200, 4000);
      addTearDown(t.view.reset);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final prefs = await _prefs();
      var asked = 0;
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        bootstrapProvider.overrideWithValue(
            Bootstrap(mode: mode, data: _data(doneToday: false))),
        reviewPromptProvider.overrideWithValue(ReviewPrompt(prefs,
            isAvailable: () async => true, request: () async => asked++)),
      ]);
      addTearDown(c.dispose);
      await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: L10nScope(
          strings: const S(AppLang.it),
          child: MaterialApp(
            theme: WayTheme.build(),
            home: Scaffold(
                body: HomeScreen(onOpenPlaces: () {}, onOpenTrend: () {})),
          ),
        ),
      ));
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.bySemanticsLabel(RegExp('Leggere')).last);
      await t.pump(const Duration(seconds: 2));
      expect(c.read(appProvider).log[_k(0)]?['a'], 1.0);
      expect(asked, 0, reason: 'la festa e\' ancora in scena');
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      return asked;
    }

    testWidgets('il 100% la fa partire a festa finita', (t) async {
      expect(await run(t, mode: PrototypeMode.zero), 1);
    });

    testWidgets('mai con i dati demo', (t) async {
      expect(await run(t, mode: PrototypeMode.proxy), 0);
    });
  });

  group('Scrivici', () {
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');

    /// Tocca la riga; [opens] = il telefono ha un'app di posta.
    Future<({String? url, String? copied})> tap(WidgetTester t,
        {required bool opens}) async {
      final prefs = await _prefs();
      String? url, copied;
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(launcher, (call) async {
        url = (call.arguments as Map)['url'] as String?;
        return opens;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform,
          (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(launcher, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      await t.pumpWidget(ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: L10nScope(
          strings: const S(AppLang.it),
          child: MaterialApp(
              theme: WayTheme.build(),
              home: const Scaffold(body: ContactCard())),
        ),
      ));
      expect(find.text('info@way-app.it'), findsOneWidget);
      await t.tap(find.text('Scrivici'));
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      return (url: url, copied: copied);
    }

    testWidgets('apre la posta con indirizzo e oggetto', (t) async {
      final r = await tap(t, opens: true);
      expect(r.url, 'mailto:info@way-app.it?subject=Feedback%20su%20WAY');
      expect(r.copied, isNull);
    });

    testWidgets('senza app di posta copia l\'indirizzo', (t) async {
      final r = await tap(t, opens: false);
      expect(r.copied, 'info@way-app.it');
    });
  });
}
