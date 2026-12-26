import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/share_strings.dart';
import '../l10n/strings.dart';
import '../models/share_moment.dart';
import '../services/analytics.dart';
import '../services/share_origin.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/share_card.dart';

/// Apre l'anteprima dell'immagine da condividere.
void openShare(BuildContext context, ShareMoment moment) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'share'),
        fullscreenDialog: true,
        builder: (_) => ShareScreen(moment: moment)));

/// Icona "condividi" per intestazioni e card.
class ShareIconButton extends StatelessWidget {
  const ShareIconButton({super.key, required this.moment, this.color});
  final ShareMoment moment;
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: context.s.shareAction,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: () => openShare(context, moment),
        icon: Icon(Icons.ios_share_rounded,
            size: 21, color: color ?? context.c.inkSoft),
      );
}

/// Pastiglia "Condividi", per stare accanto alle altre della card di Oggi.
class SharePill extends StatelessWidget {
  const SharePill({super.key, required this.moment});
  final ShareMoment moment;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.accent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => openShare(context, moment),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(11, 8, 14, 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.ios_share_rounded, size: 14, color: c.accentInk),
            const SizedBox(width: 6),
            Text(context.s.shareAction,
                style: WayFonts.ui(
                    size: 12, weight: FontWeight.w700, color: c.accentInk)),
          ]),
        ),
      ),
    );
  }
}

/// Anteprima, stile, e invio col foglio di condivisione del telefono.
/// L'immagine nasce qui e non passa da nessun server.
class ShareScreen extends ConsumerStatefulWidget {
  const ShareScreen({super.key, required this.moment});
  final ShareMoment moment;

  @override
  ConsumerState<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends ConsumerState<ShareScreen> {
  static const _styleKey = 'way.share.style';

  final _shot = GlobalKey();
  late ShareStyle _style;
  ImageProvider? _photo;

  /// Sempre spento all'apertura: il nome esce solo per scelta esplicita.
  bool _showPrivate = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _style = ref.read(prefsProvider).getString(_styleKey) == 'neon'
        ? ShareStyle.neon
        : ShareStyle.scene;
  }

  void _pickStyle(ShareStyle v) {
    if (v == ShareStyle.photo) {
      _pickPhoto();
      return;
    }
    ref.read(prefsProvider).setString(_styleKey, v.name);
    setState(() => _style = v);
  }

  Future<void> _pickPhoto() async {
    if (_busy) return;
    setState(() => _busy = true);
    final failed = context.s.sharePhotoFailed;
    try {
      final res = await FilePicker.platform.pickFiles(
          type: FileType.image, allowCompression: false, compressionQuality: 0);
      final path = res?.files.single.path;
      if (path == null || !mounted) return;
      // Le foto del telefono sono enormi: basta la risoluzione dell'uscita.
      final img = ResizeImage(FileImage(File(path)),
          width: 1440, policy: ResizeImagePolicy.fit);
      var ok = true;
      await precacheImage(img, context, onError: (_, __) => ok = false);
      if (!mounted) return;
      if (!ok) {
        _say(failed);
        return;
      }
      setState(() {
        _photo = img;
        _style = ShareStyle.photo;
      });
    } catch (_) {
      if (mounted) _say(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// La capsula degli avvisi vive nella Shell, sotto questa pagina: qui non
  /// si vedrebbe.
  void _say(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _share(Rect origin) async {
    if (_busy) return;
    setState(() => _busy = true);
    final s = context.s;
    final m = widget.moment;
    try {
      final box =
          _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await box.toImage(pixelRatio: 3);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/way_${m.kind.name}.png');
      await f.writeAsBytes(png!.buffer.asUint8List());
      final r = await Share.shareXFiles([XFile(f.path, mimeType: 'image/png')],
          text: m.caption(s, showPrivate: _showPrivate),
          sharePositionOrigin: origin);
      if (r.status != ShareResultStatus.dismissed) {
        Analytics.track(
            'result shared', {'kind': m.kind.name, 'style': _style.name});
      }
    } catch (_) {
      if (mounted) _say(s.shareFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final m = widget.moment;
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: c.ink),
              ),
            ),
            Expanded(
              child: FittedBox(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  // Il ritaglio tondo e' solo dell'anteprima: l'immagine
                  // esce rettangolare.
                  child: RepaintBoundary(
                    key: _shot,
                    child: ShareCard(
                      moment: m,
                      style: _style,
                      photo: _photo,
                      showPrivate: _showPrivate,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Segmented<ShareStyle>(
              values: ShareStyle.values,
              labels: [s.shareStyleScene, s.shareStyleNeon, s.shareStylePhoto],
              selected: _style,
              onChanged: _pickStyle,
            ),
            if (m.hasPrivate)
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                value: _showPrivate,
                onChanged: (v) => setState(() => _showPrivate = v),
                title: Text(
                    m.privateStats.isEmpty ? s.shareShowName : s.shareShowGoal,
                    style: WayFonts.ui(
                        size: 14.5, weight: FontWeight.w700, color: c.ink)),
                subtitle: Text(
                    _showPrivate ? s.shareNameShown : s.shareNameHidden,
                    style: WayFonts.ui(size: 12.5, color: c.inkFaint)),
              )
            else
              const SizedBox(height: 14),
            Builder(
              builder: (btn) => PrimaryButton(
                label: s.shareAction,
                icon: Icons.ios_share_rounded,
                onPressed: _busy ? null : () => _share(shareOrigin(btn)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
