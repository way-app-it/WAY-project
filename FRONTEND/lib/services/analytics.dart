import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// Statistiche d'uso anonime con PostHog (cloud UE), SOLO con consenso.
///
/// - Chiave e host arrivano dalla build:
///   `flutter build apk --dart-define=POSTHOG_KEY=phc_xxx`
///   (opzionale `--dart-define=POSTHOG_HOST=...`, default UE). Senza chiave
///   il servizio e' spento del tutto: build di sviluppo e test non mandano
///   nulla.
/// - Finche' l'utente non accetta l'SDK non viene nemmeno inizializzato:
///   nessun identificativo salvato sul telefono, nessuna chiamata di rete.
/// - Solo eventi anonimi: niente identify, niente profili persona, niente
///   session replay, niente sondaggi o feature flag. Mai nomi di task,
///   obiettivi o ambienti nelle proprieta': solo tipi e conteggi.
class Analytics {
  Analytics._();

  static const _key = String.fromEnvironment('POSTHOG_KEY');
  static const _host = String.fromEnvironment('POSTHOG_HOST',
      defaultValue: 'https://eu.i.posthog.com');

  /// Il servizio esiste in questa build (chiave presente, piattaforma mobile).
  static bool get available =>
      _key.isNotEmpty &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool _ready = false;
  static bool _on = false;

  /// Da main(): parte solo se l'utente ha gia' acconsentito.
  static Future<void> start({required bool consent}) async {
    if (consent) await setEnabled(true);
  }

  /// Accende o spegne la raccolta. Spegnendo si cancella anche l'id anonimo,
  /// cosi' un eventuale nuovo consenso riparte da un utente nuovo.
  static Future<void> setEnabled(bool on) async {
    if (!available) return;
    try {
      if (on) {
        if (!_ready) {
          final config = PostHogConfig(_key)
            ..host = _host
            ..personProfiles = PostHogPersonProfiles.never
            ..captureApplicationLifecycleEvents = true
            ..sessionReplay = false
            ..surveys = false
            ..preloadFeatureFlags = false
            ..sendFeatureFlagEvent = false;
          await Posthog().setup(config);
          _ready = true;
        }
        // L'opt-out del nativo e' persistente: dopo un "no" seguito da un
        // "si'" va riacceso esplicitamente.
        await Posthog().optIn();
        _on = true;
      } else if (_ready) {
        _on = false;
        await Posthog().optOut();
        await Posthog().reset();
      }
    } catch (e) {
      // Le statistiche non devono mai rompere l'app.
      _on = false;
      debugPrint('WAY analytics: $e');
    }
  }

  /// Registra la schermata aperta (evento `$screen`). Solo col consenso.
  static void screen(String name) {
    if (!_on) return;
    unawaited(
        Posthog().screen(screenName: name).catchError((Object _) {}));
  }

  /// Registra un evento ("oggetto verbo", minuscolo, come consiglia PostHog).
  /// Non fa nulla se il consenso manca o la build non ha la chiave.
  static void track(String event, [Map<String, Object>? props]) {
    if (!_on) return;
    unawaited(Posthog()
        .capture(eventName: event, properties: props)
        .catchError((Object _) {}));
  }
}

/// Manda a PostHog le schermate aperte, passando per [Analytics] cosi' resta
/// tutto dietro al consenso (il PosthogObserver dell'SDK chiamerebbe il
/// nativo anche senza). Conta solo le pagine con un nome in RouteSettings.
class AnalyticsRouteObserver extends NavigatorObserver {
  void _report(Route<dynamic>? route) {
    if (route is! PageRoute) return;
    final name = route.settings.name;
    if (name == null || name.isEmpty) return;
    Analytics.screen(name);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _report(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report(previousRoute);
}
