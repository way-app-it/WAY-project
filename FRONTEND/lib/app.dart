import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fx/fx_controller.dart';
import 'fx/fx_overlays.dart';
import 'l10n/strings.dart';
import 'screens/shell.dart';
import 'services/analytics.dart';
import 'state/providers.dart';
import 'theme/way_theme.dart';

class WayApp extends ConsumerWidget {
  const WayApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(themeProvider);
    final lang = ref.watch(localeProvider);
    return L10nScope(
      strings: S(lang),
      child: MaterialApp(
        title: 'WAY',
        debugShowCheckedModeBanner: false,
        theme: WayTheme.build(palette),
        locale: Locale(lang.code),
        supportedLocales: const [Locale('it'), Locale('en'), Locale('es'), Locale('fr')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        navigatorObservers: [AnalyticsRouteObserver()],
        // La capsula degli avvisi sta sopra il Navigator: dentro la Home le
        // schermate aperte sopra (Account, wizard, dettagli) la coprivano.
        builder: (_, child) => NoticeLayer(child: child!),
        home: Shell(key: shellKey),
      ),
    );
  }
}

/// Disegna gli avvisi di [showToast] sopra qualunque schermata.
class NoticeLayer extends ConsumerWidget {
  const NoticeLayer({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fx = ref.watch(fxProvider);
    return Stack(children: [
      child,
      Positioned.fill(
        child: Material(
          type: MaterialType.transparency,
          child: AnimatedBuilder(
            animation: fx,
            builder: (_, __) =>
                Stack(children: [IslandBanner(notification: fx.notification)]),
          ),
        ),
      ),
    ]);
  }
}
