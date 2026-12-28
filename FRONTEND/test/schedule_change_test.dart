import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/services/notifications.dart';
import 'package:way/state/providers.dart';

const _all = [0, 1, 2, 3, 4, 5, 6];

DateTime _day(int offset) => Dates.addDays(Dates.today(), offset);
String _key(int offset) => Dates.key(_day(offset));
List<int> _without(DateTime d) =>
    [for (final i in _all) if (i != Dates.weekdayIndex(d)) i];

/// Task fuori dalle 12 ore di modifica.
Task _task({
  String id = 'Leggere',
  List<int> days = _all,
}) =>
    Task(
      id: id,
      name: id,
      iconKey: 'book',
      description: '',
      days: days,
      criteria: const [Criterion(id: 'c', text: 'Senza telefono')],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      startMin: 8 * 60,
      endMin: 22 * 60,
      createdOn: _day(-40),
      streakSince: _day(-40),
      editableUntil: DateTime.now().subtract(const Duration(hours: 1)),
    );

DatedSchedule _sched(int day, List<int> days, {int start = 480, int end = 1320}) =>
    DatedSchedule(
        day: _key(day),
        days: days,
        startMin: start,
        endMin: end,
        windowMinutes: 120);

AppData _data(List<Task> tasks) => buildEmptyData().copyWith(
      tasks: tasks,
      coreIds: [for (final t in tasks) t.id],
      onboarding: OnboardingState.finished,
    );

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('modifica in attesa', () {
    test('oggi non cambia, da domani si', () async {
      // Togliere oggi dai giorni non toglie la task dalla giornata in corso.
      final c = await _container(_data([
        _task().copyWith(
            nextSchedule:
                _sched(1, _without(Dates.today()), start: 600, end: 720))
      ]));
      final d = c.read(appProvider);
      final t = d.tasks.single;
      expect(t.startMin, 480);
      expect(d.scheduledOn(t, _day(0)), isTrue);
      expect(d.tasksFor(Dates.today()), hasLength(1));
      expect(t.configOn(_day(1)).startMin, 600);
      expect(t.configOn(_day(7)).activeOn(_day(7)), isFalse);
      expect(t.configOn(_day(-7)).activeOn(_day(-7)), isTrue);
    });

    test('si salva e si rilegge', () {
      final t = _task().copyWith(
          nextSchedule: _sched(1, const [0, 2], start: 605),
          scheduleHistory: [_sched(-3, const [4])]);
      final r = Task.fromJson(
          jsonDecode(jsonEncode(t.toJson())) as Map<String, dynamic>);
      expect(r.nextSchedule!.startMin, 605);
      expect(r.nextSchedule!.days, [0, 2]);
      expect(r.scheduleHistory.single.day, _key(-3));
    });

    test('i promemoria di domani usano il nuovo orario', () {
      final d = _data([
        _task().copyWith(nextSchedule: _sched(1, _all, start: 600, end: 720))
      ]);
      final starts = NotificationService()
          .reminders(d)
          .where((r) => r.when.isAfter(_day(1)))
          .where((r) => r.taskId == null)
          .map((r) => r.when.hour * 60 + r.when.minute)
          .toSet();
      expect(starts, {600});
    });
  });

  group('entrata in vigore', () {
    test('al primo avvio dopo la data, lo storico tiene i giorni di allora',
        () async {
      // Fino a 3 giorni fa tutti i giorni; poi senza il giorno di 5 giorni fa.
      final c = await _container(_data([
        _task().copyWith(
            nextSchedule: _sched(-3, _without(_day(-5)), start: 600, end: 720))
      ]));
      final d = c.read(appProvider);
      final t = d.tasks.single;
      expect(t.nextSchedule, isNull);
      expect(t.startMin, 600);
      expect(d.scheduledOn(t, _day(-5)), isTrue);
      expect(d.scheduledOn(t, _day(2)), isFalse);
      expect(t.configOn(_day(-4)).startMin, 480);
      expect(t.configOn(_day(-3)).startMin, 600);
    });

    test('piu\' cambi e un level up in mezzo restano ognuno al suo posto', () {
      // -20: 480 -> 500. -15: level up a 540. -10: 540 -> 600.
      final old = _task().copyWith(startMin: 500);
      final t = _task().copyWith(
        level: 1,
        startMin: 600,
        levelHistory: [old.levelSnapshot(until: _day(-15))],
        scheduleHistory: [
          _sched(-20, _all, start: 480),
          _sched(-10, _all, start: 540),
        ],
      );
      int at(int offset) => t.configOn(_day(offset)).startMin;
      expect([at(-21), at(-20), at(-16), at(-15), at(-11), at(-10), at(0)],
          [480, 500, 500, 540, 540, 600, 600]);
    });

    test('il level up prende il posto della modifica in attesa', () async {
      final c = await _container(
          _data([_task().copyWith(nextSchedule: _sched(1, _all, start: 600))]));
      c.read(appProvider.notifier).applyUpgrade(
          c.read(appProvider).tasks.single,
          requirements: const [],
          days: _all,
          startMin: 700,
          endMin: 800,
          period: DomainPeriod.daily);
      final t = c.read(appProvider).tasks.single;
      expect(t.nextSchedule, isNull);
      expect(t.configOn(_day(1)).startMin, 700);
    });

    test('il level down scarta i cambi del livello perso', () async {
      final t = _task().copyWith(
        level: 1,
        startMin: 600,
        nextSchedule: _sched(1, _all, start: 610),
        levelHistory: [_task().levelSnapshot(until: _day(-15))],
        scheduleHistory: [
          _sched(-20, _all, start: 470),
          _sched(-10, _all, start: 540),
        ],
      );
      final c = await _container(_data([t]));
      c.read(appProvider.notifier).levelDown(c.read(appProvider).tasks.single);
      final r = c.read(appProvider).tasks.single;
      expect(r.nextSchedule, isNull);
      expect(r.startMin, 480);
      expect(r.scheduleHistory.map((s) => s.startMin), [470]);
    });
  });
}
