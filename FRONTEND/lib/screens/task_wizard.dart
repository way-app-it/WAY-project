import 'package:flutter/material.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/glyphs.dart';
import '../data/icon_keywords.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../widgets/domain_editor.dart';
import '../widgets/time_window_picker.dart';
import '../widgets/reward_curve.dart';
import '../l10n/strings.dart';
import 'wizard_scaffold.dart';

/// Creazione della task in quattro passi: riconoscimento, durata, criteri,
/// tipologia. Ogni passo ha una sola domanda.
enum _Stage { identity, kind, duration, criteria, placement }

class TaskWizard extends ConsumerStatefulWidget {
  const TaskWizard({super.key, this.first = false, this.triggerFor});

  /// Prima task, dall'onboarding: un consiglio a ogni passo e scelte di
  /// partenza che la rendono subito attiva (tutti i giorni, Core session).
  final bool first;

  /// Nome della codipendente per cui si sta creando il trigger (wizard aperto
  /// da dentro un altro wizard). Solo i tipi che fanno da trigger, e niente
  /// passo "Dove": segue la codipendente.
  final String? triggerFor;

  // Solo creazione: modifica, upgrade e riconfigurazione passano tutti da
  // TaskEditorScreen (editor unico).

  @override
  ConsumerState<TaskWizard> createState() => _TaskWizardState();
}

class _TaskWizardState extends ConsumerState<TaskWizard> {
  int _step = 0;

  final _name = TextEditingController();

  String _iconKey = 'check';
  // Finche' l'utente non tocca il picker, l'icona segue il nome digitato.
  bool _iconManual = false;

  void _autoIcon() {
    if (_iconManual) return;
    final s = suggestIcon(_name.text);
    if (s != null) _iconKey = s;
  }
  late final List<int> _days =
      widget.first ? [0, 1, 2, 3, 4, 5, 6] : [];
  final List<Criterion> _criteria = [];
  bool _newestFirst = true;
  TaskKind _kind = TaskKind.complete;
  RewardCurve _reward = RewardCurve.linear;
  final _targetCtrl = TextEditingController(text: '3');
  double get _target =>
      double.tryParse(_targetCtrl.text.replaceAll(',', '.')) ?? 1;
  int _start = defaultStartMin; // minuti dal mezzanotte
  int _end = defaultEndMin;
  DomainPeriod _period = DomainPeriod.daily;
  int _tau = 7;

  // Codipendenza (solo per Completa/Numero): timeframe dinamico legato a un
  // trigger invece di giorni+orario fissi.
  bool _codependent = false;
  String? _triggerId;
  int _windowMinutes = 120;
  int _windowEndMin = 0; // scadenza fissa della finestra, 0 = nessuna

  /// Durata dal trigger (0 = nessun limite): esclude la scadenza fissa.
  void _setWindow(int minutes) => setState(() {
        _windowMinutes = minutes;
        _windowEndMin = 0;
      });

  // Collocazione (ultimo passo): nucleo e/o ambienti, scelti subito.
  late bool _toCore = widget.first;
  final Set<String> _placeIds = {};

  /// I posti ammessi per una codipendente (null = tutti). Le scelte fatte
  /// prima di cambiare trigger restano, ma fuori da qui non valgono.
  ({bool core, Set<String> placeIds})? _spots(AppData data) =>
      _isCodep ? data.triggerSpots(_triggerId) : null;

  bool get _canCodep =>
      _kind == TaskKind.complete || _kind == TaskKind.measure;
  bool get _isCodep => _codependent && _canCodep;

  void _useTriggerDays(List<int> trigDays) {
    _days
      ..clear()
      ..addAll(trigDays);
  }

  /// Catena di trigger di [task] che non stanno ne' nel core, ne' in un
  /// ambiente (nemmeno con una loro variante), ne' in un pack.
  List<String> _unplacedTriggers(Task task) {
    final data = ref.read(appProvider);
    final out = <String>[];
    var id = task.triggerId;
    while (id != null && !out.contains(id)) {
      final t = data.taskById(id);
      if (t == null ||
          t.packId != null ||
          data.variantGroupOf(t).any((x) =>
              (x.id == id || !x.archived) &&
              (data.isCore(x.id) ||
                  data.places.any((p) => p.taskIds.contains(x.id))))) {
        break;
      }
      out.add(id);
      id = t.triggerId;
    }
    return out;
  }

