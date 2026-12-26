import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:way/screens/wizard_scaffold.dart';

import '../fx/fx_controller.dart';
import '../l10n/strings.dart';
import '../fx/reward.dart';
import '../data/dates.dart';
import '../data/glyphs.dart';
import '../data/icon_keywords.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../state/providers.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/domain_editor.dart';

/// Editor unico e compatto di una task (una sola schermata), riusato per
/// modifica / upgrade / riconfigurazione. In modifica e riconfigurazione nome e
/// icona stanno in cima e si cambiano sempre; i requisiti e il tipo solo
/// finche' la task e' modificabile o al level up. Dopo, giorni e orari restano
/// modificabili ma valgono dal giorno dopo.
///
/// Il level up si concentra sui requisiti: niente nome e icona (si cambiano
/// quando vuoi dalla modifica), il target in primo piano (e' l'upgrade piu'
/// frequente), e in fondo la possibilita' di aggiungere una task compagna
/// all'ambiente. Tutto precompilato: se non tocchi nulla resta com'e'.
class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({super.key, required this.taskId, required this.mode});

  final String taskId;
  final TaskEditMode mode; // edit | upgrade | reconfig

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  late final TextEditingController _name;
  late String _iconKey;
  late final List<TextEditingController> _reqs;
  late final TextEditingController _target;
  late final Set<int> _days;
  late DomainPeriod _period;
  late int _start;
  late int _end;
  late TaskKind _kind;
  late RewardCurve _reward;
  late int _tau;
  late bool _codependent;
  String? _triggerId;
  late int _windowMinutes;
  bool _downgrade = false;
  bool _advanced = false;
  bool _init = false;

  /// Target prima del level up (per mostrare "da 5 a 6").
  double _fromTarget = 1;

  /// Task compagna da aggiungere all'ambiente col level up (solo upgrade).
  bool _companion = false;
  final TextEditingController _compName = TextEditingController();
  final TextEditingController _compTarget = TextEditingController(text: '1');
  TaskKind _compKind = TaskKind.complete;

  bool get _isUpgrade => widget.mode == TaskEditMode.upgrade;

  /// Suggerimento dei segnali per questo upgrade (solo in modalita' upgrade):
  /// l'editor parte gia' precompilato, l'utente conferma o cambia.
  UpgradeHint? _hint;

  static const _presetWindows = [30, 60, 120, 240, 0]; // 0 = libera (fino a sera)

  Task? get _task {
    for (final t in ref.read(appProvider).tasks) {
      if (t.id == widget.taskId) return t;
    }
    return null;
  }

  void _initFrom(Task t) {
    _name = TextEditingController(text: t.name);
    _iconKey = t.iconKey;
    _reqs = [for (final c in t.criteria) TextEditingController(text: c.text)];
    if (_reqs.isEmpty) _reqs.add(TextEditingController());
    _target = TextEditingController(
        text: t.target % 1 == 0 ? t.target.toStringAsFixed(0) : '${t.target}');
    // Una modifica gia' in attesa: si riparte da quella, non da oggi.
    final next = t.nextSchedule;
    _days = {...next?.days ?? t.days};
    _period = t.period;
    _start = next?.startMin ?? t.startMin;
    _end = next?.endMin ?? t.endMin;
    _kind = t.kind;
    _reward = t.reward;
    _tau = t.tau;
    _codependent = t.triggerId != null;
    _triggerId = t.triggerId;
    _windowMinutes = next?.windowMinutes ?? t.windowMinutes;
    _fromTarget = t.target;
    if (widget.mode == TaskEditMode.upgrade) _applyHint(t);
    _init = true;
  }

  void _applyHint(Task t) {
    final data = ref.read(appProvider);
    _hint = data.upgradeHint(t);
    // Superi il target di molto e con regolarita': il nuovo target parte
    // da quanto fai davvero, non da un +1.
    _suggestedTarget = data.suggestedTarget(t);
    if (_suggestedTarget != null) {
      final v = _suggestedTarget!;
      _target.text = v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
      return;
    }
    switch (_hint) {
      case UpgradeHint.raiseTarget:
        // +20%, almeno +1 sui target interi.
        final raised = t.target % 1 == 0
            ? (t.target * 1.2).round().clamp(t.target.toInt() + 1, 1 << 30)
                .toDouble()
            : double.parse((t.target * 1.2).toStringAsFixed(1));
        _target.text = raised % 1 == 0
            ? raised.toStringAsFixed(0)
            : raised.toStringAsFixed(1);
      case UpgradeHint.narrowWindow:
        // Prossima finestra piu' stretta tra i preset (libera -> 4 ore).
        if (_windowMinutes <= 0) {
          _windowMinutes = 240;
        } else {
          final smaller = [for (final w in _presetWindows) if (w > 0 && w < _windowMinutes) w];
          if (smaller.isNotEmpty) _windowMinutes = smaller.last;
        }
      case UpgradeHint.harderCriteria:
        _reqs.add(TextEditingController()); // campo pronto per il nuovo requisito
      case null:
        break;
    }
  }

  String? _hintText(BuildContext context) => switch (_hint) {
        UpgradeHint.raiseTarget => context.s.hintRaiseTarget,
        UpgradeHint.narrowWindow => context.s.hintNarrowWindow,
        UpgradeHint.harderCriteria => context.s.hintHarderCriteria,
        null => null,
      };

  @override
  void dispose() {
    if (_init) {
      for (final c in _reqs) {
        c.dispose();
      }
      _target.dispose();
      _name.dispose();
    }
    _compName.dispose();
    _compTarget.dispose();
    super.dispose();
  }

  List<String> get _reqTexts =>
      _reqs.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();

  /// Target proposto dal valore reale (null = regola standard).
  double? _suggestedTarget;

  double? get _targetVal => double.tryParse(_target.text.replaceAll(',', '.'));

  bool get _canCodep =>
      _kind == TaskKind.complete || _kind == TaskKind.measure;
  bool get _isAbst => _kind == TaskKind.abstinence;
  bool get _isCodep =>
      _canCodep && _codependent;

  /// In modifica semplice, fuori dalla finestra di edit (o per le task di un
  /// pack) requisiti e tipo restano fermi: si cambiano nome, icona e, da
  /// domani, giorni e orari ([Task.canReschedule]).
  bool _locked(Task t) =>
      widget.mode == TaskEditMode.edit && !(t.editable && !t.isPackTask);

  String _label(BuildContext context) => switch (widget.mode) {
        TaskEditMode.upgrade => context.s.editorLevelUp,
        TaskEditMode.reconfig => context.s.editorReconfig,
        _ => context.s.editorEdit,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final t = _task;
    if (t == null) {
      return const Scaffold(body: SafeArea(child: SizedBox.shrink()));
    }
    if (!_init) _initFrom(t);

    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_label(context),
                          style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                      const SizedBox(height: 2),
                      Text(t.name,
                          style: WayFonts.display(size: 21, color: c.ink)),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: Text(context.s.close,
                      style: WayFonts.ui(
                          size: 12,
                          weight: FontWeight.w700,
                          color: c.inkFaint)),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                children: [
                  if (widget.mode == TaskEditMode.reconfig) ...[
                    Text(context.s.reviewCleansRust,
                        style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
                    const SizedBox(height: 14),
                  ],
                  // ---- NOME E ICONA (sempre modificabili, ma non nel level
                  // up: li cambi quando vuoi dalla modifica) ----
                  if (!_isUpgrade) ...[
                    LabeledField(
                        label: context.s.name,
                        controller: _name,
                        hint: context.s.nameHint),
                    if (_locked(t)) ...[
                      const SizedBox(height: 18),
                      ..._lockedConditions(c, t),
                      const SizedBox(height: 18),
                      Text(context.s.icon,
                          style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                      const SizedBox(height: 8),
                    ] else
                      const SizedBox(height: 12),
                    IconPicker(
                      icons: taskIcons,
                      selected: _iconKey,
                      onSelect: (k) => setState(() => _iconKey = k),
                    ),
                    const SizedBox(height: 18),
                  ],
                  if (!_locked(t)) ...[
                  if (_hintText(context) != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.easyTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(children: [
                        Icon(Icons.trending_up, size: 16, color: c.easy),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_hintText(context)!,
                              style: WayFonts.ui(size: 12.5, color: c.ink)),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 14),
                  ],
                  // ---- TARGET (in primo piano nel level up) ----
                  if (_isUpgrade) ...[
                    _targetCard(c),
                    const SizedBox(height: 18),
                  ],
                  // ---- REQUISITI ----
                  Text(context.s.requirementsCaps,
                      style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _reqs.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Expanded(
                          child: LabeledField(
                            label: context.s.requirementN(i + 1),
                            controller: _reqs[i],
                            hint: context.s.conditionHint,
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => setState(() {
                            if (_reqs.length > 1) _reqs.removeAt(i);
                          }),
                          child: Icon(Icons.close, size: 18, color: c.inkFaint),
                        ),
                      ]),
                    ),
                  GestureDetector(
                    onTap: () =>
                        setState(() => _reqs.add(TextEditingController())),
                    child: Text(context.s.addRequirement,
                        style: WayFonts.ui(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: c.accent)),
                  ),

                  // ---- TIMEFRAME ----
                  if (!_isAbst) ...[
                    const SizedBox(height: 18),
                    Text(context.s.whenCaps,
                        style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                    const SizedBox(height: 8),
                    if (_canCodep) _modeToggle(c),
                    const SizedBox(height: 10),
                    if (_isCodep) _codepEditor(c, t) else _fixedEditor(),
                  ],

                  // ---- ALTRE OPZIONI ----
                  // Nel level up il tipo non si cambia da qui: l'unico cambio
                  // sensato (spunta -> number) sta gia' nella card del target
                  // in alto. Gli altri cambi di tipo passano dalla modifica.
                  if (!_isUpgrade) ...[
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () => setState(() => _advanced = !_advanced),
                    child: Row(children: [
                      Icon(_advanced ? Icons.expand_less : Icons.expand_more,
                          size: 18, color: c.inkFaint),
                      const SizedBox(width: 4),
                      Text(context.s.moreOptions,
                          style: WayFonts.ui(
                              size: 12.5,
                              weight: FontWeight.w700,
                              color: c.inkFaint)),
                    ]),
                  ),
                  if (_advanced) ...[
                    const SizedBox(height: 12),
                    Text(context.s.typeCaps,
                        style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                    const SizedBox(height: 8),
                    _kindChips(c),
                    if (_kind == TaskKind.measure && !_isUpgrade) ...[
                      const SizedBox(height: 14),
                      LabeledField(
                        label: context.s.dailyTarget,
                        controller: _target,
                        hint: context.s.targetExample,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                      ),
                    ],
                  ],
                  ],

                  // ---- TASK COMPAGNA (solo level up) ----
                  if (_isUpgrade) ...[
                    const SizedBox(height: 18),
                    _companionSection(c, t),
                  ],

                  // ---- EXTRA DI CONTESTO ----
                  if (widget.mode == TaskEditMode.reconfig && t.level > 0) ...[
                    const SizedBox(height: 14),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.s.levelDown,
                          style: WayFonts.ui(size: 13.5, color: c.ink)),
                      value: _downgrade,
                      onChanged: (v) => setState(() => _downgrade = v),
                    ),
                    if (_downgrade)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        child: Text(
                          t.levelHistory.isEmpty
                              ? context.s.levelDownNoHistory
                              : context.s.levelDownRestoreNote,
                          style: WayFonts.mono(size: 10.5, color: c.inkFaint),
                        ),
                      ),
                  ],
                  ],
                ],
              ),
            ),

            // ---- BARRA SALVA ----
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.lineSoft)),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PrimaryButton(
                  label: _saveLabel(context),
                  onPressed: _locked(t) && t.canReschedule && _days.isEmpty
                      ? null
                      : _save,
                ),
                if (widget.mode == TaskEditMode.upgrade) ...[
                  const SizedBox(height: 10),
                  GhostButton(
                    label: context.s.consolidate,
                    onPressed: () {
                      ref.read(appProvider.notifier).consolidateTask(t);
                      Navigator.of(context).maybePop();
                    },
                  ),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }

  String _saveLabel(BuildContext context) => switch (widget.mode) {
        TaskEditMode.upgrade => context.s.levelUpAction,
        TaskEditMode.reconfig =>
          _downgrade ? context.s.levelDownAction : context.s.confirm,
        _ => context.s.save,
      };

  /// Fuori dalle 12 ore: giorni e orari (da domani) prima della griglia delle
  /// icone, cosi' si trovano senza scorrere; il resto e' fermo.
  List<Widget> _lockedConditions(WayColors c, Task t) => [
        if (t.canReschedule) ...[
          Text(context.s.whenCaps,
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 6),
          Text(context.s.scheduleFromTomorrow,
              style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
          const SizedBox(height: 14),
          if (t.isCodependent)
            _codepEditor(c, t, onlyWhen: true)
          else
            _fixedEditor(onlyWhen: true),
          if (_days.isEmpty) ...[
            const SizedBox(height: 10),
            Text(context.s.pickOneDay,
                style: WayFonts.ui(size: 12.5, color: c.hard)),
          ],
        ] else
          Text(context.s.conditionsLocked,
              style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
        if (t.period == DomainPeriod.weekly) ...[
          const SizedBox(height: 12),
          GhostButton(
            label: context.s.convertToDaily,
            onPressed: () {
              ref.read(appProvider.notifier).convertToDaily(t);
              showToast(context, context.s.convertToDaily);
            },
          ),
        ],
      ];

  // ---- Sotto-editor ------------------------------------------------------

  Widget _modeToggle(dynamic c) {
    Widget opt(String label, bool sel, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? c.accentTint : c.surface2,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: sel ? c.accent : c.line),
              ),
              child: Text(label,
                  style: WayFonts.ui(
                      size: 12.5,
                      weight: FontWeight.w700,
                      color: sel ? c.accent : c.inkSoft)),
            ),
          ),
        );
    return Row(children: [
      opt(context.s.timingFixed, !_codependent, () => setState(() => _codependent = false)),
      opt(context.s.timingLinked, _codependent,
          () => setState(() => _codependent = true)),
    ]);
  }

  /// [onlyWhen]: solo giorni e orari, la frequenza resta ferma.
  Widget _fixedEditor({bool onlyWhen = false}) => DomainEditor(
        days: _days.toList()..sort(),
        period: _period,
        startMin: _start,
        endMin: _end,
        allowAllDay: kindAllowsAllDay(_kind),
        onToggleDay: (i) => setState(
            () => _days.contains(i) ? _days.remove(i) : _days.add(i)),
        onPeriod: onlyWhen ? null : (p) => setState(() => _period = p),
        onWindow: (s, e) => setState(() {
          _start = s;
          _end = e;
        }),
      );

  /// [onlyWhen]: solo durata e giorni, la task a cui e' collegata resta quella.
  Widget _codepEditor(dynamic c, Task self, {bool onlyWhen = false}) {
    final data = ref.watch(appProvider);
    final triggers = data.tasks
        .where((t) =>
            t.id != self.id &&
            t.triggerId != self.id &&
            (t.kind == TaskKind.complete || t.kind == TaskKind.measure))
        .toList();
    final Task? trig = onlyWhen
        ? data.taskById(self.triggerId!)
        : triggers.isEmpty
            ? null
            : triggers.firstWhere((t) => t.id == _triggerId,
                orElse: () => triggers.first);
    if (trig != null && _triggerId != trig.id) _triggerId = trig.id;
    if (triggers.isEmpty && !onlyWhen) {
      return ExplainBox(context.s.codepNoTriggers);
    }

    Widget pill(String label, bool sel, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(right: 6, bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: sel ? c.accentTint : c.surface2,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: sel ? c.accent : c.line),
            ),
            child: Text(label,
                style: WayFonts.ui(
                    size: 12,
                    weight: FontWeight.w700,
                    color: sel ? c.accent : c.inkSoft)),
          ),
        );

    final trigConfig = onlyWhen
        ? trig?.configOn(Dates.addDays(Dates.today(), 1))
        : trig;
    final allowed = trigConfig?.days ?? const [0, 1, 2, 3, 4, 5, 6];
    final dayNames = context.s.dayShort;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!onlyWhen) ...[
          Text(context.s.codepTrigger,
              style: WayFonts.label(color: c.inkFaint, size: 9)),
          const SizedBox(height: 6),
          Wrap(
            children: [
              for (final tr in triggers)
                pill(tr.name, _triggerId == tr.id, () {
                  setState(() {
                    _triggerId = tr.id;
                    _days.removeWhere((d) => !tr.days.contains(d));
                    if (_days.isEmpty) _days.addAll(tr.days);
                  });
                }),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Text(context.s.codepWindow,
            style: WayFonts.label(color: c.inkFaint, size: 9)),
        const SizedBox(height: 6),
        Wrap(children: [
          for (final w in _presetWindows)
            pill(w == 0 ? context.s.windowFree : (w < 60 ? '${w}m' : '${w ~/ 60}h'),
                _windowMinutes == w, () => setState(() => _windowMinutes = w)),
        ]),
        const SizedBox(height: 10),
        Text(context.s.codepDaysLabel, style: WayFonts.label(color: c.inkFaint, size: 9)),
        const SizedBox(height: 6),
        Row(children: [
          for (var i = 0; i < 7; i++)
            if (allowed.contains(i))
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() =>
                      _days.contains(i) ? _days.remove(i) : _days.add(i)),
                  child: Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _days.contains(i) ? c.accentTint : c.surface2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: _days.contains(i) ? c.accent : c.line),
                    ),
                    child: Text(dayNames[i],
                        style: WayFonts.ui(
                            size: 11,
                            weight: FontWeight.w700,
                            color: _days.contains(i) ? c.accent : c.inkFaint)),
                  ),
                ),
              )
            else
              const Expanded(child: SizedBox.shrink()),
        ]),
      ],
    );
  }

  /// Target del level up: "da 5 a [ - 6 + ]". Per le task a spunta, un
  /// tocco le trasforma in number (il target compare qui).
  Widget _targetCard(dynamic c) {
    final measure = _kind == TaskKind.measure;
    if (!measure) {
      if (_kind != TaskKind.complete) return const SizedBox.shrink();
      return GestureDetector(
        onTap: () => setState(() {
          _kind = TaskKind.measure;
          final v = _targetVal ?? 1;
          if (v < 2) _target.text = '2';
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: c.surface2,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.line),
          ),
          child: Row(children: [
            Icon(Icons.straighten, size: 16, color: c.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(context.s.upgradeToNumber,
                  style: WayFonts.ui(
                      size: 12.5, weight: FontWeight.w700, color: c.ink)),
            ),
            Icon(Icons.add, size: 16, color: c.inkFaint),
          ]),
        ),
      );
    }
    final v = _targetVal ?? _fromTarget;
    final step = v % 1 == 0 ? 1.0 : 0.5;
    void setV(double x) => setState(() {
          final n = x < step ? step : x;
          _target.text =
              n % 1 == 0 ? n.toStringAsFixed(0) : n.toStringAsFixed(1);
        });
    final changed = v != _fromTarget;
    final box = Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: changed ? c.accentTint : c.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: changed ? c.accent : c.line),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.s.targetCaps,
                  style: WayFonts.label(color: c.inkFaint, size: 9.5)),
              const SizedBox(height: 4),
              Text(
                changed
                    ? context.s.targetFromTo(fmtNum(_fromTarget), fmtNum(v))
                    : context.s.targetNow(fmtNum(_fromTarget)),
                style: WayFonts.ui(
                    size: 13.5,
                    weight: FontWeight.w700,
                    color: changed ? c.accent : c.ink),
              ),
            ],
          ),
        ),
        StepperControl(
          value: v,
          onMinus: () => setV(v - step),
          onPlus: () => setV(v + step),
        ),
      ]),
    );
    // Era a spunta e l'hai appena trasformata in number: si puo' tornare
    // indietro da qui, senza cercare il tipo in fondo.
    final converted = _task?.kind == TaskKind.complete;
    if (_suggestedTarget == null && !converted) return box;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      box,
      if (_suggestedTarget != null) ...[
        const SizedBox(height: 6),
        Text(context.s.suggestedTargetNote(fmtNum(_suggestedTarget!)),
            style: WayFonts.mono(size: 10, color: c.easy)),
      ],
      if (converted) ...[
        const SizedBox(height: 8),
        GestureDetector(
          onTap: () => setState(() => _kind = TaskKind.complete),
          child: Text(context.s.keepAsCheck,
              style: WayFonts.ui(
                  size: 12, weight: FontWeight.w700, color: c.inkFaint)),
        ),
      ],
    ]);
  }

  /// Aggiunta di una task compagna all'ambiente (o al Core) col level up.
  Widget _companionSection(dynamic c, Task t) {
    final data = ref.watch(appProvider);
    final inCore = data.isCore(t.id);
    final caps = inCore ? context.s.companionCapsCore : context.s.companionCaps;
    if (!_companion) {
      return GestureDetector(
        onTap: () => setState(() => _companion = true),
        child: Text(
            inCore ? context.s.companionAddCore : context.s.companionAdd,
            style: WayFonts.ui(
                size: 12.5, weight: FontWeight.w700, color: c.accent)),
      );
    }
    Widget chip(String label, TaskKind k) {
      final sel = _compKind == k;
      return GestureDetector(
        onTap: () => setState(() => _compKind = k),
        child: Container(
          margin: const EdgeInsets.only(right: 6),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: sel ? c.accentTint : c.surface2,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? c.accent : c.line),
          ),
          child: Text(label,
              style: WayFonts.ui(
                  size: 12,
                  weight: FontWeight.w700,
                  color: sel ? c.accent : c.inkSoft)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(caps,
                  style: WayFonts.label(color: c.inkFaint, size: 9.5)),
            ),
            GestureDetector(
              onTap: () => setState(() => _companion = false),
              child: Icon(Icons.close, size: 18, color: c.inkFaint),
            ),
          ]),
          const SizedBox(height: 10),
          LabeledField(
            label: context.s.name,
            controller: _compName,
            hint: context.s.companionNameHint,
          ),
          const SizedBox(height: 10),
          Row(children: [
            chip(context.s.kindComplete, TaskKind.complete),
            chip(context.s.kindMeasure, TaskKind.measure),
          ]),
          if (_compKind == TaskKind.measure) ...[
            const SizedBox(height: 10),
            LabeledField(
              label: context.s.dailyTarget,
              controller: _compTarget,
              hint: context.s.targetExample,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
          ],
          const SizedBox(height: 10),
          Text(context.s.companionNote(t.name, inCore),
              style: WayFonts.ui(size: 11.5, color: c.inkSoft)),
        ],
      ),
    );
  }

  /// La task compagna da creare, o null se non richiesta / senza nome.
  /// Eredita giorni e orario della principale (ma non la codipendenza).
  Task? _buildCompanion(Task main) {
    if (!_companion) return null;
    final name = _compName.text.trim();
    if (name.isEmpty) return null;
    final target = _compKind == TaskKind.measure
        ? (double.tryParse(_compTarget.text.replaceAll(',', '.')) ?? 1)
        : 1.0;
    final window =
        windowOnKindChange(main.kind, _compKind, main.startMin, main.endMin);
    return Task(
      id: newId(),
      name: name,
      // L'icona si indovina dal nome: si cambia poi dalla modifica, come per
      // ogni task (il level up non e' il posto per nome e icona).
      iconKey: guessIcon(name),
      description: '',
      days: main.days.isEmpty ? const [0, 1, 2, 3, 4, 5, 6] : main.days,
      criteria: const [],
      kind: _compKind,
      reward: RewardCurve.linear,
      target: target <= 0 ? 1 : target,
      startMin: main.isCodependent ? defaultStartMin : window.start,
      endMin: main.isCodependent ? defaultEndMin : window.end,
      period: main.period,
      level: 0,
    );
  }

  Widget _kindChips(dynamic c) {
    Widget chip(String label, TaskKind k) {
      final sel = _kind == k;
      return GestureDetector(
        onTap: () => setState(() {
          final w = windowOnKindChange(_kind, k, _start, _end);
          _start = w.start;
          _end = w.end;
          _kind = k;
          if (!_canCodep) _codependent = false; // mant/astinenza non codip.
        }),
        child: Container(
          margin: const EdgeInsets.only(right: 6, bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: sel ? c.accentTint : c.surface2,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? c.accent : c.line),
          ),
          child: Text(label,
              style: WayFonts.ui(
                  size: 12,
                  weight: FontWeight.w700,
                  color: sel ? c.accent : c.inkSoft)),
        ),
      );
    }

    return Wrap(children: [
      chip(context.s.kindComplete, TaskKind.complete),
      chip(context.s.kindMeasure, TaskKind.measure),
      chip(context.s.kindMaintain, TaskKind.maintenance),
      chip(context.s.kindAbstinence, TaskKind.abstinence),
    ]);
  }

  // ---- Salvataggio -------------------------------------------------------

  void _save() {
    final t = _task;
    if (t == null) return;
    final notifier = ref.read(appProvider.notifier);
    final name = _name.text.trim().isEmpty ? t.name : _name.text.trim();
    // Nome e icona vanno applicati alla versione aggiornata della task
    // (dopo upgrade/riconfigurazione), mai a una copia vecchia.
    void rename() {
      final cur = _task;
      if (cur != null && (name != cur.name || _iconKey != cur.iconKey)) {
        notifier.renameTask(cur, name: name, iconKey: _iconKey);
      }
    }

    if (_locked(t)) {
      if (t.canReschedule) {
        final before = t.nextSchedule;
        notifier.rescheduleTask(
          t,
          days: _days.toList(),
          startMin: _start,
          endMin: _end,
          windowMinutes: _windowMinutes,
        );
        final next = _task?.nextSchedule;
        if (next != null && !identical(next, before)) {
          showToast(context, context.s.scheduleSaved);
        }
      }
      rename();
      Navigator.of(context).maybePop();
      return;
    }
    final codep = _isCodep && _triggerId != null;
    final reqs = _reqTexts;
    final days = _isAbst
        ? const [0, 1, 2, 3, 4, 5, 6]
        : (_days.toList()..sort());
    final target = _kind == TaskKind.measure ? _targetVal : null;
    final trig = codep ? _triggerId : null;

    switch (widget.mode) {
      case TaskEditMode.upgrade:
        final from = t.level;
        notifier.applyUpgrade(
          t,
          companion: _buildCompanion(t),
          requirements: reqs,
          kind: _kind,
          target: target,
          reward: _reward,
          tau: _tau,
          days: days,
          startMin: _start,
          endMin: _end,
          period: _period,
          triggerId: trig,
          windowMinutes: _windowMinutes,
        );
        final updated = ref
            .read(appProvider)
            .tasks
            .firstWhere((x) => x.id == t.id, orElse: () => t);
        final size = MediaQuery.of(context).size;
        Reward.levelUp(context.s, ref.read(fxProvider), updated, from,
            Offset(size.width / 2, size.height / 2));
        break;
      case TaskEditMode.reconfig:
        if (_downgrade) {
          notifier.levelDown(t);
        } else {
          notifier.applyReconfig(
            t,
            requirements: reqs,
            kind: _kind,
            target: target,
            reward: _reward,
            tau: _tau,
            days: days,
            startMin: _start,
            endMin: _end,
            period: _period,
            triggerId: trig,
            windowMinutes: _windowMinutes,
          );
        }
        break;
      case TaskEditMode.edit:
      case TaskEditMode.create:
        notifier.applyTaskEdit(
          t,
          name: name,
          iconKey: _iconKey,
          requirements: reqs,
          kind: _kind,
          target: target,
          reward: _reward,
          tau: _tau,
          days: days,
          startMin: _start,
          endMin: _end,
          period: _period,
          triggerId: trig,
          windowMinutes: _windowMinutes,
        );
        break;
    }
    if (!_isUpgrade) rename();
    Navigator.of(context).maybePop();
  }
}
