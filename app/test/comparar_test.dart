import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Curves;
import 'package:plantio/business_days.dart';
import 'package:plantio/calc.dart';
import 'package:plantio/carteira.dart';
import 'package:plantio/dates.dart';
import 'package:plantio/model.dart';
import 'package:plantio/screens/comparar.dart';
import 'package:plantio/theme.dart';

final curvas = Curves([for (var x = '2026-11-02'; x.compareTo('2026-12-22') <= 0; x = addDays(x, 1)) if (isBusinessDay(parseIso(x))) SelicDay(x, 0.050788)], const {'2026-10': 0.4, '2026-11': 0.4});
double liq(String p, double taxa, int meses, String data) => liquidoNoFim(curvas, valor: 10000, produto: p, indexador: 'cdi', taxa: taxa, meses: meses, data: data);

void main() {
  test('imposto certo em cada prazo e data', () {
    double ganho(String p, int m, String d) => liq(p, 100, m, d) - 10000;
    final bruto12 = ganho('lci_lca', 12, '2026-12-22'), bruto60 = ganho('lci_lca', 60, '2026-12-22');
    expect(bruto12, closeTo(1365, 15)); // CDI de 13,65% ao ano
    expect(ganho('cdb', 12, '2026-12-22'), closeTo(bruto12 * 0.825, 0.01)); // 365 dias
    expect(ganho('cdb', 60, '2026-12-22'), closeTo(bruto60 * 0.85, 0.01));
    expect(ganho('lci_lca', 12, '2027-01-01'), closeTo(bruto12 * 0.95, 0.01));
    expect(ganho('cdb', 6, '2026-12-22') / ganho('lci_lca', 6, '2026-12-22'), closeTo(0.80, 1e-6)); // 183 dias
  });

  test('o CDB que empata deixa mesmo o mesmo dinheiro', () {
    for (final (taxa, meses, data) in [(90.0, 24, '2026-12-22'), (90.0, 24, '2027-01-04'), (85.0, 60, '2027-01-04')]) {
      final a = liq('lci_lca', taxa, meses, data);
      final e = cdiQueEmpata(curvas, valor: 10000, liquido: a, meses: meses, data: data)!;
      expect(liq('cdb', e, meses, data), closeTo(a, 0.01));
      expect(e, greaterThan(taxa));
    }
    expect(cdiQueEmpata(curvas, valor: 10000, liquido: 9000, meses: 12, data: '2026-12-22'), isNull);
  });

  test('FGC antes de salvar: soma o que já há no banco', () {
    const t = Titulo(id: 1, nome: 'CDB', produto: 'cdb', indexador: 'pre', taxa: 1, instituicao: 'Banco Azul', vencimento: '2030-01-15');
    final c = Carteira(AppData(hoje: '2026-12-22', pessoa: const Pessoa(1, 'Helena', 500000, 5, true), titulos: const [t], movs: const [Mov(1, 1, '2026-12-22', 'aplicacao', 18000000)], metas: const [], selic: curvas.selic, ipca: curvas.ipca));
    expect(c.fgcCom('banco azul ', 10000), isNull); // 190 mil: longe
    expect(c.fgcCom('Banco Azul', 30000)!.value, closeTo(210000, 1)); // perto
    expect(c.fgcCom('Banco Azul', 100000)!.value, greaterThan(fgcLimit));
    expect(c.fgcCom('Outro Banco', 100000), isNull);
    expect(c.fgcCom('Outro Banco', 300000)!.name, 'Outro Banco');
    expect(c.fgcCom('', 300000), isNull);
  });

  for (final (largura, letra) in [(360.0, 1.0), (320.0, 1.6)]) {
    testWidgets('tela: compara, muda com 2027 e pede o que falta (tela $largura, letra $letra)', (t) async {
      t.view.physicalSize = Size(largura, 3200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: w!),
        home: CompararPage(curves: curvas, hoje: '2026-12-22'),
      ));
      await t.pump();
      // 90% isenta por 2 anos (17,5% no CDB, 731 dias = 15%): empata com perto de 104%
      expect(find.textContaining('O CDB deixa'), findsOneWidget);
      final antes = t.widget<Text>(find.textContaining('Para empatar')).data;
      await t.tap(find.byType(Switch));
      await t.pump();
      expect(t.widget<Text>(find.textContaining('Para empatar')).data, isNot(antes));
      await t.enterText(find.byType(TextField).first, '110');
      await t.pump();
      expect(find.textContaining('A LCI ou LCA deixa'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '');
      await t.pump();
      expect(find.textContaining('Preencha o valor'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
