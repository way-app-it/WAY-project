import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../models/share_moment.dart';
import 'fx_controller.dart';
import 'haptics.dart';

/// I livelli di feedback, in scala con quello che l'utente ha ottenuto.
/// Chi chiama passa solo il fatto avvenuto: la regia decide quanto festeggiare.
class Reward {
  const Reward._();

  /// Livello 1 · soglia minima superata.
  static void threshold(S s, FxController fx, Task task) {
    WayHaptics.light();
    fx.notify(
      FxNotification(
        title: s.rewardGoal(task.name),
        sub: s.rewardGoalSub,
        iconKey: task.iconKey,
      ),
      hold: const Duration(milliseconds: 1700),
    );
  }

  /// Livello 2 · task completata. Il premio nasce dove hai toccato.
  static void taskDone(S s, FxController fx, Task task, Offset? origin) {
    WayHaptics.success();
    if (origin != null) {
      fx.burst(FxBurst(origin: origin, count: 12, power: 300, spread: 2.0));
    }
    fx.notify(
      FxNotification(
        title: task.name,
        sub: s.rewardTaskDone(task.level),
        iconKey: task.iconKey,
      ),
      hold: const Duration(milliseconds: 1800),
    );
  }

  /// Fra la task e la giornata · media superata. Un cartellino piccolo e
  /// pochi coriandoli: la festa grande resta quella del 100%.
  static void averageBeaten(FxController fx, FxCard card, Offset? origin) {
    WayHaptics.success();
    if (origin != null) {
      fx.burst(FxBurst(origin: origin, count: 14, power: 320, spread: 2.2));
    }
    fx.showCard(card, hold: const Duration(milliseconds: 2000));
  }

  /// Livello 3 · target del giorno. L'unico momento che prende il centro.
  static void dayDone(
    S s,
    FxController fx, {
    required Offset? origin,
    required int percent,
    required int done,
    required int total,
    required int streak,
    required String placeName,
    ShareMoment? share,
  }) {
    WayHaptics.celebrate();
    fx.notify(
      FxNotification(
        title: s.rewardDayDone,
        sub: s.rewardAllClosed,
        hype: true,
      ),
      hold: const Duration(milliseconds: 2600),
    );
    final from = origin ?? const Offset(200, 260);
    fx.burst(FxBurst(origin: from, count: 30, power: 430, spread: 2.4));
    Future.delayed(const Duration(milliseconds: 300), () {
      fx.burst(FxBurst(origin: from, count: 16, power: 360, spread: 2.6));
      fx.showCard(
        FxCard(
          kind: FxCardKind.day,
          eyebrow: s.rewardTodayTarget,
          title: s.rewardDayDone,
          bigValue: '$percent',
          bigSuffix: '%',
          stats: [
            s.rewardDoneOf(done, total),
            if (streak >= 2) s.rewardStreak(streak) else placeName,
          ],
          share: share,
        ),
        hold: const Duration(milliseconds: 2200),
      );
    });
  }

  /// Passaggio di livello: i coriandoli scendono dalla capsula, perche'
  /// e' da li' che arriva la notizia.
  static void levelUp(
    S s,
    FxController fx,
    Task task,
    int fromLevel,
    Offset islandOrigin,
  ) {
    WayHaptics.celebrate();
    fx.notify(
      FxNotification(
        title: s.rewardLevelUp(task.name, task.level),
        sub: s.rewardLevelUnlocked,
        iconKey: task.iconKey,
        hype: true,
      ),
      hold: const Duration(milliseconds: 3000),
    );
    Future.delayed(const Duration(milliseconds: 200), () {
      fx.burst(FxBurst(
        origin: islandOrigin,
        count: 26,
        power: 210,
        spread: 2.9,
        angle: math.pi / 2,
        gravity: 0.5,
        life: 1.5,
      ));
    });
    Future.delayed(const Duration(milliseconds: 320), () {
      fx.showCard(
        FxCard(
          kind: FxCardKind.level,
          eyebrow: s.rewardLevelPassage,
          title: task.name,
          fromLevel: 'LV$fromLevel',
          toLevel: 'LV${task.level}',
          stats: [s.rewardAsksMore],
          share: ShareMoment.level(s, task, fromLevel),
        ),
        hold: const Duration(milliseconds: 2500),
      );
    });
  }
}
