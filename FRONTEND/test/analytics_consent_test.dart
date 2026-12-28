import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/theme/way_theme.dart';
import 'package:way/widgets/analytics_consent.dart';

// Consenso alle statistiche: "no" e "si'" con lo stesso peso, dettagli a un
// tocco, nessuna scelta implicita.

Widget _wrap(Widget child) => L10nScope(
      strings: const S(AppLang.it),
      child: MaterialApp(
        theme: WayTheme.build(),
        home: Scaffold(
            body: Padding(padding: const EdgeInsets.all(20), child: child)),
      ),
    );

void main() {
  testWidgets('i due pulsanti hanno la stessa misura e rispondono', (t) async {
    bool? answer;
    await t.pumpWidget(_wrap(ConsentChoice(onAnswer: (v) => answer = v)));
    final no = t.getSize(find.text('No, grazie').hitTestable());
    expect(no, isNotNull);
    final noBox = t.getSize(find.ancestor(
        of: find.text('No, grazie'), matching: find.byType(InkWell)));
    final yesBox = t.getSize(find.ancestor(
        of: find.text('Sì, volentieri'), matching: find.byType(InkWell)));
    expect(noBox, yesBox);
    await t.tap(find.text('No, grazie'));
    expect(answer, isFalse);
    await t.tap(find.text('Sì, volentieri'));
    expect(answer, isTrue);
  });

  testWidgets('il link apre i dettagli', (t) async {
    await t.pumpWidget(_wrap(const Column(
        children: [ConsentSummary(), ConsentDetailsLink()])));
    expect(find.textContaining('Inviato:'), findsOneWidget);
    await t.tap(find.text('Cosa raccogliamo nel dettaglio'));
    await t.pumpAndSettle();
    expect(find.text('Cosa raccogliamo'), findsOneWidget);
    expect(find.textContaining('way-app.it/privacy'), findsOneWidget);
  });
}
