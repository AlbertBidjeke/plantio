// A tela de aporte aberta a partir de um comprovante: campos preenchidos, o que falta é dito, e nada é salvo sozinho.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/aprendizado.dart';
import 'package:plantio/screens/aporte.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/theme.dart';

const hoje = '2026-12-22';

Future<AppState> estado() async {
  final s = AppState(storage: MemoryStorage(), today: () => hoje);
  await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
  await s.create('Helena');
  await s.run(() => s.store.createTitulo({'nome': 'Tesouro Selic 2031', 'produto': 'tesouro_selic', 'vencimento': '2031-03-01'}, date: '2026-11-10', cents: 1500_00));
  return s;
}

Future<void> abre(WidgetTester t, AppState s, String texto) async {
  t.view.physicalSize = const Size(1200, 6000); // tela comprida: tudo visível de uma vez
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildTheme(),
    home: AportePage(s, lido: lerComOAprendido(texto, s.store.aprendido, hoje: hoje)),
  ));
  await t.pump();
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('título novo: valor, taxa e banco preenchidos; diz o que não achou; não salva sozinho', (t) async {
    final s = (await t.runAsync(estado))!;
    await abre(t, s, 'Comprovante de aplicação\nCDB\nValor aplicado R\$ 2.000,00\n110% do CDI\nEmissor Banco Sofisa S.A.\nData da aplicação 21/12/2026');
    expect(find.text('Li o seu comprovante'), findsOneWidget);
    expect(find.textContaining('Não achei o vencimento'), findsOneWidget);
    for (final x in ['2.000,00', '110', 'Sofisa']) {
      expect(find.widgetWithText(TextField, x), findsOneWidget, reason: x);
    }
    expect(find.textContaining('CDB Sofisa · juros só no fim'), findsOneWidget);
    await t.tap(find.text('Salvar aporte'));
    await t.pump();
    expect(find.text('Escolha a data de vencimento.'), findsOneWidget);
    expect(s.data!.movs.length, 1);
  });

  testWidgets('título que já existe fica escolhido; o mesmo comprovante de novo é avisado', (t) async {
    final s = (await t.runAsync(estado))!;
    await abre(t, s, 'Tesouro Selic 2031\nValor total R\$ 1.500,00\nData da operação 10/11/2026');
    expect(find.text('Que tipo de título?'), findsNothing);
    expect(find.textContaining('Já existe um aporte com este valor'), findsOneWidget);
    expect(find.textContaining('Não achei'), findsNothing);
  });

  testWidgets('a correção ensina: o próximo comprovante igual já vem certo', (t) async {
    final s = (await t.runAsync(estado))!;
    String papel(String v, String d) => 'Tesouro Selic 2031\nCorretora Lua Nova\nMontante plantado: R\$ $v\nTotal com bônus: R\$ 9.999,00\nData da operação $d';
    await abre(t, s, papel('1.800,00', '20/12/2026')); // dois valores sem rótulo conhecido: o app não escolhe
    expect(find.textContaining('Não achei o valor'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '1.800,00');
    await t.tap(find.text('Salvar aporte'));
    await t.pumpAndSettle();
    expect(s.data!.movs.last.cents, 1800_00);
    expect(s.store.aprendido.regras.single.rotulo, 'montante plantado');
    await t.pumpWidget(const SizedBox());
    await abre(t, s, papel('2.300,00', '21/12/2026'));
    expect(find.widgetWithText(TextField, '2.300,00'), findsOneWidget);
    expect(find.textContaining('Achei o valor pelas suas correções'), findsOneWidget);
  });

  testWidgets('comprovante que não deu para entender: campos vazios', (t) async {
    final s = (await t.runAsync(estado))!;
    await abre(t, s, 'foto borrada');
    expect(find.text('Não entendi este comprovante'), findsOneWidget);
    expect(s.data!.movs.length, 1);
  });
}
