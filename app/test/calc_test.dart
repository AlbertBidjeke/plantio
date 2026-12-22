import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:plantio/business_days.dart';
import 'package:plantio/calc.dart';
import 'package:plantio/carteira.dart';
import 'package:plantio/conferencia.dart';
import 'package:plantio/dates.dart';
import 'package:plantio/format.dart';
import 'package:plantio/model.dart';
import 'package:plantio/widgets.dart';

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

  test('Selic: mostra a meta do Copom; CDI igual à efetiva; muda no dia seguinte à decisão', () {
    Carteira com(List<SelicDay> selic) => Carteira(AppData(hoje: '2026-12-18', pessoa: const Pessoa(1, 'Helena', 500000, 5, true), titulos: const [], movs: const [], metas: const [], selic: selic, ipca: const {'2026-11': 0.4}));
    // valor real da série 11 do Banco Central em dezembro de 2026
    final hoje = com([const SelicDay('2026-12-17', 0.050788), const SelicDay('2026-12-18', 0.050788)]).curves;
    expect(hoje.selicMetaNow(), closeTo(0.1375, 1e-9));
    expect(hoje.selicAnnualNow(), closeTo(0.1365, 1e-4));
    expect(hoje.cdiAnnualNow(), hoje.selicAnnualNow());
    // meta de 15% (efetiva 14,90%) e corte para 14,75% no último dia: vale o novo, sem média
    final corte = com([...selicFlat('2026-11-01', '2026-12-17', 0.149), ...selicFlat('2026-12-18', '2026-12-18', 0.1465)]).curves;
    expect(corte.selicMetaNow(), closeTo(0.1475, 1e-9));
  });

  test('valor estranho: dez vezes fora do costume, e valores absurdos sem histórico', () {
    List<Mov> apl(List<int> reais) => [for (final (i, r) in reais.indexed) Mov(i + 1, 1, '2026-01-0${i + 1}', 'aplicacao', r * 100)];
    expect(valorEstranho(200, const []), (menor: true, costume: null)); // R$ 2,00 no primeiro aporte
    expect(valorEstranho(200000, const []), null);
    expect(valorEstranho(200, apl([2000, 2000, 1500])), (menor: true, costume: 200000));
    expect(valorEstranho(2000000, apl([2000, 2000, 1500])), (menor: false, costume: 200000)); // um zero a mais
    expect(valorEstranho(500000, apl([2000, 2000, 1500])), null);
    // um aporte grande no meio não muda o costume
    expect(valorEstranho(200000, apl([2000, 100000, 2000])), null);
    // aplicações grandes e antigas não contam: valem os seis últimos aportes
    final antigas = [for (var i = 0; i < 9; i++) Mov(100 + i, 1, '2020-01-0${i + 1}', 'aplicacao', 5000000)];
    expect(valorEstranho(150000, [...antigas, ...apl([1500, 1500, 1500, 1500, 1500, 1500])]), null);
    // resgates e saldos não contam; ao corrigir, o próprio registro também não
    expect(valorEstranho(200000, [...apl([2000]), const Mov(9, 1, '2026-02-01', 'resgate', 100)]), null);
    expect(valorEstranho(200000, [...apl([2000]), const Mov(9, 1, '2026-02-01', 'aplicacao', 200)], ignorar: 9), null);
  });

  group('valores já gravados', () {
    Mov apl(int id, int cents, {String data = '2026-12-10', int titulo = 1, bool ok = false}) => Mov(id, titulo, data, 'aplicacao', cents, 'manual', ok);
    List<Suspeito> busca(List<Mov> movs, {List<Meta> metas = const []}) => valoresSuspeitos(dados(titulos: const [cdb110], movs: movs, metas: metas));

    test('o ponto de milhar lido como vírgula: sugere mil vezes mais', () {
      final x = busca([apl(1, 200)]).single; // "2.000" gravado como R$ 2,00
      expect((x.sugestao, x.exata), (200000, true));
      // "2.345" perdeu o último algarismo: sugere, mas a pessoa confere
      final y = busca([apl(1, 235)]).single;
      expect((y.sugestao, y.exata), (2350000 ~/ 10, false));
      // todos estragados: todos aparecem, o mais recente primeiro
      expect(busca([apl(1, 200, data: '2026-11-10'), apl(2, 150)]).map((s) => s.mov!.id), [2, 1]);
      // "50.000" virou R$ 50 no meio de aportes de R$ 20 mil
      expect(busca([apl(1, 2000000), apl(2, 5000)]).single.sugestao, 5000000);
    });

    test('valores normais, conferidos ou só menores ficam em paz', () {
      expect(busca([apl(1, 200000), apl(2, 150000)]), isEmpty);
      expect(busca([apl(1, 200, ok: true)]), isEmpty);
      // R$ 100 antigo entre aportes de R$ 1.500: cem mil não faria sentido, então não é o ponto
      expect(busca([apl(1, 150000), apl(2, 10000)]), isEmpty);
      // dinheiro grande de uma vez: não é erro
      expect(busca([apl(1, 150000), apl(2, 5000000)]), isEmpty);
    });

    test('faltou a vírgula dos centavos: cem vezes mais', () {
      expect(busca([apl(1, 150000), apl(2, 150000), apl(3, 120000), apl(4, 15000000)]).single.sugestao, 150000);
    });

    test('saldo do extrato e metas também', () {
      const saldo = Mov(2, 1, '2026-12-15', 'saldo', 210);
      expect(busca([apl(1, 200000), saldo]).single.sugestao, 210000);
      expect(busca([apl(1, 200000), const Mov(2, 1, '2026-12-15', 'saldo', 0)]), isEmpty); // zero = resgatado
      expect(busca(const [], metas: const [Meta(7, 'Viagem', 3000, null)]).single.sugestao, 3000000);
      expect(busca(const [], metas: const [Meta(7, 'Viagem', 3000, null, true), Meta(8, 'Carro', 3000000, null)]), isEmpty);
    });
  });

  group('LCI e LCA a partir de 2027 (Lei 15.588/2026)', () {
    const lci = Titulo(id: 1, nome: 'LCI', produto: 'lci_lca', indexador: 'pre', taxa: 12, instituicao: 'Banco Azul', vencimento: '2031-01-15');
    Mov apl(int id, String data) => Mov(id, 1, data, 'aplicacao', 1000000);
    Carteira em(Titulo t, List<Mov> movs, {String hoje = '2027-12-20'}) => Carteira(dados(titulos: [t], movs: movs, hoje: hoje));

    test('aplicada até 31/12/2026: isenta; em 1º/1/2027: 5% só do rendimento, em qualquer prazo', () {
      final velha = em(lci, [apl(1, '2026-12-31')]).snapOf(lci);
      expect(velha.earnings, greaterThan(500));
      expect(velha.tax, 0);
      final nova = em(lci, [apl(1, '2027-01-01')]);
      expect(nova.snapOf(lci).tax, closeTo(nova.snapOf(lci).earnings * 0.05, 1e-6));
      // nos primeiros dias também: sem IOF e sem tabela regressiva
      final cedo = em(lci, [apl(1, '2027-12-06')]).snapOf(lci);
      expect(cedo.tax, closeTo(cedo.earnings * 0.05, 1e-6));
      expect(em(lci, [apl(1, '2027-12-06')]).irSoon(days: 400), isEmpty);
    });

    test('o mesmo título com aplicações dos dois lados: cada uma com a sua regra', () {
      final c = em(lci, [apl(1, '2026-06-01'), apl(2, '2027-06-01')]);
      final so27 = em(lci, [apl(2, '2027-06-01')]).snapOf(lci);
      expect(c.snapOf(lci).tax, closeTo(so27.tax, 1e-6));
      final ir = c.calcs[1]!.irLongoPrazo('2027-12-20');
      expect(ir, inExclusiveRange(0.02, 0.025)); // a de 2026 já vale mais, então pesa mais
      expect(c.netMonthlyRate(lci), closeTo(c.curves.monthlyRate('pre', 12) * (1 - ir), 1e-12));
      expect(c.netMonthlyRateNova(lci, '2027-12-20'), closeTo(c.curves.monthlyRate('pre', 12) * 0.95, 1e-12));
    });

    test('emitida até 2026 e comprada de outra pessoa depois: continua isenta', () {
      const t = Titulo(id: 1, nome: 'LCA', produto: 'lci_lca', indexador: 'pre', taxa: 12, instituicao: 'Banco Azul', vencimento: '2031-01-15', emissaoAntiga: true);
      expect(em(t, [apl(1, '2027-03-01')]).snapOf(t).tax, 0);
    });

    test('CDB não muda', () {
      final c = em(cdb110, [apl(1, '2027-01-04')], hoje: '2027-12-30');
      expect(c.snapOf(cdb110).tax, closeTo(c.snapOf(cdb110).earnings * 0.20, 0.01)); // 360 dias
    });
  });

  test('taxa alta: avisa no exagero e não incomoda no comum', () {
    TaxaAlta? v(String p, String i, double t) => taxaAlta(p, i, t, selicMeta: 0.1375, ipca12m: 0.0482);
    for (final (p, i, t) in [('cdb', 'cdi', 100.0), ('cdb', 'cdi', 120.0), ('cdb', 'pre', 14.5), ('cdb', 'ipca', 8.0), ('lci_lca', 'cdi', 95.0), ('lci_lca', 'pre', 12.0), ('lci_lca', 'ipca', 6.5), ('tesouro_ipca', 'ipca', 20.0)]) {
      expect(v(p, i, t), isNull, reason: '$p $i $t');
    }
    for (final (p, i, t) in [('cdb', 'cdi', 130.0), ('cdb', 'pre', 18.0), ('cdb', 'ipca', 11.5), ('lci_lca', 'cdi', 110.0), ('lci_lca', 'pre', 15.0)]) {
      expect(v(p, i, t), (suspeita: false), reason: '$p $i $t');
    }
    for (final (p, i, t) in [('cdb', 'cdi', 200.0), ('cdb', 'pre', 30.0), ('cdb', 'ipca', 20.0)]) {
      expect(v(p, i, t), (suspeita: true), reason: '$p $i $t');
    }
    expect(taxaAlta('cdb', 'pre', null, selicMeta: 0.1375, ipca12m: 0.04), isNull);
  });

  test('casinha: só fica pronta nos 100%', () {
    expect([0.0, 0.19, 0.2, 0.5, 0.8, 0.999, 1.0, 1.4].map(etapaCasinha), [0, 0, 1, 2, 4, 4, 5, 5]);
    expect(etapaCasinha(-0.1), 0);
  });

  test('números dos atalhos saem do jeito que os campos leem', () {
    expect(plainNumber(500), '500');
    expect(plainNumber(10000), '10.000');
    expect(plainNumber(6.5), '6,5');
    expect(plainNumber(1234.56), '1.234,56');
    for (final v in [500.0, 1000.0, 10000.0, 1250000.0, 1234.56, 0.5]) {
      expect(parseCents(plainNumber(v)), (v * 100).round(), reason: '$v');
    }
  });

  test('CDB 110% do CDI rende um ano perto de 110% do CDI', () {
    final d = dados(
      titulos: [cdb110],
      movs: [const Mov(1, 1, '2025-12-18', 'aplicacao', 1000000)],
      hoje: '2026-12-18',
    );
    final c = Carteira(d);
    final s = c.snapOf(cdb110);
    final cdiAno = 0.15; // o CDI é a própria Selic efetiva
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
    // ponto de milhar sem vírgula: "2.000" são dois mil reais, não dois
    expect(parseCents('2.000'), 200000);
    expect(parseCents('10.000'), 1000000);
    expect(parseCents('1.250.000'), 125000000);
    expect(parseCents('12.5'), 1250);
    expect(parseCents('1234.56'), 123456);
    expect(parseDateBr('31/02/2027'), null);
    expect(parseDateBr('15/1/2030'), '2030-01-15');
    expect(parseRate('12,5%'), 12.5);
    expect(cdb110.rendeComo, '110% do CDI');
    expect(monthsBetween('2026-12', '2027-03'), 3);
  });
}
