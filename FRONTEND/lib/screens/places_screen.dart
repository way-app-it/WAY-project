import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/packs.dart';

import '../data/glyphs.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import 'place_wizard.dart';
import 'wizard_scaffold.dart';

/// Places: un solo ambiente per volta puo' stare nell'hub, e quello decide
/// il carico rispetto a cui vengono misurate le giornate.
class PlacesScreen extends ConsumerWidget {
  const PlacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final active = data.activePlace;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
            children: [
              _PlaceHub(data: data, active: active),
              if (active != null) ...[
                const SizedBox(height: 10),
                GhostButton(
                  label: context.s.emptyHub,
                  onPressed: () {
                    ref.read(appProvider.notifier).clearActivePlace();
                    showToast(
                      context,
                      context.s.noActiveEnv,
                    );
                  },
                ),
              ],
              const SizedBox(height: 20),
              SectionLabel(context.s.yourEnvironments),
              PrimaryButton(
                label: context.s.createEnv,
                icon: Icons.add_rounded,
                onPressed: () {
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    settings: const RouteSettings(name: 'place_wizard'),
                    builder: (_) => const PlaceWizard(),
                  ));
                },
              ),
              const SizedBox(height: 10),
              // La Core Session e' lo strato sempre acceso sotto ogni ambiente:
              // sta qui, compatta, in testa alla lista invece che come hub.
              const _CoreSessionCard(),
              const SizedBox(height: 8),
              if (data.places.isEmpty)
                EmptyStateBox(
                  icon: Icons.place_outlined,
                  title: context.s.noEnvironments,
                  body: context.s.envExplain,
                ),
              for (final place in data.places)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _DraggablePlaceCard(
                    place: place,
                    isActive: place.id == data.activePlaceId,
                    load: data.ownLoadOf(place),
                  ),
                ),
              if (packsEnabled) ...[
                const SizedBox(height: 24),
                const _PacksSection(),
              ],
              const SizedBox(height: 14),
              Text(
                context.s.hubNote,
                style: WayFonts.ui(size: 12.5, color: context.c.inkSoft),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlaceHub extends ConsumerWidget {
  const _PlaceHub({required this.data, required this.active});

  final AppData data;
  final Place? active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return DragTarget<Place>(
      onWillAcceptWithDetails: (details) => details.data.id != data.activePlaceId,
      onAcceptWithDetails: (details) {
        ref.read(appProvider.notifier).activatePlace(details.data.id);
        showToast(context, context.s.activeEnv(details.data.name));
      },
      builder: (context, candidate, rejected) {
        final hot = candidate.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 186,
          decoration: BoxDecoration(
            color: hot ? c.accentTint : c.surface2,
            borderRadius: BorderRadius.circular(24),
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            painter: _ContourPainter(color: c.accentSoft.withValues(alpha: 0.5)),
            foregroundPainter: _HubBorderPainter(
              color: hot ? c.accent : c.accentSoft,
              solid: hot,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: active == null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.s.hubEmpty,
                            style: WayFonts.display(size: 19, color: c.inkFaint),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            context.s.turnOnEnvBelow,
                            style: WayFonts.label(color: c.inkFaint, size: 9.5),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(placeGlyph(active!.glyphKey), size: 20, color: c.ink),
                              const SizedBox(width: 9),
                              Flexible(
                                child: Text(
                                  active!.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: WayFonts.display(size: 19, color: c.ink),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.s.tasksLoaded(data.loadOf(active!)),
                            style: WayFonts.ui(size: 12, color: c.inkSoft),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            context.s.activeEnvCaps,
                            style: WayFonts.label(color: c.inkFaint, size: 9.5),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ContourPainter extends CustomPainter {
  const _ContourPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final center = Offset(size.width / 2, size.height / 2);
    for (var i = 0; i < 5; i++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: (52 + i * 40) * 2,
          height: (30 + i * 24) * 2,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ContourPainter old) => old.color != color;
}

class _HubBorderPainter extends CustomPainter {
  const _HubBorderPainter({required this.color, required this.solid});

  final Color color;
  final bool solid;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = solid ? 1.6 : 1.3;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(24),
    );
    if (solid) {
      canvas.drawRRect(rrect, paint);
      return;
    }
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = distance + 6;
        canvas.drawPath(
          metric.extractPath(distance, math.min(next, metric.length)),
          paint,
        );
        distance = next + 5;
      }
    }
  }

  @override
  bool shouldRepaint(_HubBorderPainter old) =>
      old.color != color || old.solid != solid;
}

class _DraggablePlaceCard extends ConsumerWidget {
  const _DraggablePlaceCard({
    required this.place,
    required this.isActive,
    required this.load,
  });

  final Place place;
  final bool isActive;
  final int load;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.of(context).size.width - 36;
    final card = _PlaceCard(
      place: place,
      isActive: isActive,
      load: load,
      onToggle: (on) {
        final ctrl = ref.read(appProvider.notifier);
        if (on) {
          ctrl.activatePlace(place.id);
          showToast(context, context.s.activeEnv(place.name));
        } else {
          ctrl.clearActivePlace();
          showToast(context, context.s.noActiveEnv);
        }
      },
    );

    return LongPressDraggable<Place>(
      data: place,
      delay: const Duration(milliseconds: 300),
      hapticFeedbackOnStart: true,
      feedback: SizedBox(
        width: width,
        child: Material(
          color: Colors.transparent,
          child: Transform.rotate(
            angle: -0.024,
            child: _PlaceCard(
              place: place,
              isActive: isActive,
              load: load,
              elevated: true,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.25, child: card),
      child: GestureDetector(
        onTap: () => showPlaceDetailSheet(context, ref, place),
        child: card,
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({
    required this.place,
    required this.isActive,
    required this.load,
    this.elevated = false,
    this.onToggle,
  });

  final Place place;
  final bool isActive;
  final int load;
  final bool elevated;

  /// Leva acceso/spento. null nella copia trascinata sotto il dito.
  final ValueChanged<bool>? onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: isActive
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [c.accentTint, c.surface],
                stops: const [0, 0.7],
              )
            : null,
        color: isActive ? null : c.surface,
        border: Border.all(color: isActive || elevated ? c.accent : c.line),
        borderRadius: BorderRadius.circular(16),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: c.ink.withValues(alpha: 0.22),
                  blurRadius: 26,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(placeGlyph(place.glyphKey), size: 20, color: c.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        place.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WayFonts.ui(
                          size: 14,
                          weight: FontWeight.w600,
                          color: c.ink,
                          height: 1.2,
                        ),
                      ),
                    ),
                    if (isActive) ...[
                      const SizedBox(width: 7),
                      Pill(context.s.active, fg: c.accent, bg: c.accentTint),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  context.s.placeLoad(load, place.useCore),
                  style: WayFonts.mono(size: 10.5, color: c.inkFaint),
                ),
              ],
            ),
          ),
          Semantics(
            label: place.name,
            child: Switch(value: isActive, onChanged: onToggle ?? (_) {}),
          ),
        ],
      ),
    );
  }
}


