import 'dart:convert';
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
import 'package:way/models/backup_diff.dart';
import 'package:way/screens/account_screen.dart';
import 'package:way/services/backup_file.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

// Ripristino: confronto con i dati attuali, avviso di sovrascrizione, copia di
// sicurezza e ritorno indietro.

String _key(int daysAgo) => Dates.key(Dates.addDays(Dates.today(), -daysAgo));

/// Stessa demo, ma con lo storico che finisce [daysAgo] giorni fa.
AppData _until(AppData d, int daysAgo) {
  final last = _key(daysAgo);
  return d.copyWith(
    log: {
      for (final e in d.log.entries)
        if (e.key.compareTo(last) <= 0) e.key: e.value,
    },
    presentDays: {
      for (final k in d.presentDays)
        if (k.compareTo(last) <= 0) k,
    },
  );
}

String _encode(AppData d) =>
    encodeBackup(d, mode: PrototypeMode.zero, savedAt: DateTime.now());

Future<ProviderContainer> _container(AppData data) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider
        .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: data)),
  ]);
  addTearDown(c.dispose);
  return c;
}

/// Il font di prova e' molto piu' largo di Manrope e farebbe uscire i pulsanti
/// di Account dallo schermo.
Future<void> _loadManrope() async {
  final loader = FontLoader('Manrope');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    loader.addFont(File('assets/fonts/Manrope-$w.ttf')
        .readAsBytes()
        .then((b) => ByteData.sublistView(b)));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadManrope);

  final demo = buildProxyData();
  final empty = buildEmptyData();

  group('confronto', () {
    test('stessi dati: nessun avviso', () {
      final d = BackupDiff.between(demo, readBackup(_encode(demo)).data!);
      expect(d.isConflict, isFalse);
      expect(d.needsWarning, isFalse);
    });

    test('telefono senza dati: nessun avviso, nemmeno col backup vuoto', () {
      expect(BackupDiff.between(empty, demo).needsWarning, isFalse);
      expect(BackupDiff.between(empty, empty).needsWarning, isFalse);
    });

    test('backup vuoto', () {
      final d = BackupDiff.between(demo, empty);
      expect(d.backupIsEmpty, isTrue);
      expect(d.needsWarning, isTrue);
      expect(d.lostTasks, demo.tasks.length);
      expect(d.hasOtherEdits, isFalse);
    });

    test('backup piu\' vecchio: conta i giorni persi', () {
      final d = BackupDiff.between(demo, _until(demo, 5));
      expect(d.isOlder, isTrue);
      expect(d.lostDays,
          DataSummary.of(demo).days - DataSummary.of(_until(demo, 5)).days);
      expect(d.lostDays, greaterThan(0));
      expect(d.needsWarning, isTrue);
    });

    test('backup piu\' recente che contiene tutto: nessun avviso', () {
      final old = _until(demo, 5);
      final newer = demo.copyWith(tasks: [
        demo.tasks.first.copyWith(name: 'Rinominata dopo'),
        ...demo.tasks.skip(1),
      ]);
      expect(BackupDiff.between(old, newer).needsWarning, isFalse);
    });

    test('stesso giorno, task rinominata: conflitto', () {
      final other = demo.copyWith(tasks: [
        demo.tasks.first.copyWith(name: 'Altro nome'),
        ...demo.tasks.skip(1),
      ]);
      final d = BackupDiff.between(demo, other);
      expect(d.isOlder, isFalse);
      expect(d.hasOtherEdits, isTrue);
      expect(d.needsWarning, isTrue);
    });

    test('ruggine e contatori automatici non sono un conflitto', () {
      final other = demo.copyWith(
          tasks: [for (final t in demo.tasks) t.copyWith(rust: 3, fail: 2)]);
      expect(BackupDiff.between(demo, other).needsWarning, isFalse);
    });
  });

  group('copia di sicurezza', () {
    test('il ripristino si puo\' annullare', () async {
      final c = await _container(demo);
      final app = c.read(appProvider.notifier);
      final before = c.read(appProvider).tasks.map((t) => t.id).toList();
      expect(app.safetyCopy, isNull);

      expect(await app.restoreBackup(_encode(empty)), isTrue);
      expect(c.read(appProvider).tasks, isEmpty);

      final copy = app.safetyCopy!;
      expect(await app.restoreBackup(copy), isTrue);
      expect(c.read(appProvider).tasks.map((t) => t.id).toList(), before);
      expect(app.safetyCopy, isNull);
    });

    test('un archivio vuoto non cancella la copia buona', () async {
      final c = await _container(demo);
      final app = c.read(appProvider.notifier);
      await app.restoreBackup(_encode(empty));
      final copy = app.safetyCopy;
      await app.restoreBackup(_encode(empty));
      expect(app.safetyCopy, copy);
    });

    test('backup non valido: dati e copia restano come sono', () async {
      final c = await _container(demo);
      final app = c.read(appProvider.notifier);
      final before = jsonEncode(c.read(appProvider).toJson());
      expect(await app.restoreBackup('{"data":{}}'), isFalse);
      expect(jsonEncode(c.read(appProvider).toJson()), before);
      expect(app.safetyCopy, isNull);
    });
  });

  group('da Account, con gli appunti', () {
    const s = S(AppLang.it);

    Future<ProviderContainer> open(
        WidgetTester t, AppData data, String clipboard) async {
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async =>
              call.method == 'Clipboard.getData' ? {'text': clipboard} : null);
      addTearDown(() => t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final c = await _container(data);
      await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: L10nScope(
          strings: s,
          child: MaterialApp(
              theme: WayTheme.build(), home: const AccountScreen()),
        ),
      ));
      await t.scrollUntilVisible(find.text(s.importBackup), 300,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(find.text(s.importBackup));
      await t.pumpAndSettle();
      return c;
    }

    testWidgets('backup vuoto: si sostituisce solo scrivendo la parola',
        (t) async {
      final c = await open(t, demo, _encode(empty));
      expect(find.text(s.backupOverwriteTitle), findsOneWidget);
      expect(find.text(s.backupIsEmpty), findsOneWidget);

      await t.ensureVisible(find.text(s.backupReplaceAction));
      await t.tap(find.text(s.backupReplaceAction));
      await t.pumpAndSettle();
      expect(c.read(appProvider).tasks, isNotEmpty);

      await t.enterText(find.byType(TextField), 'conferma ');
      await t.pumpAndSettle();
      await t.ensureVisible(find.text(s.backupReplaceAction));
      await t.tap(find.text(s.backupReplaceAction));
      await t.pumpAndSettle();
      expect(c.read(appProvider).tasks, isEmpty);
      await t.pump(const Duration(seconds: 10));

      // La riga per tornare indietro compare subito e riporta i dati.
      await t.scrollUntilVisible(find.text(s.backupUndoRestore), 200,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(find.text(s.backupUndoRestore));
      await t.pumpAndSettle();
      await t.tap(find.text(s.restore));
      await t.pumpAndSettle();
      expect(c.read(appProvider).tasks.length, demo.tasks.length);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('tenere i dati attuali non cambia niente', (t) async {
      final c = await open(t, demo, _encode(_until(demo, 5)));
      final before = jsonEncode(c.read(appProvider).toJson());
      expect(find.text(s.backupIsOlder), findsOneWidget);
      await t.ensureVisible(find.text(s.backupKeepCurrent));
      await t.tap(find.text(s.backupKeepCurrent));
      await t.pumpAndSettle();
      expect(jsonEncode(c.read(appProvider).toJson()), before);
      expect(find.text(s.backupUndoRestore), findsNothing);
    });

    testWidgets('formato sbagliato: messaggio che resta a schermo', (t) async {
      final c = await open(t, demo, '{"data":{}}');
      expect(find.text(s.backupInvalidBody), findsOneWidget);
      await t.tap(find.text(s.ok));
      await t.pumpAndSettle();
      expect(c.read(appProvider).tasks, isNotEmpty);
    });
  });
}
