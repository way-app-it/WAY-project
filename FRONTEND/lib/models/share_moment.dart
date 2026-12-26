import '../data/dates.dart';
import '../l10n/share_strings.dart';
import '../l10n/strings.dart';
import 'app_data.dart';
import 'goal_engine.dart';
import 'goals.dart';
import 'models.dart';
import 'sabus_scoring.dart';

enum ShareKind { day, streak, clean, level, goal, week }

/// Il disegno che accompagna il numero: ognuno mostra il dato vero.
sealed class ShareArt {
  const ShareArt();
}

/// Anello: [percent] totale, di cui [bonus] punti dal bonus.
class RingArt extends ShareArt {
  const RingArt(this.percent, {this.bonus = 0});
  final double percent;
  final double bonus;
}

/// Una casella per ogni volta di fila, fino al prossimo multiplo di 7.
class DotsArt extends ShareArt {
  const DotsArt(this.count);
  final int count;

  static const max = 42;
  int get filled => count.clamp(0, max);
  int get total => (((filled + 6) ~/ 7) * 7).clamp(7, max);
}

/// Una scala con un gradino per livello.
class StairsArt extends ShareArt {
  const StairsArt(this.level);
  final int level;
}

/// Sette barre, da lunedi'; null = giorno senza dato.
class BarsArt extends ShareArt {
  const BarsArt(this.values, this.labels);
  final List<double?> values;
  final List<String> labels;
}

/// Un risultato pronto da mettere in un'immagine.
///
/// Regola di privacy: i campi pubblici non contengono mai nomi di abitudini,
/// ambienti od obiettivi, ne' valori personali (peso, soldi). Quelli stanno
/// solo nei campi `private*`, che entrano nell'immagine se l'utente lo
/// chiede dalla schermata di condivisione.
class ShareMoment {
  const ShareMoment({
    required this.kind,
    required this.eyebrow,
    required this.title,
    required this.hero,
    required this.art,
    this.unit = '',
    this.stats = const [],
    this.privateTitle,
    this.privateStats = const [],
  });

  final ShareKind kind;
  final String eyebrow;
  final String title;
  final String hero;
  final String unit;
  final ShareArt art;
  final List<(String value, String label)> stats;

  final String? privateTitle;
  final List<(String value, String label)> privateStats;

  bool get hasPrivate => privateTitle != null;

  String titleFor({required bool showPrivate}) =>
      showPrivate ? privateTitle ?? title : title;

  List<(String, String)> statsFor({required bool showPrivate}) =>
      [if (showPrivate) ...privateStats, ...stats].take(3).toList();

  /// Testo che parte insieme all'immagine, con il link per scaricare l'app.
  String caption(S s, {required bool showPrivate}) {
    final value = unit.isEmpty ? hero : '$hero $unit';
    return '${s.shareCaption('${titleFor(showPrivate: showPrivate)}: $value')}'
        '\n${shareUrl(s)}';
  }

  static const site = 'way-app.it';
  static String shareUrl(S s) =>
      s.lang == AppLang.it ? 'https://$site/' : 'https://$site/en/';

  /// Sotto questa soglia una serie non e' ancora un risultato.
  static const minStreak = 3;

  static ShareMoment level(S s, Task t, int from) => ShareMoment(
        kind: ShareKind.level,
        eyebrow: _date(s, Dates.today()),
        title: s.shareLevelTitle,
        privateTitle: t.name,
        hero: 'LV${t.level}',
        unit: s.shareFrom('LV$from'),
        art: StairsArt(t.level),
      );
}

/// Il mese ha la maiuscola solo in inglese.
String _date(S s, DateTime d) {
  final m = s.months[d.month - 1];
  return '${d.day} ${s.lang == AppLang.en ? m : m.toLowerCase()}';
}

