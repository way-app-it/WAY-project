import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/dates.dart';
import '../models/app_data.dart';
import '../models/sabus_scoring.dart';

/// Richiesta di recensione dello store (App Store / Google Play), dopo una
/// giornata chiusa al 100%.
///
/// - La finestra e' quella del sistema: iOS e Google Play decidono se
///   mostrarla davvero e non dicono se l'utente ha votato.
/// - Le regole degli store vietano di farla precedere da domande ("ti piace
///   WAY?") e di legarla a un pulsante: percio' parte solo da qui.
class ReviewPrompt {
  ReviewPrompt(
    this._prefs, {
    Future<bool> Function()? isAvailable,
    Future<void> Function()? request,
    this.firstWait = const Duration(seconds: 4),
    this.retryWait = const Duration(seconds: 1),
  })  : _isAvailable = isAvailable ?? InAppReview.instance.isAvailable,
        _request = request ?? InAppReview.instance.requestReview;

  static const lastAskedKey = 'way.review.lastAsked';

  /// Giornate al 100% in tutto, oggi compresa: la prima puo' essere un caso,
  /// alla terza l'app ha gia' dato qualcosa.
  static const int minFullDays = 3;

  /// Giorni chiusi nello storico: chi e' appena arrivato non ha un parere.
  static const int minHistoryDays = 7;

  /// iOS mostra la finestra al massimo 3 volte in 365 giorni.
  static const int daysBetweenAsks = 120;

  /// Quante volte si aspetta che lo schermo si liberi prima di rinunciare.
  static const int maxRetries = 12;

  final SharedPreferences _prefs;
  final Future<bool> Function() _isAvailable;
  final Future<void> Function() _request;

  /// Attesa iniziale: il cartellino della giornata resta in scena ~4 secondi.
  final Duration firstWait;
  final Duration retryWait;

  bool _pending = false;

  /// Vero se la giornata di oggi, appena arrivata al 100%, merita la
  /// richiesta.
  bool eligible(AppData data, {DateTime? now}) {
    final today = Dates.today();
    if ((data.dayPercentSabus(today) ?? 0) < 100) return false;
    final tk = Dates.key(today);
    final past = [
      for (final e in data.ledgerPct.entries)
        if (e.key.compareTo(tk) < 0) e.value,
    ];
    if (past.length < minHistoryDays) return false;
    if (past.where((p) => p >= 100).length + 1 < minFullDays) return false;
    final last = _prefs.getInt(lastAskedKey);
    if (last == null) return true;
    final since = (now ?? DateTime.now())
        .difference(DateTime.fromMillisecondsSinceEpoch(last));
    return since.inDays.abs() >= daysBetweenAsks;
  }

  /// Aspetta che la festa finisca e chiede la recensione. [idle] dice se lo
  /// schermo e' libero (nessun premio in scena, nessun foglio aperto), [valid]
  /// se la richiesta ha ancora senso. Se lo schermo non si libera non si
  /// segna nulla: ci riprova la prossima giornata piena.
  Future<void> afterFullDay({
    required bool Function() idle,
    required bool Function() valid,
  }) async {
    if (_pending) return;
    _pending = true;
    try {
      await Future<void>.delayed(firstWait);
      for (var i = 0; !idle(); i++) {
        // Schermata chiusa o spunta tolta: inutile continuare ad aspettare.
        if (i >= maxRetries || !valid()) return;
        await Future<void>.delayed(retryWait);
      }
      if (!valid() || !await _isAvailable()) return;
      await _prefs.setInt(
          lastAskedKey, DateTime.now().millisecondsSinceEpoch);
      await _request();
    } catch (e) {
      // La recensione non deve mai rompere l'app.
      debugPrint('WAY review: $e');
    } finally {
      _pending = false;
    }
  }
}
