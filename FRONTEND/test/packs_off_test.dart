import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/packs.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/packs_off.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/screens/places_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

Future<ProviderContainer> _container(
    {AppData? data, Map<String, Object> saved = const {}}) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(Bootstrap(
      mode: PrototypeMode.zero,
      data: data ?? Bootstrap.readData(prefs, PrototypeMode.zero),
    )),
  ]);
  addTearDown(c.dispose);
  return c;
}

/// Chi usava gia' i pack: circadiano e mattina, un ambiente senza Core, una
/// task salita al livello 1 e qualche giorno di storico.
Future<AppData> _packUser() async {
  final c = await _container(
      data: buildEmptyData().copyWith(
    onboarding: OnboardingState.finished,
    places: const [
      Place(
          id: 'casa',
          name: 'Casa',
          description: '',
          glyphKey: 'home',
          taskIds: [],
          useCore: true),
      Place(
          id: 'mare',
          name: 'Mare',
          description: '',
          glyphKey: 'home',
          taskIds: [],
          useCore: false),
    ],
  ));
  final n = c.read(appProvider.notifier);
  n.applyPack(habitPackById('circadian')!);
  n.applyPack(habitPackById('morning')!);
  n.applyPackUpgrade(_seed(c.read(appProvider), 'wake'));
  final d = c.read(appProvider);
  final today = Dates.today();
  return d.copyWith(
    tasks: [
      for (final t in d.tasks)
        t.copyWith(createdOn: Dates.addDays(today, -10)),
    ],
    log: {
      for (var i = 1; i <= 5; i++)
        Dates.key(Dates.addDays(today, -i)): {
          for (final t in d.tasks) t.id: t.target,
        },
    },
  );
}

Task _seed(AppData d, String key) =>
    d.tasks.firstWhere((t) => t.packSeedKey == key);

Set<String> _scope(AppData d, [String? place]) => {
      for (final t in (place == null
              ? d.copyWith(clearActivePlace: true)
              : d.copyWith(activePlaceId: place))
          .tasksInScope())
        t.id,
    };

void main() {
  test('i pack sono spenti', () => expect(packsEnabled, isFalse));

  test('le task dei pack diventano normali: stessi id, livelli e storico',
      () async {
    final before = await _packUser();
    final after = before.withPacksDetached();

    expect(after.appliedPackIds, isEmpty);
    expect([for (final t in after.tasks) t.id],
        [for (final t in before.tasks) t.id]);
    for (final t in before.tasks) {
      final a = after.taskById(t.id)!;
      expect(a.toJson()..remove('packId'), t.toJson()..remove('packId'));
      expect(after.derivedStreak(a), before.derivedStreak(t));
    }
    expect(_seed(after, 'wake').level, 1);
    expect(after.log, before.log);
    for (var i = 0; i <= 5; i++) {
      final day = Dates.addDays(Dates.today(), -i);
      expect(after.dayTotalPoints(day), before.dayTotalPoints(day));
    }
  });

  test('restano attive dove lo erano, anche dove la Core non vale', () async {
    final before = await _packUser();
    final after = before.withPacksDetached();
    for (final place in [null, 'casa', 'mare']) {
      expect(_scope(after, place), _scope(before, place));
      expect(_scope(after, place), hasLength(before.tasks.length));
    }
  });

  test('pack sospeso: task salvate ma spente, tranne il trigger che serve',
      () async {
    final before =
        (await _packUser()).copyWith(pausedPackIds: {'circadian'});
    final after = before.withPacksDetached();
    expect(after.pausedPackIds, isEmpty);
    expect(after.tasks, hasLength(before.tasks.length));
    for (final place in [null, 'casa', 'mare']) {
      expect(_scope(after, place), _scope(before, place));
    }
    expect(_scope(after), contains(_seed(after, 'wake').id));
    expect(_scope(after), isNot(contains(_seed(after, 'melatonin').id)));
  });

  test('vale all\'avvio e quando si importa un backup', () async {
    final old = await _packUser();
    final started = await _container(saved: {
      storageKeyFor(PrototypeMode.zero): jsonEncode(old.toJson()),
    });
    final imported = await _container(data: buildEmptyData());
    expect(
        imported.read(appProvider.notifier).importState(
            jsonEncode({'schema': 2, 'mode': 'zero', 'data': old.toJson()})),
        isTrue);
    for (final c in [started, imported]) {
      final d = c.read(appProvider);
      expect(d.tasks, hasLength(old.tasks.length));
      expect(d.appliedPackIds, isEmpty);
      expect(d.tasks.every((t) => d.isCore(t.id) && t.dormantSince == null),
          isTrue);
      // Ripartire dai dati gia' convertiti non cambia piu' niente.
      expect(identical(d.withPacksDetached(), d), isTrue);
    }
    // Lascia scadere il backup automatico.
    await Future<void>.delayed(const Duration(milliseconds: 2100));
  });

  testWidgets('la sezione Pacchetti non si vede', (tester) async {
    final c = await _container(
        data: buildEmptyData().copyWith(onboarding: OnboardingState.finished));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: const S(AppLang.it),
        child: MaterialApp(
          theme: WayTheme.build(),
          home: const Scaffold(body: PlacesScreen()),
        ),
      ),
    ));
    await tester.pump();
    const s = S(AppLang.it);
    await tester.scrollUntilVisible(find.text(s.hubNote), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text(s.packsSection), findsNothing);
    expect(find.text(s.packPreview), findsNothing);
  });
}