extension ShareMoments on AppData {
  /// La giornata di oggi, solo se chiusa al 100%.
  ShareMoment? shareDay(S s) {
    final today = Dates.today();
    final pct = dayPercentSabus(today);
    if (pct == null || pct < 100) return null;
    final list = tasksFor(today);
    final done = list.where((t) => percentOf(t, today) >= 100).length;
    final bonus = (pct - (dayBasePct(today) ?? pct)).round().clamp(0, pct);
    final streak = dayWinStreak();
    return ShareMoment(
      kind: ShareKind.day,
      eyebrow: '${s.daysLong[Dates.weekdayIndex(today)]} ${_date(s, today)}',
      title: s.shareDayTitle,
      hero: '$pct%',
      art: RingArt(pct.toDouble(), bonus: bonus.toDouble()),
      stats: [
        ('$done/${list.length}', s.shareHabits),
        if (bonus > 0) ('+$bonus%', s.shareBonus),
        if (streak >= 2) ('$streak', s.shareDaysInRow(streak)),
      ],
    );
  }

  /// La serie in corso di un'abitudine; null se e' troppo corta.
  ShareMoment? shareStreak(S s, Task t) {
    final n = derivedStreak(t);
    if (n < ShareMoment.minStreak) return null;
    final clean = t.kind == TaskKind.abstinence;
    // A nome nascosto niente "giorni puliti": direbbe gia' troppo.
    return ShareMoment(
      kind: clean ? ShareKind.clean : ShareKind.streak,
      eyebrow: _date(s, Dates.today()),
      title: clean ? s.shareCleanTitle : s.shareStreakTitle,
      privateTitle: t.name,
      hero: '$n',
      unit: clean
          ? s.shareDaysInRow(n)
          : (isWeekly(t) ? s.shareWeeksInRow(n) : s.shareTimesInRow(n)),
      art: DotsArt(n),
    );
  }

  /// Un obiettivo raggiunto o in corso; null finche' non c'e' progresso.
  ShareMoment? shareGoal(S s, Goal g) {
    if (g.status == GoalStatus.archived) return null;
    final done = !g.active;
    // Come nella pagina dell'obiettivo, ma 100 solo a traguardo raggiunto.
    final p = done ? 100 : (goalProgress(g) * 100).round().clamp(0, 99);
    if (p < 1) return null;
    final end = g.reachedOn == null || !done
        ? Dates.today()
        : Dates.parse(g.reachedOn!);
    // In ore e arrotondato: col cambio d'ora un giorno ne dura 23 o 25.
    final days = (Dates.dayOf(end)
                .difference(Dates.dayOf(g.createdOn))
                .inHours /
            24)
        .round();
    final sym = g.symbol(s.lang == AppLang.it);
    final now = done ? g.target : goalValue(g);
    final steps = g.reached.length;
    return ShareMoment(
      kind: ShareKind.goal,
      eyebrow: _date(s, end),
      title: done ? s.shareGoalReached : s.shareGoalOnWay,
      privateTitle: g.name,
      hero: '$p%',
      art: RingArt(p.toDouble()),
      stats: [
        if (days > 0) ('$days', s.shareDays(days)),
        if (steps > 0) ('$steps', s.shareSteps(steps)),
      ],
      privateStats: [
        (_num(now), '$sym ${s.shareFrom(_num(g.start))}'.trim()),
      ],
    );
  }

  /// L'ultima settimana chiusa; null se non c'e' nemmeno un giorno con dato.
  ShareMoment? shareWeek(S s) {
    final m = lastClosedMonday;
    final end = Dates.addDays(m, 6);
    final days = [
      for (var i = 0; i < 7; i++)
        dayPercentSabus(Dates.addDays(m, i))?.toDouble(),
    ];
    final seen = days.whereType<double>().toList();
    if (seen.isEmpty) return null;
    final avg = (seen.reduce((a, b) => a + b) / seen.length).round();
    if (avg < 1) return null;
    final full = seen.where((v) => v >= 100).length;
    final ups = weekLevelUps(m).length;
    return ShareMoment(
      kind: ShareKind.week,
      eyebrow: m.month == end.month
          ? '${m.day} - ${_date(s, end)}'
          : '${_date(s, m)} - ${_date(s, end)}',
      title: s.shareWeekTitle,
      hero: '$avg%',
      unit: s.shareAverage,
      art: BarsArt(days, s.dayShort),
      stats: [
        if (full > 0) ('$full/${seen.length}', s.shareFullDays),
        if (ups > 0) ('+$ups', s.shareLevels(ups)),
      ],
    );
  }
}

String _num(double v) {
  final r = (v * 100).round() / 100;
  return r == r.roundToDouble() ? r.toStringAsFixed(0) : '$r';
}
