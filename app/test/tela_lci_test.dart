// A tela de aporte em 2027: LCI nova paga 5%, e o aviso de taxa alta aparece na hora.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/screens/aporte.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/theme.dart';

Future<void> abre(WidgetTester t, String hoje) async {
  final s = (await t.runAsync(() async {
    final s = AppState(storage: MemoryStorage(), today: () => hoje);
    await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
    await s.create('Helena');
    return s;
  }))!;
  t.view.physicalSize = const Size(800, 5000);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildTheme(),
    home: AportePage(s),
  ));
  await t.pump();
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('em 2027 a LCI explica os 5% e oferece "emitida até 2026"; em 2026, não', (t) async {
    await abre(t, '2027-01-12');
    expect(find.textContaining('pagam 5%'), findsNothing); // começa em CDB
    await t.tap(find.text('LCI / LCA'));
    await t.pumpAndSettle();
    expect(find.textContaining('pagam 5%'), findsOneWidget);
    expect(find.byType(Switch), findsNothing); // o caso raro fica nos detalhes
    await t.tap(find.text('Mais detalhes'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(t.widget<Switch>(find.byType(Switch)).value, isTrue);
    await t.pumpWidget(const SizedBox());
    await abre(t, '2026-12-22');
    await t.tap(find.text('LCI / LCA'));
    await t.pumpAndSettle();
    expect(find.textContaining('pagam 5%'), findsNothing);
  });

  testWidgets('taxa alta avisa enquanto digita, sem impedir de salvar', (t) async {
    await abre(t, '2026-12-22');
    final taxa = find.widgetWithText(TextField, 'Quantos % do CDI?');
    expect(t.widget<TextField>(taxa).controller!.text, isEmpty);
    await t.enterText(taxa, '130');
    await t.pumpAndSettle();
    expect(find.text('Taxa bem acima do comum'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, '130'), '250');
    await t.pumpAndSettle();
    expect(find.text('Esta taxa não parece real'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, '250'), '105');
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
  });
}