/// Core Session in forma di riga, come un ambiente: nome, quante task e dove
/// valgono. Il tocco apre il gestore del nucleo.
class _CoreSessionCard extends ConsumerWidget {
  const _CoreSessionCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final hasTasks = data.tasks.isNotEmpty;
    final n = data.coreIds.where((id) => data.taskById(id) != null).length;
    void open() => hasTasks ? showCorePickerSheet(context, ref) : null;
    return Semantics(
      button: hasTasks,
      label: '${context.s.myCoreSession}, ${context.s.coreCardSub(n)}',
      excludeSemantics: true,
      onTap: hasTasks ? open : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: Opacity(
          opacity: hasTasks ? 1 : 0.6,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.line),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.accentTint,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(Icons.all_inclusive_rounded,
                    size: 20, color: c.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(context.s.myCoreSession,
                        style: WayFonts.ui(
                            size: 14,
                            weight: FontWeight.w600,
                            color: c.ink,
                            height: 1.2)),
                    const SizedBox(height: 4),
                    Text(
                      hasTasks
                          ? context.s.coreCardSub(n)
                          : context.s.coreLockedDesc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: WayFonts.mono(size: 10.5, color: c.inkFaint),
                    ),
                  ],
                ),
              ),
              Icon(hasTasks ? Icons.chevron_right_rounded : Icons.lock_outline,
                  size: 20, color: c.inkFaint),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Sezione "Pacchetti" nella schermata Places: i pack applicati (con toggle di
/// sospensione e rimozione) e quelli disponibili (anteprima + aggiungi). I pack
/// sono sistemi di task che girano SOPRA l'ambiente attivo, e piu' pack possono
/// convivere.
class _PacksSection extends ConsumerWidget {
  const _PacksSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final lang = ref.watch(localeProvider);
    final applied = data.appliedPackIds;
    final available = habitPacks.where((p) => !applied.contains(p.id)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(context.s.packsSection),
        const SizedBox(height: 8),
        if (applied.isEmpty && available.isEmpty)
          const SizedBox.shrink(),
        for (final id in applied)
          if (habitPackById(id) != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _AppliedPackCard(
                pack: habitPackById(id)!,
                count: data.tasksOfPack(id).length,
                paused: data.pausedPackIds.contains(id),
              ),
            ),
        for (final pack in available)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _AvailablePackCard(pack: pack, lang: lang),
          ),
      ],
    );
  }
}

class _AppliedPackCard extends ConsumerWidget {
  const _AppliedPackCard(
      {required this.pack, required this.count, required this.paused});