  /// Crea al volo la task da cui dipende questa; al ritorno e' gia' scelta.
  Future<void> _createTrigger() async {
    final id = await Navigator.of(context).push<String>(
      MaterialPageRoute(
          builder: (_) => TaskWizard(triggerFor: _name.text.trim())),
    );
    if (id == null || !mounted) return;
    final trig = ref.read(appProvider).taskById(id);
    if (trig == null) return;
    setState(() {
      _codependent = true;
      _triggerId = id;
      _useTriggerDays(trig.days);
      if (_windowEndMin > 0) {
        _windowEndMin = clampDeadline(_windowEndMin, trig);
      }
    });
  }

  String _winLabel(int m) =>
      m < 60 ? context.s.winMinutes(m) : context.s.winHours(m ~/ 60);

  @override
  void dispose() {
    _name.dispose();
    _targetCtrl.dispose();
    super.dispose();
  }

  // Ordine: identita' -> tipo -> timeframe -> criteri. Il timeframe e' saltato
  // per l'astinenza (non e' mai ammessa, orario e giorno non contano).
  List<_Stage> get _stages => [
        _Stage.identity,
        _Stage.kind,
        if (_kind != TaskKind.abstinence) _Stage.duration,
        _Stage.criteria,
        if (widget.triggerFor == null) _Stage.placement,
      ];

  _Stage get _stage => _stages[_step.clamp(0, _stages.length - 1)];

  bool get _stepValid => switch (_stage) {
        _Stage.identity => _name.text.trim().isNotEmpty,
        _Stage.duration =>
          _isCodep ? (_triggerId != null && _days.isNotEmpty) : _days.isNotEmpty,
        _ => true,
      };

  void _next() {
    if (_step < _stages.length - 1) {
      setState(() => _step++);
      return;
    }
    final isAbst = _kind == TaskKind.abstinence;
    final codep = _isCodep && _triggerId != null;
    final task = Task(
      id: newId(),
      name: _name.text.trim(),
      iconKey: _iconKey,
      description: '',
      // Astinenza: ogni giorno. Codipendenza: vale ogni giorno, e' la finestra
      // del trigger a decidere quando (giorni+orario fissi irrilevanti).
      // Astinenza: ogni giorno. Codipendenza: i giorni scelti (sottoinsieme di
      // quelli del trigger); l'orario fisso e' irrilevante (decide la finestra).
      days: isAbst ? const [0, 1, 2, 3, 4, 5, 6] : (_days.toList()..sort()),
      criteria: List.of(_criteria),
      kind: _kind,
      reward: _reward,
      target: _target,
      startMin: (isAbst || codep) ? 0 : _start,
      endMin: (isAbst || codep) ? 23 * 60 : _end,
      period: (isAbst || codep) ? DomainPeriod.daily : _period,
      tau: _tau,
      triggerId: codep ? _triggerId : null,
      windowMinutes: _windowMinutes,
      windowEndMin: codep ? _windowEndMin : 0,
      level: 0,
    );
    final spots = _spots(ref.read(appProvider));
    final toCore = _toCore && (spots?.core ?? true);
    final placeIds = spots == null
        ? _placeIds
        : _placeIds.intersection(spots.placeIds);
    final notifier = ref.read(appProvider.notifier);
    notifier.addTask(task);
    // Un trigger fuori da ogni posto non comparirebbe mai in Home e questa task
    // non si sbloccherebbe: segue la codipendente (e cosi' il suo trigger).
    for (final id in _unplacedTriggers(task)) {
      if (toCore) notifier.addToCore(id);
      for (final pid in placeIds) {
        notifier.addTaskToPlace(pid, id);
      }
    }
    // Collocazione scelta nell'ultimo passo.
    if (toCore) notifier.addToCore(task.id);
    for (final pid in placeIds) {
      // Con dei posti ammessi il trigger (o una sua variante) e' gia' li'.
      notifier.addTaskToPlace(pid, task.id,
          alsoTrigger: spots == null ? task.triggerId : null);
    }
    Navigator.of(context).pop(task.id);
    showToast(context, context.s.taskCreated(task.name));
  }

