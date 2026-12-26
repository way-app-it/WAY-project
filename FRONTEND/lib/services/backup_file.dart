import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../models/app_data.dart';

/// Backup su file: salvataggio in una cartella scelta dall'utente e import
/// scegliendo il file .json dal dispositivo. Serve perche' il copia/incolla
/// degli appunti non regge i backup lunghi (limiti di clipboard e chat).
///
/// La logica pura (nome file, decodifica, formato) e' separata dalle
/// chiamate al file picker per poterla testare senza piattaforma.

/// Nome del file di backup, con la data cosi' i salvataggi non si sovrascrivono.
String backupFileName(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'way_backup_${now.year}-${two(now.month)}-${two(now.day)}.json';
}

/// Decodifica i byte di un file di backup in testo JSON.
/// Accetta il BOM UTF-8 (alcuni editor/app lo aggiungono) e spazi ai bordi.
/// Ritorna null se i byte non sono UTF-8 valido.
String? decodeBackupBytes(List<int> bytes) {
  try {
    return normalizeBackupText(utf8.decode(bytes));
  } on FormatException {
    return null;
  }
}

/// Pulisce un testo di backup (da file o appunti): toglie BOM e spazi ai bordi.
String normalizeBackupText(String raw) {
  var s = raw;
  if (s.startsWith('\uFEFF')) s = s.substring(1);
  return s.trim();
}

/// Versione del formato scritta nei backup. Va alzata solo se le versioni
/// vecchie dell'app non saprebbero piu' leggere il file.
const backupSchema = 2;

/// Firma dei backup WAY. I file salvati prima della firma non ce l'hanno e
/// restano validi: li si riconosce da 'schema' e dalle sezioni di 'data'.
const _backupApp = 'way';
const _backupKind = 'backup';

/// Scrive un backup nel formato ufficiale.
String encodeBackup(AppData data,
        {required PrototypeMode mode, required DateTime savedAt}) =>
    jsonEncode({
      'app': _backupApp,
      'kind': _backupKind,
      'schema': backupSchema,
      'savedAt': savedAt.toIso8601String(),
      'mode': mode.name,
      'data': data.toJson(),
    });

/// invalid: non e' un backup WAY (o e' rotto). tooNew: lo e', ma l'ha scritto
/// una versione dell'app piu' recente di questa.
enum BackupReadStatus { ok, invalid, tooNew }

class BackupRead {
  const BackupRead._(this.status, [this.data, this.savedAt]);

  final BackupReadStatus status;

  /// Presente solo con [BackupReadStatus.ok].
  final AppData? data;

  /// Quando e' stato salvato; null nei backup precedenti alla firma.
  final DateTime? savedAt;
}

/// Legge un backup senza toccare lo stato dell'app. Accetta solo il formato
/// WAY: un JSON qualsiasi, anche con una sezione "data", viene rifiutato.
/// [repair] sistema i dati dei salvataggi vecchi: se fallisce, il backup non
/// e' utilizzabile.
BackupRead readBackup(String raw, [AppData Function(AppData)? repair]) {
  const invalid = BackupRead._(BackupReadStatus.invalid);
  try {
    final j = jsonDecode(normalizeBackupText(raw));
    if (j is! Map<String, dynamic>) return invalid;
    if (j.containsKey('app') &&
        (j['app'] != _backupApp || j['kind'] != _backupKind)) {
      return invalid;
    }
    final schema = j['schema'];
    if (schema is! int || schema < 1) return invalid;
    final data = j['data'];
    if (data is! Map<String, dynamic>) return invalid;
    if (schema > backupSchema) {
      return const BackupRead._(BackupReadStatus.tooNew);
    }
    // Ogni versione dell'app ha sempre scritto queste sezioni, anche vuote.
    if (data['tasks'] is! List ||
        data['places'] is! List ||
        data['log'] is! Map) {
      return invalid;
    }
    final parsed = AppData.fromJson(data);
    if (!_hasValidDays(parsed)) return invalid;
    final savedAt = j['savedAt'];
    return BackupRead._(BackupReadStatus.ok, repair?.call(parsed) ?? parsed,
        savedAt is String ? DateTime.tryParse(savedAt) : null);
  } catch (_) {
    return invalid;
  }
}

final _dayKey = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Una data illeggibile farebbe fallire i calcoli a ogni avvio: meglio
/// fermarla qui che ritrovarsi con l'app che non si apre.
bool _hasValidDays(AppData d) => [
      ...d.log.keys,
      ...d.ledger.keys,
      ...d.presentDays,
      if (d.lastLifecycleDay.isNotEmpty) d.lastLifecycleDay,
      for (final g in d.goals) ...g.readings.map((r) => r.day),
      for (final p in d.pauses) ...[p.from, if (p.to != null) p.to!],
    ].every((k) => _dayKey.hasMatch(k) && DateTime.tryParse(k) != null);

/// Esito della scelta di un file di backup.
enum BackupPickStatus { ok, cancelled, unreadable }

class BackupPick {
  final BackupPickStatus status;
  final String? text;
  const BackupPick(this.status, [this.text]);
}

/// Apre il selettore file del sistema e legge il backup scelto.
/// FileType.any: i .json arrivati da Drive/WhatsApp/Telegram spesso hanno un
/// MIME generico e verrebbero nascosti da un filtro per estensione.
Future<BackupPick> pickBackupFile() async {
  final res = await FilePicker.platform.pickFiles(
    type: FileType.any,
    withData: true,
  );
  if (res == null || res.files.isEmpty) {
    return const BackupPick(BackupPickStatus.cancelled);
  }
  final f = res.files.single;
  List<int>? bytes = f.bytes;
  if (bytes == null && f.path != null) {
    try {
      bytes = await File(f.path!).readAsBytes();
    } catch (_) {
      bytes = null;
    }
  }
  final text = bytes == null ? null : decodeBackupBytes(bytes);
  if (text == null) return const BackupPick(BackupPickStatus.unreadable);
  return BackupPick(BackupPickStatus.ok, text);
}

/// Salva il backup in una posizione scelta dall'utente (Download, Drive...).
/// Ritorna false se l'utente annulla.
Future<bool> saveBackupFile(String json, DateTime now) async {
  final bytes = Uint8List.fromList(utf8.encode(json));
  final name = backupFileName(now);
  final path = await FilePicker.platform.saveFile(
    fileName: name,
    type: FileType.custom,
    allowedExtensions: const ['json'],
    bytes: bytes,
  );
  if (path == null) return false;
  // Desktop: saveFile restituisce solo il percorso, la scrittura e' nostra.
  // Mobile: il plugin ha gia' scritto i byte.
  if (!Platform.isAndroid && !Platform.isIOS) {
    await File(path).writeAsBytes(bytes, flush: true);
  }
  return true;
}
