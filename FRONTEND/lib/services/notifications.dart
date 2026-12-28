import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';

class Reminder {
  const Reminder(this.when, this.text, {this.taskId, this.maintenance = false});
  final DateTime when;
  final String text;
  final String? taskId; // se presente, la notifica porta i pulsanti di risposta

  /// Mantenimento: i pulsanti sono "Rispettata" e "Infranta", non "Fatto".
  final bool maintenance;

  /// Cio' che torna indietro col tocco: il giorno a cui si riferisce la
  /// domanda e la task. Una notifica puo' essere toccata anche il giorno dopo.
  String? get payload =>
      taskId == null ? null : '${Dates.key(when)}|$taskId';
}

/// Risposta data dai pulsanti di una notifica.
enum ReminderAnswer {
  done('check_done'),
  kept('check_kept'),
  broken('check_broken');

  const ReminderAnswer(this.actionId);
  final String actionId;
}

/// Il pulsante toccato: quale task, quale risposta e di che giorno si parlava
/// (null nelle notifiche programmate da versioni precedenti dell'app).
typedef ReminderReply = ({String taskId, ReminderAnswer answer, String? dayKey});

/// Notifiche locali per-task ricavate dai domini (giorni + finestra oraria):
/// "è il momento" all'ora di inizio, "scade tra 30/10 minuti" prima della fine.
class NotificationService {
  NotificationService([AppLang lang = AppLang.it]) : _s = S(lang);

  /// Testi nella lingua dell'app: li cambia [setLanguage].
  S _s;

  final _plugin = FlutterLocalNotificationsPlugin();

