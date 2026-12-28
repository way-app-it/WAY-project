import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/glyphs.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import 'wizard_scaffold.dart';

/// Creazione o modifica di un ambiente: riconoscimento e carico.
class PlaceWizard extends ConsumerStatefulWidget {
  const PlaceWizard({super.key, this.existing});

  final Place? existing;

  /// In modalita' guidata le due schermate parlano la lingua del tutorial:
  /// la spiegazione sta addosso alla domanda, non in pagine separate.

  @override
  ConsumerState<PlaceWizard> createState() => _PlaceWizardState();
}

class _PlaceWizardState extends ConsumerState<PlaceWizard> {
  int _step = 0;
  late final TextEditingController _name;
  late String _glyphKey;
  late bool _useCore;
  late List<String> _taskIds;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _name = TextEditingController(text: p?.name ?? '');
    _glyphKey = p?.glyphKey ?? 'pin';
    _useCore = p?.useCore ?? true;
    _taskIds = List.of(p?.taskIds ?? const <String>[]);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() {
    if (_step == 0) {
      setState(() => _step = 1);
      return;
    }
    final controller = ref.read(appProvider.notifier);
    final existing = widget.existing;
    if (existing == null) {
      final place = Place(
        id: newId(),
        name: _name.text.trim(),
        glyphKey: _glyphKey,
        description: '',
        useCore: _useCore,
        taskIds: _taskIds,
      );
      controller.addPlace(place);
      Navigator.of(context).pop();
      showToast(context, context.s.envCreated(place.name));
    } else {
      controller.updatePlace(
        existing.copyWith(
          name: _name.text.trim(),
          glyphKey: _glyphKey,
          useCore: _useCore,
          taskIds: _taskIds,
        ),
      );
      Navigator.of(context).pop();
      showToast(context, context.s.envUpdated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return WizardScaffold(
      stepIndex: _step,
      stepCount: 2,
      title: (_step == 0 ? context.s.wizStepRecognition : context.s.pwStepLoad),
      subtitle: (_step == 0
              ? context.s.pwSub2Recog
              : context.s.pwSub2Load),
      nextLabel: _step == 0 ? context.s.continueLabel : (editing ? context.s.save : context.s.createEnvironment),
      onNext: _step == 0 && _name.text.trim().isEmpty ? null : _next,
      onBack: _step > 0 ? () => setState(() => _step = 0) : null,
      body: _step == 0 ? _stepIdentity() : _stepLoad(),
    );
  }

  Widget _stepIdentity() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledField(
          label: context.s.envName,
          controller: _name,
          hint: context.s.envNameHint,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 15),
        Text(context.s.signLabel, style: WayFonts.label(color: context.c.inkFaint, size: 9.5)),
        const SizedBox(height: 7),
        IconPicker(
          icons: placeGlyphs,
          selected: _glyphKey,
          onSelect: (key) => setState(() => _glyphKey = key),
        ),
      ],
    );
  }

  Widget _stepLoad() {
    final c = context.c;
    final data = ref.watch(appProvider);
    // Le task del core sono gia' presenti ovunque: niente switch, non le
    // mostriamo (sarebbe ridondante). Fuori anche le task dei pack, gestite
    // dalla sezione Pacchetti.
    final selectable = data.tasks
        .where((t) => t.packId == null && !data.isCore(t.id))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(context.s.tasksInEnv),
        if (selectable.isEmpty)
          Text(
            context.s.noTasksCreated,
            style: WayFonts.ui(size: 12.5, color: c.inkFaint),
          )
        else
          for (final task in selectable)
            PickRow(
              task: task,
              selected: _taskIds.contains(task.id),
              onTap: () {
                if (_taskIds.contains(task.id)) {
                  // Rimozione: se e' il trigger di una codipendente gia'
                  // inclusa, blocca (altrimenti la dipendente non si sblocca).
                  final neededBy = data.tasks.any((x) =>
                      x.triggerId == task.id && _taskIds.contains(x.id));
                  if (neededBy) {
                    showToast(context, context.s.triggerNeededByDependent);
                    return;
                  }
                  setState(() => _taskIds.remove(task.id));
                } else {
                  // Inserimento di una codipendente: trascina anche il trigger.
                  final trig = task.triggerId;
                  final pullTrigger = trig != null &&
                      !_taskIds.contains(trig) &&
                      data.variantsIn(_taskIds, trig).isEmpty &&
                      !data.isCore(trig);
                  // Una sola variante per ambiente: questa prende il posto di
                  // quella gia' scelta.
                  final old = data.variantsIn(_taskIds, task.id);
                  setState(() {
                    _taskIds.removeWhere((id) => old.any((o) => o.id == id));
                    _taskIds.add(task.id);
                    if (pullTrigger) _taskIds.add(trig);
                  });
                  if (old.isNotEmpty) {
                    showToast(
                        context,
                        context.s.variantReplaced(task.name, task.shownLevel,
                            old.first.name, old.first.shownLevel));
                  }
                  if (pullTrigger) {
                    showToast(
                        context,
                        context.s
                            .triggerAutoAdded(data.taskById(trig)?.name ?? ''));
                  }
                }
              },
            ),
      ],
    );
  }
}

