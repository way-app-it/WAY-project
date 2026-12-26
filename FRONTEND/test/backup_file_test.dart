import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/services/backup_file.dart';
import 'package:way/state/providers.dart';

// Backup su file: nome, decodifica dei byte, controllo di forma e giro
// completo export -> file -> import anche con backup molto grandi.

Future<ProviderContainer> _container(PrototypeMode mode) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(Bootstrap(
        mode: mode,
        data: mode == PrototypeMode.proxy
            ? buildProxyData()
            : buildEmptyData())),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('nome file con la data, zero-padded', () {
    expect(backupFileName(DateTime(2026, 3, 7, 23, 59)),
        'way_backup_2026-03-07.json');
    expect(backupFileName(DateTime(2026, 12, 17)),
        'way_backup_2026-12-17.json');
  });

  group('decodifica byte', () {
    test('UTF-8 semplice e con spazi ai bordi', () {
      expect(decodeBackupBytes(utf8.encode('  {"a":1}\n')), '{"a":1}');
    });

    test('toglie il BOM UTF-8', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode('{"data":{}}')];
      expect(decodeBackupBytes(bytes), '{"data":{}}');
    });

    test('mantiene i caratteri non ASCII', () {
      expect(decodeBackupBytes(utf8.encode('{"n":"caffè ☕"}')),
          '{"n":"caffè ☕"}');
    });

    test('byte non UTF-8 (es. un\'immagine) -> null', () {
      expect(decodeBackupBytes([0xFF, 0xD8, 0xFF, 0xE0, 0x00]), isNull);
    });
  });

  group('formato', () {
    BackupReadStatus status(String raw) => readBackup(raw).status;
    const empty = '{"tasks":[],"places":[],"log":{}}';

    test('accetta il formato attuale, con firma e data', () {
      final at = DateTime(2026, 12, 26, 21, 3);
      final raw =
          encodeBackup(buildProxyData(), mode: PrototypeMode.zero, savedAt: at);
      final j = jsonDecode(raw) as Map<String, dynamic>;
      expect(j['app'], 'way');
      expect(j['kind'], 'backup');
      final read = readBackup(raw);
      expect(read.status, BackupReadStatus.ok);
      expect(read.savedAt, at);
    });

    test('accetta i backup salvati prima della firma', () {
      final raw = jsonEncode({
        'schema': 2,
        'mode': 'zero',
        'data': buildProxyData().toJson(),
      });
      final read = readBackup(raw);
      expect(read.status, BackupReadStatus.ok);
      expect(read.savedAt, isNull);
      expect(read.data!.tasks.length, buildProxyData().tasks.length);
    });

    test('un backup vuoto ma ben formato si legge: decide il confronto', () {
      expect(status('{"schema":2,"data":$empty}'), BackupReadStatus.ok);
    });

    test('rifiuta tutto cio\' che non e\' un backup WAY', () {
      for (final raw in [
        '',
        'ciao',
        '[1,2]',
        '{"schema":2}',
        '{"data":[]}',
        '{"data":{}}',
        '{"schema":2,"data":{}}',
        '{"data":$empty}',
        '{"app":"altro","kind":"backup","schema":2,"data":$empty}',
        '{"app":"way","kind":"altro","schema":2,"data":$empty}',
        // backup troncato, come succede quando gli appunti tagliano il testo
        '{"schema":2,"data":{"tasks":[{"id":',
        // task senza campi obbligatori e giorno illeggibile
        '{"schema":2,"data":{"tasks":[{}],"places":[],"log":{}}}',
        '{"schema":2,"data":{"tasks":[],"places":[],"log":{"ieri":{"a":1}}}}',
      ]) {
        expect(status(raw), BackupReadStatus.invalid, reason: raw);
      }
    });

    test('riconosce un formato piu\' recente', () {
      expect(status('{"app":"way","kind":"backup","schema":3,"data":{}}'),
          BackupReadStatus.tooNew);
    });
  });

  group('giro completo export -> file -> import', () {
    test('i dati tornano identici, anche col BOM', () async {
      final src = await _container(PrototypeMode.proxy);
      final json = src.read(appProvider.notifier).exportState();
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(json)];

      final text = decodeBackupBytes(bytes)!;
      expect(readBackup(text).status, BackupReadStatus.ok);

      final dst = await _container(PrototypeMode.zero);
      expect(dst.read(appProvider.notifier).importState(text), isTrue);
      // L'import ripassa dalla pipeline di scrittura (dormienza, obiettivi):
      // confronto con la stessa sorgente reimportata su se stessa.
      expect(src.read(appProvider.notifier).importState(json), isTrue);
      expect(jsonEncode(dst.read(appProvider).toJson()),
          jsonEncode(src.read(appProvider).toJson()));
    });

    test('un backup di vari MB passa senza problemi', () async {
      final src = await _container(PrototypeMode.proxy);
      final j = jsonDecode(src.read(appProvider.notifier).exportState())
          as Map<String, dynamic>;
      // Gonfia il file oltre i limiti tipici degli appunti (~1 MB).
      j['pad'] = 'x' * (5 * 1024 * 1024);
      final bytes = utf8.encode(jsonEncode(j));
      expect(bytes.length, greaterThan(5 * 1024 * 1024));

      final text = decodeBackupBytes(bytes)!;
      expect(readBackup(text).status, BackupReadStatus.ok);
      final dst = await _container(PrototypeMode.zero);
      expect(dst.read(appProvider.notifier).importState(text), isTrue);
      expect(dst.read(appProvider).tasks.length,
          src.read(appProvider).tasks.length);
    });
  });
}
