import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'services/analytics.dart';
import 'services/notifications.dart';
import 'state/providers.dart' ;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  ));

  // I dati vengono letti prima del primo frame e iniettati con un override:
  // il controller resta sincrono e l'app non parte mai da uno stato vuoto
  // che poi cambia sotto gli occhi.
  final prefs = await SharedPreferences.getInstance();
  final boot = Bootstrap.load(prefs);

  // Statistiche anonime: partono solo se l'utente ha gia' detto si'.
  // Non attese: l'avvio non deve mai aspettare la rete.
  unawaited(Analytics.start(
      consent: prefs.getBool(analyticsConsentKey) ?? false));

  final notif = NotificationService(startLang(prefs));
  try {
    await notif.init();
  } catch (e, s) {
    // print (non debugPrint) cosi' l'errore e' visibile anche in release via
    // `adb logcat`. Diagnostico: si puo' rimettere debugPrint dopo.
    // ignore: avoid_print
    print('WAY Init notifiche FALLITO: $e\n$s');
  }
  try {
    await notif.scheduleFor(boot.data);
  } catch (_) {}

  // Container esplicito: serve al callback dei pulsanti della notifica
  // per segnare la task tramite il provider, nello stesso isolate dell'app.
  final container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(boot),
      notificationsProvider.overrideWithValue(notif),
    ],
  );

  void reply(ReminderReply r) =>
      container.read(appProvider.notifier).answerReminder(r);

  NotificationService.onReply = reply;
  // Se l'app e' stata aperta da chiusa toccando un pulsante: segna ora.
  try {
    final pending = await notif.pendingReplyOnLaunch();
    if (pending != null) reply(pending);
  } catch (_) {}

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const WayApp(),
    ),
  );
}
