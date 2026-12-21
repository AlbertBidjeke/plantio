import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:plantio/business_days.dart';
import 'package:plantio/calc.dart';
import 'package:plantio/carteira.dart';
import 'package:plantio/dates.dart';
import 'package:plantio/format.dart';
import 'package:plantio/model.dart';

/// Selic diária constante em todos os dias úteis entre duas datas.
List<SelicDay> selicFlat(String from, String to, double annual) {
  final d = (math.pow(1 + annual, 1 / 252) - 1).toDouble() * 100;
  final out = <SelicDay>[];
  for (var x = from; x.compareTo(to) <= 0; x = addDays(x, 1)) {
    if (isBusinessDay(parseIso(x))) out.add(SelicDay(x, d));
  }
  return out;
}

AppData dados({required List<Titulo> titulos, required List<Mov> movs, List<Meta> metas = const [], String hoje = '2026-12-18', double selic = 0.15}) =>
    AppData(
      hoje: hoje,
      pessoa: const Pessoa(1, 'Helena', 500000, 5, true),
      titulos: titulos,
      movs: movs,
      metas: metas,
      selic: selicFlat('2024-01-01', hoje, selic),
      ipca: {for (var m = '2024-01'; m.compareTo(hoje.substring(0, 7)) <= 0; m = addMonths(m, 1)) m: 0.4},
    );

const cdb110 = Titulo(id: 1, nome: 'CDB', produto: 'cdb', indexador: 'cdi', taxa: 110, instituicao: 'Banco Azul', vencimento: '2030-01-15');

void main() {
  test('IR regressivo e IOF', () {
    expect(irRate(10), 0.225);
    expect(irRate(181), 0.20);
    expect(irRate(400), 0.175);
    expect(irRate(721), 0.15);
    expect(daysToNextIrBracket(170), 11);
    expect(daysToNextIrBracket(800), null);
    expect(iofRate(1), 0.96);
    expect(iofRate(30), 0);
  });

  test('CDB 110% do CDI rende um ano perto de 110% do CDI', () {
    final d = dados(
      titulos: [cdb110],
      movs: [const Mov(1, 1, '2025-12-18', 'aplicacao', 1000000)],
      hoje: '2026-12-18',
    );
    final c = Carteira(d);
    final s = c.snapOf(cdb110);
    final cdiAno = 0.15 - 0.001;
    final esperado = 10000 * math.pow(1 + (math.pow(1 + cdiAno, 1 / 252) - 1) * 1.1, 251);
    expect(s.gross, closeTo(esperado, 40)); // ~251 dias úteis no ano
    expect(s.invested, 10000);
    // mais de 360 dias: 17,5% sobre o rendimento
    expect(s.tax, closeTo((s.gross - 10000) * 0.175, 0.01));
  });

  test('resgate sai das aplicações mais antigas e o saldo do extrato corrige a conta', () {
    final d = dados(
      titulos: [cdb110],
      movs: const [
        Mov(1, 1, '2025-01-02', 'aplicacao', 1000000),
        Mov(2, 1, '2026-06-01', 'aplicacao', 500000),
        Mov(3, 1, '2026-07-01', 'resgate', 1000000),
        Mov(4, 1, '2026-12-01', 'saldo', 700000),
      ],
    );
    final c = Carteira(d);
    final calc = c.calcs[1]!;
    final antes = calc.at('2026-11-30');
    // o resgate de 10 mil come quase toda a primeira aplicação (que já rendeu), a segunda fica inteira
    expect(antes.invested, greaterThan(6500)); // 10 mil saem de 12,6 mil já rendidos: sobram ~21% da primeira + a segunda
    expect(antes.invested, lessThan(7500));
    expect(calc.at('2026-12-01').gross, closeTo(7000, 0.01));
    expect(calc.at('2026-12-18').gross, greaterThan(7000));
  });

  test('LCI não paga imposto; título vencido para de render', () {
    const lci = Titulo(id: 2, nome: 'LCI', produto: 'lci_lca', indexador: 'pre', taxa: 12, instituicao: 'Banco Azul', vencimento: '2026-06-30');
    final c = Carteira(dados(titulos: [lci], movs: const [Mov(1, 2, '2025-06-30', 'aplicacao', 1000000)]));
    final s = c.snapOf(lci);
    expect(s.tax, 0);
    expect(s.gross, closeTo(11200, 30));
    expect(c.netMonthlyRate(lci), 0);
    expect(c.vencendo().map((t) => t.id), [2]);
  });

  test('renda mensal, caminho até a renda desejada e meta', () {
    const tesouro = Titulo(id: 3, nome: 'Tesouro Selic', produto: 'tesouro_selic', indexador: 'selic', taxa: 0, vencimento: '2031-03-01', metaId: 9);
    final c = Carteira(dados(
      titulos: [tesouro],
      movs: const [Mov(1, 3, '2026-12-17', 'aplicacao', 40000000)],
      metas: const [Meta(9, 'Reforma', 50000000, '2027-12')],
    ));
    final renda = c.rendaMensal();
    // 400 mil a ~1,17% ao mês, menos 15%: perto de R$ 3.980
    expect(renda, closeTo(400000 * (math.pow(1.15, 1 / 12) - 1) * 0.85, 30));
    expect(c.monthReaching(5000, 3000), isNotNull);
    expect(c.monthReaching(renda - 1, 0), '2026-12');
    final m = c.metaInfo(c.d.metas.first);
    expect(m.status, MetaStatus.atrasada); // precisa guardar e não guardou nada nos últimos meses
    expect(m.needed, greaterThan(0));
  });

  test('FGC soma por banco, sem diferenciar maiúsculas', () {
    const a = Titulo(id: 1, nome: 'A', produto: 'cdb', indexador: 'pre', taxa: 10, instituicao: 'Banco Azul');
    const b = Titulo(id: 2, nome: 'B', produto: 'lci_lca', indexador: 'pre', taxa: 10, instituicao: 'banco azul ');
    const t = Titulo(id: 3, nome: 'T', produto: 'tesouro_pre', indexador: 'pre', taxa: 10);
    final c = Carteira(dados(titulos: [a, b, t], movs: const [
      Mov(1, 1, '2026-12-17', 'aplicacao', 15000000),
      Mov(2, 2, '2026-12-17', 'aplicacao', 9000000),
      Mov(3, 3, '2026-12-17', 'aplicacao', 9000000),
    ]));
    final f = c.fgc();
    expect(f.length, 1);
    expect(f.first.value, closeTo(240000, 200));
    expect(f.first.share, greaterThan(0.95));
  });

  test('títulos antigos pedem o saldo do extrato', () {
    final c = Carteira(dados(titulos: [cdb110], movs: const [Mov(1, 1, '2020-03-02', 'aplicacao', 100000)]));
    expect(c.needBalance().length, 1);
  });

  test('textos', () {
    expect(parseCents('1.234,56'), 123456);
    expect(parseDateBr('31/02/2027'), null);
    expect(parseDateBr('15/1/2030'), '2030-01-15');
    expect(parseRate('12,5%'), 12.5);
    expect(cdb110.rendeComo, '110% do CDI');
    expect(monthsBetween('2026-12', '2027-03'), 3);
  });
}
