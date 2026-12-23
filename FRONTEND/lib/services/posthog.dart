import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

/// Credenziali PostHog iniettate a build time con --dart-define
/// (vedi .env.example):
///
/// ```bash
/// flutter run --dart-define-from-file=.env
/// ```
class PosthogEnv {
  static const projectToken = String.fromEnvironment('POSTHOG_PROJECT_TOKEN');
  static const host = String.fromEnvironment(
    'POSTHOG_HOST',
    defaultValue: 'https://us.i.posthog.com',
  );
}

/// Registra un evento di prodotto. Fire-and-forget: non solleva mai errori e
/// non blocca l'app; le proprieta' null vengono scartate.
void trackEvent(String event, [Map<String, Object?> properties = const {}]) {
  try {
    final props = <String, Object>{
      for (final e in properties.entries)
        if (e.value != null) e.key: e.value!,
    };
    Posthog()
        .capture(eventName: event, properties: props.isEmpty ? null : props)
        .catchError((_) {});
  } catch (_) {
    // L'analytics non deve mai rompere il lavoro dell'app.
  }
}

/// Logger dedicato all'export verso PostHog Logs. Solo le righe emesse da qui
/// vengono esportate: `print`/`debugPrint` e i log esistenti dell'app non
/// passano da questo logger. Fire-and-forget: non solleva mai errori e non
/// attende la consegna; il flush e' gestito dall'SDK (intervallo e background).
class PosthogLog {
  static void info(String body, [Map<String, Object> attributes = const {}]) =>
      _emit(() => Posthog().logger.info(body, attributes));

  static void warn(String body, [Map<String, Object> attributes = const {}]) =>
      _emit(() => Posthog().logger.warn(body, attributes));

  static void _emit(void Function() send) {
    try {
      send();
    } catch (_) {
      // I log non devono mai rompere il lavoro dell'app.
    }
  }
}

/// Configura una sola volta l'SDK PostHog da Dart (setup manuale).
///
/// L'auto-init nativo e' disattivato con `com.posthog.posthog.AUTO_INIT=false`
/// in AndroidManifest.xml, ios/Runner/Info.plist e macos/Runner/Info.plist.
/// Su Flutter Web `setup()` e' un no-op: l'SDK parte dallo snippet posthog-js
/// in web/index.html.
///
/// Dopo il setup, il resto dell'app usa il singleton `Posthog()`.
Future<void> setupPostHog({
  String projectToken = PosthogEnv.projectToken,
  String host = PosthogEnv.host,
}) async {
  final trimmedToken = projectToken.trim();
  // Senza token l'SDK resta non inizializzato (mai una chiave vuota).
  if (trimmedToken.isEmpty) {
    if (kDebugMode) {
      developer.log(
        'POSTHOG_PROJECT_TOKEN variable required by PostHog is missing or un-configured, this causes events to be silently missed. This error stops appearing once POSTHOG_PROJECT_TOKEN is configured',
        name: 'PostHog',
        level: 1000,
      );
    }
    return;
  }

  try {
    final trimmedHost =
        host.trim().isEmpty ? 'https://us.i.posthog.com' : host.trim();
    final config = PostHogConfig(trimmedToken);
    config.host = trimmedHost;
    config.debug = kDebugMode;
    // Errori Flutter / platform dispatcher non gestiti -> $exception.
    config.errorTrackingConfig.captureFlutterErrors = true;
    config.errorTrackingConfig.capturePlatformDispatcherErrors = true;
    config.errorTrackingConfig.captureIsolateErrors = true;
    config.errorTrackingConfig.captureNativeExceptions = true;
    config.logsConfig.serviceName = 'way-app';
    config.logsConfig.environment = kReleaseMode ? 'production' : 'development';
    await Posthog().setup(config);
    PosthogLog.info('posthog logging ready', {'debug_build': kDebugMode});
  } catch (e) {
    // L'analytics non deve mai impedire l'avvio dell'app.
    if (kDebugMode) {
      developer.log('PostHog setup failed: $e', name: 'PostHog', level: 1000);
    }
  }
}
