import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/models.dart';
import 'package:way/screens/tasks_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/no_goal_mark.dart';
import 'package:way/widgets/task_strip.dart';

// Sezione Task: triangolino sulle task che non servono a nessun obiettivo.

Task _task(String id, {String? name, String? variantOf, bool archived = false}) =>
    Task(
      id: id,
      name: name ?? 'Task $id',
      iconKey: 'gym',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [Criterion(id: 'c1', text: 'tutto')],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      startMin: 0,
      endMin: dayEndMin,
      createdOn: Dates.addDays(Dates.today(), -30),
      variantOf: variantOf,
      archived: archived,
      windowMinutes: 0,
    );

Goal _goal(String id, List<String> tasks,
        {GoalStatus status = GoalStatus.active, String? name}) =>
    Goal(
      id: id,
      name: name ?? 'Obiettivo $id',
      unit: GoalUnit.reps,
      start: 1,
      target: 10,
      createdOn: Dates.addDays(Dates.today(), -10),
      taskIds: tasks,
      status: status,
    );

AppData _data(List<Goal> goals, {List<Task>? tasks}) =>
    buildEmptyData().copyWith(
      onboarding: OnboardingState.finished,
      tasks: tasks ?? [_task('a'), _task('b')],
      goals: goals,
    );

List<String> _marked(AppData d) => [
      for (final t in d.tasks)
        if (d.taskWithoutGoal(t)) t.id
    ];

Future<ProviderContainer> _pump(WidgetTester tester, AppData data) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider
        .overrideWithValue(Bootstrap(mode: PrototypeMode.zero, data: data)),
  ]);
  addTearDown(c.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: L10nScope(
      strings: const S(AppLang.it),
      child: MaterialApp(
        theme: WayTheme.build(),
        home: const Scaffold(body: TasksScreen()),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  test('senza obiettivi aperti nessuna task e\' segnalata', () {
    expect(_marked(_data(const [])), isEmpty);
    expect(
        _marked(_data([
          _goal('g', const ['a'], status: GoalStatus.archived),
          _goal('h', const ['a'], status: GoalStatus.reached),
        ])),
        isEmpty);
  });

  test('segnala solo le task scollegate dagli obiettivi aperti', () {
    expect(_marked(_data([_goal('g', const ['a'])])), ['b']);
    // Un obiettivo chiuso non copre la sua task.
    expect(
        _marked(_data([
          _goal('g', const ['a']),
          _goal('h', const ['b'], status: GoalStatus.reached),
        ])),
        ['b']);
    // Arrivato ma ancora da archiviare o estendere: conta.
    expect(
        _marked(
            _data([_goal('g', const ['a'], status: GoalStatus.completed)])),
        ['b']);
  });

  test('le varianti contano insieme, le archiviate mai', () {
    final d = _data([
      _goal('g', const ['a'])
    ], tasks: [
      _task('a'),
      _task('a2', variantOf: 'a'),
      _task('b', archived: true),
    ]);
    expect(_marked(d), isEmpty);
  });

  testWidgets('dal triangolino si collega la task e il segnale sparisce',
      (tester) async {
    const long = 'Un obiettivo dal nome molto lungo che non sta in una riga';
    final c = await _pump(
        tester,
        _data([
          _goal('g', const ['a'], name: long)
        ], tasks: [
          _task('a'),
          _task('b', name: 'Una task dal nome molto lungo che viene tagliato'),
        ]));
    expect(find.byType(NoGoalMark), findsOneWidget);
    // La card segnalata resta alta come le altre.
    final strips = find.byType(TaskStrip);
    expect(tester.getSize(strips.at(0)).height,
        tester.getSize(strips.at(1)).height);

    await tester.tap(find.byType(NoGoalMark));
    await tester.pumpAndSettle();
    expect(find.text('Non contribuisce a nessun obiettivo'), findsOneWidget);

    await tester.tap(find.text('Collega a «$long»'));
    await tester.pumpAndSettle();
    expect(c.read(appProvider).goalById('g')!.taskIds, ['a', 'b']);
    expect(find.byType(NoGoalMark), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5)); // toast e backup automatico
  });
}
