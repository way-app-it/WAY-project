import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/app.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/day_cache.dart';
import 'package:way/data/seed.dart';
import 'package:way/fx/fx_controller.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/screens/shell.dart';
import 'package:way/services/notifications.dart';
import 'package:way/state/providers.dart';

const _s = S(AppLang.it);

class _NoNotifications extends NotificationService {
  @override
  Future<void> scheduleFor(AppData data) async {}
}

/// Quattro task, due fatte ogni giorno passato: oggi una e' gia' fatta.
AppData _data() {
  final tasks = [
    for (var i = 0; i < 4; i++)
      Task(
        id: 't$i',
        name: 'Task $i',
        iconKey: 'book',
        description: '',
        days: const [0, 1, 2, 3, 4, 5, 6],
        criteria: const [],
        kind: TaskKind.complete,
        reward: RewardCurve.linear,
        target: 1,
        level: 1,
        createdOn: Dates.addDays(Dates.today(), -30),
        streakSince: Dates.addDays(Dates.today(), -30),
      ),
  ];
  return buildEmptyData().copyWith(
    onboarding: OnboardingState.finished,
    tasks: tasks,
    coreIds: [for (final t in tasks) t.id],
    log: {
      for (var d = 20; d >= 1; d--)
        Dates.key(Dates.addDays(Dates.today(), -d)): {
          't${d % 4}': 1.0,
          't${(d + 1) % 4}': 1.0,
        },
      Dates.key(Dates.today()): {'t0': 1.0},
    },
  );
}

Future<ProviderContainer> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'way.locale': 'it', 'way.analytics.asked': true});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    notificationsProvider.overrideWithValue(_NoNotifications()),
    bootstrapProvider
        .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: _data())),
  ]);
  addTearDown(c.dispose);
  await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const WayApp()));
  await tester.pump(const Duration(seconds: 1));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  expect(c.read(fxProvider).notification, isNull);
  return c;
}

void _check(ProviderContainer c, List<String> ids, [double v = 1]) {
  for (final id in ids) {
    final t = c.read(appProvider).tasks.firstWhere((t) => t.id == id);
    c.read(appProvider.notifier).setValue(t, v);
  }
}

Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pumpWidget(const SizedBox());
}

/// Coi font veri: quello di prova e' piu' alto e fa traboccare la barra.
Future<void> _fonts() async {
  for (final (family, file) in [
    ('Manrope', 'Manrope-Bold'),
    ('SpaceMono', 'SpaceMono-Bold'),
  ]) {
    final bytes = File('assets/fonts/$file.ttf').readAsBytesSync();
    await (FontLoader(family)
          ..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
  }
}

void main() {
  setUpAll(_fonts);
  setUp(DayStatCache.clear);

  testWidgets('media superata: cartellino piccolo, una volta sola, e se ne va',
      (tester) async {
    final c = await _open(tester);
    final fx = c.read(fxProvider);
    _check(c, ['t1', 't2']);
    expect(c.read(appProvider).dayPercentSabus(Dates.today()), lessThan(100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(fx.card?.kind, FxCardKind.average);
    expect(fx.card!.points, greaterThan(fx.card!.average));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text(_s.alertAverageBeaten), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(fx.card, isNull);

    // Tolta e rimessa: niente seconda festa.
    _check(c, ['t1', 't2'], 0);
    await tester.pump(const Duration(milliseconds: 400));
    _check(c, ['t1', 't2']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(fx.card, isNull);
    await _drain(tester);
  });

  testWidgets('centro occupato dal 100%: resta il suo cartellino',
      (tester) async {
    final c = await _open(tester);
    final fx = c.read(fxProvider);
    _check(c, ['t1', 't2']);
    fx.showCard(const FxCard(kind: FxCardKind.day, eyebrow: '', title: '100'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(fx.card?.kind, FxCardKind.day);
    await _seesCapsule(tester, fx);
    await _drain(tester);
  });

  testWidgets('sotto un\'altra schermata: solo la capsula', (tester) async {
    final c = await _open(tester);
    final fx = c.read(fxProvider);
    Navigator.of(shellKey.currentContext!).push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    _check(c, ['t1', 't2']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(fx.card, isNull);
    await _seesCapsule(tester, fx);
    await _drain(tester);
  });
}

/// La capsula puo' avere altri avvisi davanti in coda.
Future<void> _seesCapsule(WidgetTester tester, FxController fx) async {
  for (var i = 0; i < 40; i++) {
    if (fx.notification?.title == _s.alertAverageBeaten) return;
    await tester.pump(const Duration(milliseconds: 500));
  }
  fail('nessuna capsula');
}