  final HabitPack pack;
  final int count;
  final bool paused;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final lang = ref.watch(localeProvider);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: paused ? c.surface : c.surface2,
        border: Border.all(color: paused ? c.line : c.accentSoft),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(placeGlyph(pack.iconKey), size: 20, color: c.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(pack.name(lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: WayFonts.ui(
                        size: 14, weight: FontWeight.w600, color: c.ink)),
                const SizedBox(height: 3),
                Text(
                  paused
                      ? context.s.packPaused
                      : context.s.packTaskCount(count),
                  style: WayFonts.mono(size: 10.5, color: c.inkFaint),
                ),
              ],
            ),
          ),
          Switch(
            value: !paused,
            onChanged: (_) =>
                ref.read(appProvider.notifier).togglePackPaused(pack.id),
          ),
          GestureDetector(
            onTap: () => _confirmRemove(context, ref, pack),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(Icons.delete_outline, size: 19, color: c.inkFaint),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmRemove(BuildContext context, WidgetRef ref, HabitPack pack) {
    final lang = ref.read(localeProvider);
    showAppSheet<void>(
      context,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.s.packRemoveTitle,
              style: WayFonts.display(size: 18, color: ctx.c.ink)),
          const SizedBox(height: 8),
          Text(context.s.packRemoveBody(pack.name(lang)),
              style: WayFonts.ui(size: 13, color: ctx.c.inkSoft)),
          const SizedBox(height: 16),
          PrimaryButton(
            label: context.s.packRemoveConfirm,
            color: ctx.c.hard,
            onPressed: () {
              ref.read(appProvider.notifier).removePack(pack.id);
              Navigator.of(ctx).pop();
              showToast(context, context.s.packRemoved(pack.name(lang)));
            },
          ),
          const SizedBox(height: 8),
          GhostButton(
            label: context.s.cancel,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }
}

class _AvailablePackCard extends ConsumerWidget {
  const _AvailablePackCard({required this.pack, required this.lang});

  final HabitPack pack;
  final AppLang lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return GestureDetector(
      onTap: () => showPackPreview(context, ref, pack),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.line),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(placeGlyph(pack.iconKey), size: 20, color: c.inkSoft),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(pack.name(lang),
                      style: WayFonts.ui(
                          size: 14, weight: FontWeight.w600, color: c.ink)),
                  const SizedBox(height: 3),
                  Text(context.s.packTaskCount(pack.seeds.length),
                      style: WayFonts.mono(size: 10.5, color: c.inkFaint)),
                ],
              ),
            ),
            Pill(context.s.packPreview, fg: c.accent, bg: c.accentTint),
          ],
        ),
      ),
    );
  }
}

/// Anteprima di un pack: cosa contiene e come le task si sinergizzano, prima di
/// aggiungerlo.
void showPackPreview(BuildContext context, WidgetRef ref, HabitPack pack) {
  final lang = ref.read(localeProvider);
  showAppSheet<void>(
    context,
    builder: (ctx) {
      final c = ctx.c;
      String kindLabel(TaskKind k) => switch (k) {
            TaskKind.complete => ctx.s.kindComplete,
            TaskKind.measure => ctx.s.kindMeasure,
            TaskKind.maintenance => ctx.s.kindMaintain,
            TaskKind.abstinence => ctx.s.kindAbstinence,
          };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(placeGlyph(pack.iconKey), size: 20, color: c.accent),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(pack.name(lang),
                  style: WayFonts.display(size: 18, color: c.ink)),
            ),
          ]),
          const SizedBox(height: 12),
          ExplainBox(pack.description(lang)),
          const SizedBox(height: 16),
          Text(ctx.s.packContains,
              style: WayFonts.label(color: c.inkFaint, size: 9.5)),
          const SizedBox(height: 8),
          for (final seed in pack.seeds)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(taskIcon(seed.iconKey), size: 18, color: c.inkSoft),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(
                            child: Text(seed.name(lang),
                                style: WayFonts.ui(
                                    size: 13.5,
                                    weight: FontWeight.w700,
                                    color: c.ink)),
                          ),
                          const SizedBox(width: 7),
                          Pill(kindLabel(seed.kind),
                              fg: c.inkSoft, bg: c.surface2),
                        ]),
                        const SizedBox(height: 2),
                        Text(seed.role(lang),
                            style: WayFonts.mono(size: 10, color: c.inkFaint)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          PrimaryButton(
            label: ctx.s.packAdd,
            icon: Icons.add_rounded,
            onPressed: () {
              ref.read(appProvider.notifier).applyPack(pack);
              Navigator.of(ctx).pop();
              showToast(context, context.s.packAdded(pack.name(lang)));
            },
          ),
        ],
      );
    },
  );
}