  NotificationDetails get _details => NotificationDetails(
    android: AndroidNotificationDetails(
      'way_reminders',
      _s.notifChannel,
      channelDescription: _s.notifChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_image',
    ),
    // iOS/macOS: senza questo blocco su iOS non viene mostrato NULLA.
    iOS: const DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  // Pulsanti delle notifiche AZIONABILI: "Fatto" alla scadenza delle
  // complete/measure, "Rispettata"/"Infranta" al check serale del mantenimento.
  List<(ReminderAnswer, String)> _answers({required bool maintenance}) =>
      maintenance
          ? [
              (ReminderAnswer.kept, _s.notifKept),
              (ReminderAnswer.broken, _s.notifBroken),
            ]
          : [(ReminderAnswer.done, _s.notifDone)];

  static String _category({required bool maintenance}) =>
      maintenance ? 'way_keep' : 'way_check';

  NotificationDetails _actionDetails({required bool maintenance}) =>
      NotificationDetails(
    android: AndroidNotificationDetails(
      'way_reminders',
      _s.notifChannel,
      channelDescription: _s.notifChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_image',
      actions: <AndroidNotificationAction>[
        for (final (answer, label) in _answers(maintenance: maintenance))
          AndroidNotificationAction(answer.actionId, label,
              showsUserInterface: true, cancelNotification: true),
      ],
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      categoryIdentifier: _category(maintenance: maintenance),
    ),
  );

  /// Chiamata quando l'utente risponde coi pulsanti della notifica. La
  /// imposta main() per instradare al provider (segna la task).
  static void Function(ReminderReply reply)? onReply;

  /// Legge la risposta da pulsante e payload. null = tocco sulla notifica
  /// senza pulsante, o senza task.
  static ReminderReply? parseReply(String? actionId, String? payload) {
    if (payload == null || payload.isEmpty) return null;
    for (final a in ReminderAnswer.values) {
      if (a.actionId != actionId) continue;
      final cut = payload.indexOf('|');
      return cut < 0
          ? (taskId: payload, answer: a, dayKey: null)
          : (
              taskId: payload.substring(cut + 1),
              answer: a,
              dayKey: payload.substring(0, cut),
            );
    }
    return null;
  }

  static void _onResponse(NotificationResponse resp) {
    final reply = parseReply(resp.actionId, resp.payload);
    if (reply != null) onReply?.call(reply);
  }

  /// Se l'app e' stata aperta da chiusa toccando un pulsante, torna la
  /// risposta da segnare (main la applica dopo aver creato il container).
  Future<ReminderReply?> pendingReplyOnLaunch() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    if (d?.didNotificationLaunchApp != true) return null;
    final r = d?.notificationResponse;
    return parseReply(r?.actionId, r?.payload);
  }

  Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(await FlutterTimezone.getLocalTimezone()));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('UTC'));
    }
    await _initPlugin();

    // Android: canale + permesso notifiche (Android 13+).
    final a = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    await _createChannel();

    // iOS: richiesta esplicita (ridondante con le init settings ma robusta se
    // il permesso era stato negato e poi riconcesso dalle impostazioni).
    final i = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await i?.requestPermissions(alert: true, badge: true, sound: true);
    final m = _plugin.resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin>();
    await m?.requestPermissions(alert: true, badge: true, sound: true);
  }

  /// Impostazioni del plugin. Si ripete al cambio di lingua: su iOS il testo
  /// dei pulsanti si registra qui.
  Future<void> _initPlugin() async {
    const android = AndroidInitializationSettings('@drawable/ic_stat_image');
    // iOS: chiedo i permessi al primo avvio (alert/badge/suono). Senza le
    // DarwinInitializationSettings il plugin su iOS non chiede nulla e non
    // mostra notifiche, in debug come in release.
    final darwin = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
      notificationCategories: [
        for (final maintenance in const [false, true])
          DarwinNotificationCategory(_category(maintenance: maintenance),
              actions: [
                for (final (answer, label)
                    in _answers(maintenance: maintenance))
                  DarwinNotificationAction.plain(answer.actionId, label,
                      options: {DarwinNotificationActionOption.foreground}),
              ]),
      ],
    );
    await _plugin.initialize(
      InitializationSettings(android: android, iOS: darwin, macOS: darwin),
      onDidReceiveNotificationResponse: _onResponse,
    );
  }

  /// Ricreare un canale che esiste gia' ne aggiorna solo nome e descrizione.
  Future<void> _createChannel() async {
    final a = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.createNotificationChannel(AndroidNotificationChannel(
      'way_reminders',
      _s.notifChannel,
      description: _s.notifChannelDesc,
      importance: Importance.high,
    ));
  }

  /// Cambio di lingua: aggiorna canale e pulsanti e riscrive i promemoria in
  /// coda.
  Future<void> setLanguage(AppLang lang, AppData data) async {
    if (lang == _s.lang) return;
    _s = S(lang);
    try {
      await _initPlugin();
      await _createChannel();
      await scheduleFor(data);
    } catch (_) {
      // best-effort: i nuovi testi valgono comunque dal prossimo giro.
    }
  }

  /// Ri-richiede il permesso notifiche su richiesta esplicita dell'utente
  /// (es. dal passo "promemoria" dell'onboarding). Idempotente.
  Future<void> ensurePermission() async {
    final a = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    final i = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await i?.requestPermissions(alert: true, badge: true, sound: true);
    final m = _plugin.resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin>();
    await m?.requestPermissions(alert: true, badge: true, sound: true);
  }

  /// Promemoria futuri per i prossimi [horizon] giorni, ordinati.
  List<Reminder> reminders(AppData data, {int horizon = 7}) {
    final now = DateTime.now();
    final todayKey = Dates.key(Dates.today());
    final weeklyDone = <String>{};

    // Messaggi gia' formattati, raggruppati per istante.
    final startMsgs = <DateTime, List<String>>{}; // inizio finestra
    // Promemoria AZIONABILI per-task (pulsanti di risposta): scadenza complete/
    // measure e check serale del mantenimento. Non raggruppati: ognuno ha il
    // suo pulsante, quindi la sua singola task.
    final actionable = <Reminder>[];

    for (var d = 0; d < horizon; d++) {
      final day = Dates.addDays(Dates.today(), d);
      final wd = Dates.weekdayIndex(day);
      final isToday = Dates.key(day) == todayKey;
      // Lo scope di quel giorno: una variante puo' valere solo in certi giorni.
      for (final t in data.tasksInScope(day)) {
        // Giorni e orari di quel giorno: una modifica puo' valere da domani.
        final config = t.configOn(day);
        if (!config.days.contains(wd)) continue;
        if (t.period == DomainPeriod.weekly) {
          final wk = '${t.id}|${Dates.key(Dates.mondayOf(day))}';
          if (weeklyDone.contains(wk)) continue;
          weeklyDone.add(wk);
        }
        // Codipendente: la finestra non e' l'orario fisso (0-23 di default)
        // ma quella che si apre quando si fa il trigger. Finche' il trigger
        // non e' fatto non si sa quando aprira' ne' quando scadra', e se la
        // finestra e' gia' persa (task fallita) non c'e' piu' nulla da
        // ricordare: prima partiva comunque "scade tra 30/10 minuti" a fine
        // giornata, anche a task gia' fallita. scheduleFor gira a ogni
        // cambio di stato, quindi checkare il trigger riprogramma gli avvisi.
        final codepWindow = t.isCodependent ? _codepWindow(data, t, day) : null;
        if (t.isCodependent && codepWindow == null) continue;
        final a = codepWindow?.open ??
            DateTime(day.year, day.month, day.day, 0, config.startMin);

        switch (t.kind) {
          case TaskKind.complete:
          case TaskKind.measure:
            // Niente promemoria se la task e' gia' completata oggi.
            if (isToday && data.percentOf(t, day) >= 100) continue;
            // Codipendente: la finestra si apre quando checki il trigger,
            // niente "è il momento" (lo sai gia').
            if (codepWindow == null && a.isAfter(now)) {
              (startMsgs[a] ??= <String>[]).add(_s.notifStart(t.name));
            }
            // Scadenza = ora di fine finestra. Due avvisi: 30 e 10 minuti
            // prima (prima esisteva solo quello dei 30, e quello dei 10 no).
            final deadline = codepWindow?.close ??
                DateTime(day.year, day.month, day.day, 0, config.endMin);
            final st = data.derivedStreak(t);
            final streak = st >= 3 ? _s.notifStreak(st) : '';
            for (final m in const [30, 10]) {
              final w = deadline.subtract(Duration(minutes: m));
              // Avviso solo se cade dentro la finestra e nel futuro.
              if (w.isAfter(now) && !w.isBefore(a)) {
                actionable.add(Reminder(
                    w, '${_s.notifDeadline(t.name, m)}$streak',
                    taskId: t.id));
              }
            }
          case TaskKind.maintenance:
            // Niente promemoria passivi. Solo un check serale per le task di
            // mantenimento a bassa consistenza (ultimamente fallite spesso).
            final created = t.createdOn;
            final oldEnough = created != null &&
                day.difference(Dates.dayOf(created)).inDays >= 7;
            if (oldEnough && data.recentStats(t).successRate < 0.6) {
              final alreadyDone = isToday && data.percentOf(t, day) >= 100;
              // Fix: una task di mantenimento gia' INFRANTA oggi (fallita) non
              // deve ricevere il check serale "rispettata oggi?". Per il
              // mantenimento valueOf != 0 = infranta; l'esito di oggi e' sempre
              // deciso (intatta o infranta), quindi non si ricorda piu' nulla.
              final brokenToday = isToday && data.valueOf(t, day) != 0;
              final e = DateTime(day.year, day.month, day.day, 20, 0);
              if (!alreadyDone && !brokenToday && e.isAfter(now)) {
                actionable.add(Reminder(e, _s.notifEvening(t.name),
                    taskId: t.id, maintenance: true));
              }
            }
          case TaskKind.abstinence:
            if (a.isAfter(now)) {
              (startMsgs[a] ??= <String>[])
                  .add(_s.notifCleanDay(t.name));
            }
        }
      }
    }

    final out = <Reminder>[];
    void emit(Map<DateTime, List<String>> groups, String Function(int) many) {
      groups.forEach((when, msgs) {
        if (msgs.length > 2) {
          out.add(Reminder(when, many(msgs.length)));
        } else {
          for (final m in msgs) {
            out.add(Reminder(when, m));
          }
        }
      });
    }

    emit(startMsgs, _s.notifMany);
    out.addAll(actionable);

    out.sort((a, b) => a.when.compareTo(b.when));
    return out;
  }

  /// Finestra REALE di una codipendente in [day], o null se non c'e' nulla
  /// da ricordare: giorni futuri (il trigger non e' ancora fatto), trigger
  /// non fatto oggi, task fuori programma, o finestra gia' persa (fallita).
  /// [open] = minuto in cui e' stato fatto il trigger; [close] = fine della
  /// finestra (fine giornata se la codipendente non ha un limite).
  ({DateTime open, DateTime close})? _codepWindow(
      AppData data, Task t, DateTime day) {
    if (Dates.key(day) != Dates.key(Dates.today())) return null;
    if (!data.appliesOn(t, day)) return null; // trigger non fatto oggi
    if (data.windowPassedToday(t)) return null; // gia' fallita
    final w = data.windowNow(t);
    if (!w.open) return null;
    final trigMin = data.doneMinute(data.triggerOn(t, day)!.id, day) ?? 0;
    final closeMin = w.closesAt ?? 24 * 60;
    return (
      open: DateTime(day.year, day.month, day.day, 0, trigMin),
      close: DateTime(day.year, day.month, day.day, 0, closeMin),
    );
  }

  Reminder? next(AppData data) {
    final r = reminders(data);
    return r.isEmpty ? null : r.first;
  }

  // scheduleFor parte a OGNI cambio di stato e non viene atteso: senza
  // serializzazione piu' giri si accavallavano (cancelAll di uno a meta' del
  // ciclo dell'altro) e potevano lasciare la coda incompleta o con dati
  // vecchi. Ora un solo giro alla volta, e se nel frattempo arrivano nuovi
  // dati si rifà un giro solo con gli ultimi.
  Future<void>? _running;
  AppData? _queued;

  Future<void> scheduleFor(AppData data) {
    _queued = data;
    return _running ??= _drain();
  }

  Future<void> _drain() async {
    try {
      while (_queued != null) {
        final d = _queued!;
        _queued = null;
        await _scheduleNow(d);
      }
    } finally {
      _running = null;
    }
  }

  Future<void> _scheduleNow(AppData data) async {
    // Sveglie esatte se concesse: in modalita' inesatta Android (Doze)
    // rinvia le notifiche anche di ore, e "scade tra 10/30 minuti" arrivava
    // tardi o non arrivava prima della scadenza.
    _exact = await canExact();
    await _plugin.cancelAll();
    // iOS tiene al massimo 64 notifiche in coda e scarta in silenzio le
    // altre: ne programmo al piu' 60 (le piu' vicine, la lista e' gia'
    // ordinata) lasciando posto al promemoria backup e alle notifiche di
    // test. La coda si riempie di nuovo a ogni scheduleFor.
    final max = defaultTargetPlatform == TargetPlatform.iOS ? _iosMax : 400;
    var id = 1;
    for (final r in reminders(data)) {
      if (id > max) break;
      await _one(id++, r);
    }
    await _scheduleBackupReminder();
  }

  bool _exact = false;

  static const _iosMax = 60;

  /// Promemoria settimanale: ricordati di salvare un backup esterno.
  /// Ricorre ogni domenica alle 20:00 (reinserito a ogni scheduleFor).
  Future<void> _scheduleBackupReminder() async {
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, 20);
    while (when.weekday != DateTime.sunday || !when.isAfter(now)) {
      when = when.add(const Duration(days: 1));
    }
    try {
      await _plugin.zonedSchedule(
        500,
        _s.notifBackupTitle,
        _s.notifBackupBody,
        when,
        _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } catch (_) {
      // promemoria best-effort: non deve mai rompere lo scheduling principale.
    }
  }

  Future<void> _one(int id, Reminder r) async {
    final when = tz.TZDateTime.from(r.when, tz.local);
    // Con taskId: notifica coi pulsanti di risposta.
    final details = r.taskId != null
        ? _actionDetails(maintenance: r.maintenance)
        : _details;
    Future<void> go(AndroidScheduleMode mode) => _plugin.zonedSchedule(
        id, 'WAY', r.text, when, details,
        payload: r.payload,
        androidScheduleMode: mode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime);
    try {
      await go(_exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle);
    } catch (_) {
      // Permesso sveglie esatte revocato nel frattempo: ripiega su inesatta.
      try {
        await go(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (_) {}
    }
  }

  Future<void> sendTest() =>
      _plugin.show(999000, 'WAY — test', 'Se la vedi, le notifiche funzionano.', _details);

  /// Notifica PIANIFICATA (coda vera, non show immediato) tra 1 minuto:
  /// testa il percorso in background e l'affidabilità dello scheduling.
  /// Programma una notifica tra 1 minuto e restituisce una diagnostica leggibile.
  Future<String> sendDelayedTest() async {
    final exact = await canExact();
    final when = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 1));
    String mode;
    try {
      await _plugin.zonedSchedule(
        999001,
        'WAY — test tra 1 minuto',
        'Se la vedi, le notifiche programmate funzionano.',
        when,
        _details,
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
      mode = exact ? 'esatta' : 'INESATTA (Android la ritarda)';
    } catch (e) {
      mode = 'ERRORE: $e';
    }
    final pending = await pendingCount();
    final hh = when.hour.toString().padLeft(2, '0');
    final mm = when.minute.toString().padLeft(2, '0');
    return 'Fuso: ${tz.local.name}\n'
        'Programmata per: $hh:$mm\n'
        'Modalità: $mode\n'
        'In coda: $pending';
  }

  /// Apre le impostazioni per concedere le sveglie esatte (Android 12+).
  Future<void> requestExact() async {
    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestExactAlarmsPermission();
  }

  /// Le "sveglie esatte" sono concesse? (causa n.1 delle notifiche che non partono)
  Future<bool> canExact() async {
    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return (await a?.canScheduleExactNotifications()) ?? false;
  }

  Future<int> pendingCount() async =>
      (await _plugin.pendingNotificationRequests()).length;
}
