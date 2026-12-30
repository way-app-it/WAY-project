import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../theme/way_theme.dart';
import 'common.dart';

const contactEmail = 'info@way-app.it';

/// Riga "Scrivici" in Account: apre l'app di posta con l'indirizzo gia'
/// scritto. Senza un'app di posta copia l'indirizzo; il tasto a destra lo
/// copia sempre.
class ContactCard extends StatelessWidget {
  const ContactCard({super.key});

  Future<void> _write(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: contactEmail,
      query: 'subject=${Uri.encodeComponent(context.s.contactSubject)}',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } catch (_) {}
    if (!opened && context.mounted) await _copy(context);
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: contactEmail));
    if (context.mounted) {
      showToast(context, context.s.contactCopied, contactEmail);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    return Material(
      color: c.surface2,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: c.line),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(children: [
        Expanded(
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: () => _write(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(children: [
                  Icon(Icons.mail_outline, size: 20, color: c.accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.contactTitle,
                            style: WayFonts.ui(
                                size: 14,
                                weight: FontWeight.w600,
                                color: c.ink)),
                        const SizedBox(height: 2),
                        Text(s.contactSub,
                            style:
                                WayFonts.ui(size: 11.5, color: c.inkFaint)),
                        const SizedBox(height: 4),
                        Text(contactEmail,
                            style: WayFonts.ui(size: 12.5, color: c.accent)),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: () => _copy(context),
          tooltip: s.contactCopy,
          icon: Icon(Icons.copy_outlined, size: 18, color: c.inkFaint),
        ),
        const SizedBox(width: 4),
      ]),
    );
  }
}