  @override
  Widget build(BuildContext context) {
    final stages = _stages;
    final stage = stages[_step.clamp(0, stages.length - 1)];
    final titles = {
      _Stage.identity: context.s.wizStepRecognition,
      _Stage.kind: context.s.wizStepType,
      _Stage.duration: context.s.wizStepDuration,
      _Stage.criteria: context.s.wizStepCriteria,
      _Stage.placement: context.s.wizStepPlacement,
    };
    final subtitles = {
      _Stage.identity: context.s.wizSubRecognition,
      _Stage.kind: context.s.wizSubType,
      _Stage.duration: context.s.wizSubDuration,
      _Stage.criteria: context.s.wizSubCriteria,
      _Stage.placement: context.s.wizSubPlacement,
    };

    final tip = widget.first
        ? _firstTip(stage)
        : (widget.triggerFor != null && stage == _Stage.identity
            ? context.s.codepCreatingTrigger(widget.triggerFor!)
            : null);

    return WizardScaffold(
      stepIndex: _step,
      stepCount: stages.length,
      title: titles[stage]!,
      subtitle: subtitles[stage]!,
      nextLabel: _step == stages.length - 1
          ? context.s.createTask
          : context.s.continueLabel,
      onNext: _stepValid ? _next : null,
      onBack: _step > 0 ? () => setState(() => _step--) : null,
      body: tip != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExplainBox(tip),
                const SizedBox(height: 16),
                _body(stage),
              ],
            )
          : _body(stage),
    );
  }

  Widget _body(_Stage stage) => switch (stage) {
        _Stage.identity => _stepIdentity(),
        _Stage.kind => _stepKind(),
        _Stage.duration => _stepDuration(),
        _Stage.criteria => _stepCriteria(),
        _Stage.placement => _stepPlacement(),
      };

  String _firstTip(_Stage stage) => switch (stage) {
        _Stage.identity => context.s.firstTaskName,
        _Stage.kind => context.s.firstTaskKind,
        _Stage.duration => context.s.firstTaskDays,
        _Stage.criteria => context.s.firstTaskCriteria,
        _Stage.placement => context.s.firstTaskPlace,
      };

  Widget _stepPlacement() {
    final c = context.c;
    final data = ref.watch(appProvider);
    final spots = _spots(data);
    final places = [
      for (final p in data.places)
        if (spots == null || spots.placeIds.contains(p.id)) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (spots != null) ...[
          ExplainBox(context.s
              .codepPlacementHint(data.taskById(_triggerId!)?.name ?? '')),
          const SizedBox(height: 14),
        ],
        if (spots?.core ?? true)
          GestureDetector(
            onTap: () => setState(() => _toCore = !_toCore),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: _toCore ? c.accentTint : c.surface2,
                border: Border.all(color: _toCore ? c.accent : c.line),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.s.coreSession,
                            style: WayFonts.ui(
                                size: 13.5,
                                weight: FontWeight.w600,
                                color: c.ink)),
                        const SizedBox(height: 3),
                        Text(context.s.placeToCoreCaption,
                            style: WayFonts.ui(size: 11.5, color: c.inkSoft)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                      _toCore
                          ? Icons.check_circle
                          : Icons.radio_button_off,
                      size: 22,
                      color: _toCore ? c.accent : c.inkFaint),
                ],
              ),
            ),
          ),
        if (places.isNotEmpty) ...[
          if (spots?.core ?? true) const SizedBox(height: 18),
          SectionLabel(context.s.placeEnvironments),
          for (final p in places)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _KindOption(
                title: p.name,
                caption: p.useCore ? context.s.coreSession : '',
                selected: _placeIds.contains(p.id),
                onTap: () => setState(() {
                  _placeIds.contains(p.id)
                      ? _placeIds.remove(p.id)
                      : _placeIds.add(p.id);
                }),
              ),
            ),
        ],
        const SizedBox(height: 12),
        ExplainBox(context.s.placeNoneHint),
      ],
    );
  }

  Widget _stepIdentity() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledField(
          label: context.s.name,
          controller: _name,
          hint: context.s.nameHint,
          onChanged: (_) => setState(_autoIcon),
        ),
        const SizedBox(height: 15),
        Text(context.s.icon, style: WayFonts.label(color: context.c.inkFaint, size: 9.5)),
        const SizedBox(height: 7),
        IconPicker(
          icons: taskIcons,
          selected: _iconKey,
          onSelect: (key) => setState(() {
            _iconKey = key;
            _iconManual = true; // scelta manuale: stop all'auto-selezione
          }),
        ),
      ],
    );
  }

  Widget _fixedTimeframe() {
    return DomainEditor(
      days: _days,
      period: _period,
      startMin: _start,
      endMin: _end,
      allowAllDay: kindAllowsAllDay(_kind),
      onToggleDay: (i) => setState(() {
        _days.contains(i) ? _days.remove(i) : _days.add(i);
      }),
      onPeriod: (p) => setState(() => _period = p),
      onWindow: (s, e) => setState(() {
        _start = s;
        _end = e;
      }),
    );
  }

  Widget _stepDuration() {
    // Solo Completa/Numero possono essere codipendenti; le altre -> fisso.
    if (!_canCodep) return _fixedTimeframe();

    final triggers = ref
        .watch(appProvider)
        .tasks
        .where((t) =>
            (t.kind == TaskKind.complete || t.kind == TaskKind.measure))
        .toList();
    final c = context.c;

    Widget modeOption(bool codep) => _KindOption(
          title: codep ? context.s.tfCodep : context.s.tfFixed,
          caption: codep ? context.s.tfCodepSub : context.s.tfFixedSub,
          selected: _codependent == codep,
          onTap: (codep && triggers.isEmpty && widget.first)
              ? null
              : () => setState(() {
                    _codependent = codep;
                    if (codep && triggers.isNotEmpty) {
                      _triggerId ??= triggers.first.id;
                      final trig = triggers.firstWhere(
                          (t) => t.id == _triggerId,
                          orElse: () => triggers.first);
                      _useTriggerDays(trig.days);
                    }
                  }),
        );

    final trig = triggers.isEmpty
        ? null
        : triggers.firstWhere((t) => t.id == _triggerId,
            orElse: () => triggers.first);
    final trigName = trig?.name ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        modeOption(false),
        modeOption(true),
        const SizedBox(height: 14),
        if (!_codependent)
          _fixedTimeframe()
        else if (triggers.isEmpty) ...[
          ExplainBox(context.s.codepNoTriggersYet),
          const SizedBox(height: 12),
          DashedActionButton(
              label: context.s.codepCreateTrigger, onTap: _createTrigger),
        ] else ...[
          Text(context.s.codepTrigger,
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 4),
          Text(context.s.codepTriggerHint,
              style: WayFonts.ui(color: c.inkFaint, size: 11)),
          const SizedBox(height: 8),
          for (final t in triggers)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _KindOption(
                title: t.name,
                caption: t.kind == TaskKind.measure
                    ? context.s.kindMeasure
                    : context.s.kindComplete,
                selected: _triggerId == t.id,
                onTap: () => setState(() {
                  _triggerId = t.id;
                  _useTriggerDays(t.days);
                  if (_windowEndMin > 0) {
                    _windowEndMin = clampDeadline(_windowEndMin, t);
                  }
                }),
              ),
            ),
          DashedActionButton(
              label: context.s.codepCreateTrigger, onTap: _createTrigger),
          const SizedBox(height: 16),
          Text(context.s.codepWindow,
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 8),
          _KindOption(
            title: context.s.winNoLimit,
            caption: context.s.winNoLimitSub,
            selected: _windowMinutes <= 0 && _windowEndMin <= 0,
            onTap: () => _setWindow(0),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final m in const [5, 15, 30, 60, 120])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => _setWindow(m),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _windowMinutes == m
                              ? c.accentTint
                              : c.surface2,
                          border: Border.all(
                              color: _windowMinutes == m ? c.accent : c.line),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(_winLabel(m),
                            style: WayFonts.mono(
                                size: 10.5, color: c.inkSoft)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _KindOption(
            title: context.s.winFixedEnd,
            caption: context.s.winFixedEndSub,
            selected: _windowEndMin > 0,
            onTap: () => setState(() {
              _windowMinutes = 0;
              if (_windowEndMin <= 0) {
                _windowEndMin = clampDeadline(defaultDeadlineMin, trig);
              }
            }),
          ),
          if (_windowEndMin > 0) ...[
            const SizedBox(height: 6),
            DeadlineEditor(
              endMin: _windowEndMin,
              trigger: trig,
              onChanged: (v) => setState(() => _windowEndMin = v),
            ),
          ],
          const SizedBox(height: 6),
          const SizedBox(height: 16),
          Text(context.s.codepDaysLabel,
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 4),
          Text(context.s.codepDaysHint,
              style: WayFonts.ui(color: c.inkFaint, size: 11)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Builder(builder: (_) {
                      final allowed = trig?.days.contains(i) ?? false;
                      final on = allowed && _days.contains(i);
                      return GestureDetector(
                        onTap: allowed
                            ? () => setState(() {
                                  _days.contains(i)
                                      ? _days.remove(i)
                                      : _days.add(i);
                                })
                            : null,
                        child: Opacity(
                          opacity: allowed ? 1 : 0.35,
                          child: Container(
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: on ? c.accent : c.surface2,
                              border: Border.all(
                                  color: on ? c.accent : c.line),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Text(context.s.dayShort[i],
                                style: WayFonts.mono(
                                    size: 12,
                                    weight: FontWeight.w700,
                                    color: on ? c.onSolid : c.inkSoft)),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ExplainBox(context.s.codepDesc(
              trigName,
              _windowEndMin > 0
                  ? context.s.winUntil(hhmm(_windowEndMin))
                  : _windowMinutes <= 0
                      ? context.s.winUntilEod
                      : _winLabel(_windowMinutes))),
        ],
      ],
    );
  }

  Widget _stepCriteria() {
    final c = context.c;
    final count = _criteria.length;
    final ordered = _newestFirst ? _criteria.reversed.toList() : _criteria;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(context.s.criteriaCount(count),
                style: WayFonts.mono(size: 11, color: c.inkFaint)),
            const Spacer(),
            GestureDetector(
              onTap: () => setState(() => _newestFirst = !_newestFirst),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border.all(color: c.line),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _newestFirst ? context.s.newestFirst : context.s.oldestFirst,
                  style: WayFonts.mono(
                      size: 10, weight: FontWeight.w600, color: c.inkSoft),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        Container(
          decoration:
              BoxDecoration(border: Border(top: BorderSide(color: c.line))),
          child: Column(
            children: [
              for (final criterion in ordered)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.lineSoft)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 20,
                        child: Text('${_criteria.indexOf(criterion) + 1}',
                            style: WayFonts.mono(
                                size: 11,
                                weight: FontWeight.w600,
                                color: c.accent)),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _editCriterion(criterion),
                          child: Text(criterion.text,
                              style: WayFonts.ui(size: 13, color: c.ink)),
                        ),
                      ),
                      GestureDetector(
                        onTap: () =>
                            setState(() => _criteria.remove(criterion)),
                        child: Icon(Icons.close, size: 17, color: c.inkFaint),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 13),
        DashedActionButton(label: context.s.addCriterion, onTap: _addCriterion),
      ],
    );
  }

  Future<void> _addCriterion() async {
    final text = await showCriterionSheet(context);
    if (text == null) return;
    setState(() => _criteria.add(Criterion(id: newId(), text: text)));
  }

  Future<void> _editCriterion(Criterion criterion) async {
    final text = await showCriterionSheet(
      context,
      initial: criterion.text,
      onDelete: () => setState(() => _criteria.remove(criterion)),
    );
    if (text == null) return;
    setState(() {
      final index = _criteria.indexOf(criterion);
      if (index >= 0) _criteria[index] = criterion.copyWith(text: text);
    });
  }

  void _setKind(TaskKind kind) => setState(() {
        final w = windowOnKindChange(_kind, kind, _start, _end);
        _start = w.start;
        _end = w.end;
        _kind = kind;
      });

  Widget _stepKind() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _KindOption(
          title: context.s.kindComplete,
          caption: context.s.kindCompleteSub,
          selected: _kind == TaskKind.complete,
          onTap: () => _setKind(TaskKind.complete),
        ),
        _KindOption(
          title: context.s.kindMeasure,
          caption: context.s.kindMeasureSub,
          selected: _kind == TaskKind.measure,
          onTap: () => _setKind(TaskKind.measure),
        ),
        if (widget.triggerFor == null) ...[
          _KindOption(
            title: context.s.kindMaintain,
            caption: context.s.kindMaintainSub,
            selected: _kind == TaskKind.maintenance,
            onTap: () => _setKind(TaskKind.maintenance),
          ),
          _KindOption(
            title: context.s.kindAbstinence,
            caption: context.s.kindAbstinenceSub,
            selected: _kind == TaskKind.abstinence,
            onTap: () => _setKind(TaskKind.abstinence),
          ),
        ],
        const SizedBox(height: 12),
        ExplainBox(
          switch (_kind) {
            TaskKind.complete => context.s.kindCompleteDesc,
            TaskKind.measure => context.s.kindMeasureDesc,
            TaskKind.maintenance => context.s.kindMaintainDesc,
            TaskKind.abstinence => context.s.kindAbstinenceDesc,
          },
        ),
        if (_kind == TaskKind.measure) ...[
          const SizedBox(height: 18),
          Text(
            context.s.rewardSystem,
            style: WayFonts.label(color: context.c.inkFaint, size: 9.5),
          ),
          const SizedBox(height: 7),
          BigSwitch<RewardCurve>(
            options: [
              BigSwitchOption(
                value: RewardCurve.linear,
                title: context.s.rewardLinear,
                caption: context.s.rewardLinearSub,
              ),
              BigSwitchOption(
                value: RewardCurve.exponential,
                title: context.s.rewardExp,
                caption: context.s.rewardExpSub,
              ),
            ],
            selected: _reward,
            onChanged: (r) => setState(() => _reward = r),
          ),
          const SizedBox(height: 12),
          ExplainBox(
            _reward == RewardCurve.linear
                ? context.s.rewardLinearDesc
                : context.s.rewardExpDesc,
          ),
          const SizedBox(height: 12),
          RewardCurvePreview(
            curve: _reward,
            target: _target,
          ),
          const SizedBox(height: 18),
          LabeledField(
            label: context.s.dailyTarget,
            controller: _targetCtrl,
            hint: context.s.targetHint,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
        ],
        if (_kind == TaskKind.abstinence) ...[
          const SizedBox(height: 18),
          Text(context.s.criticalPhase,
              style: WayFonts.label(color: context.c.inkFaint, size: 9.5)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final p in [(3, context.s.phaseShort), (7, context.s.phaseMedium), (14, context.s.phaseLong)])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _tau = p.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _tau == p.$1
                              ? context.c.accentTint
                              : context.c.surface2,
                          border: Border.all(
                              color: _tau == p.$1 ? context.c.accent : context.c.line),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('${p.$2}\n${context.s.daysAbbr(p.$1)}',
                            textAlign: TextAlign.center,
                            style: WayFonts.mono(size: 10.5, color: context.c.inkSoft)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _KindOption extends StatelessWidget {
  const _KindOption({
    required this.title,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String caption;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? c.accentTint : c.surface2,
          border: Border.all(color: selected ? c.accent : c.line, width: selected ? 2 : 1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: WayFonts.ui(
                          size: 14, weight: FontWeight.w700,
                          color: selected ? c.accent : c.ink)),
                  Text(caption, style: WayFonts.mono(size: 10, color: c.inkFaint)),
                ],
              ),
            ),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 18, color: selected ? c.accent : c.inkFaint),
          ],
        ),
      ),
    );
  }
}
