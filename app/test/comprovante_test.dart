// Textos inventados, no jeito dos comprovantes de bancos e corretoras (e com os tropeços do leitor de imagem).

import 'package:flutter_test/flutter_test.dart';
import 'package:plantio/comprovante.dart';
import 'package:plantio/model.dart';

const hoje = '2026-12-22';
Comprovante ler(String t) => lerComprovante(t, hoje: hoje);

void main() {
  test('CDB em % do CDI, rótulo e valor na mesma linha', () {
    final c = ler('''
Comprovante de aplicação
Banco Sofisa S.A.
CDB Pós-fixado
Valor aplicado   R\$ 2.000,00
Rentabilidade   110% do CDI
Data da aplicação   22/12/2026
Vencimento   22/12/2028
CPF   123.456.789-00
''');
    expect((c.cents, c.produto, c.indexador, c.taxa), (200000, 'cdb', 'cdi', 110));
    expect((c.data, c.vencimento, c.banco, c.resgate), ('2026-12-22', '2028-12-22', 'Sofisa', false));
  });

  test('LCI prefixada, rótulo em cima e valor embaixo; I lido como l; data por extenso', () {
    final c = ler('''
Você investiu
R\$ 15.500,50
LCl Prefixada
Taxa
12,35% a.a.
Emissor
Banco Horizonte Azul S.A. - CNPJ 12.345.678/0001-90
Carência
20/03/2027
Data de vencimento
15 de março de 2028
Realizado em 21 dez 2026 às 10:32
''');
    expect((c.cents, c.produto, c.indexador, c.taxa), (1550050, 'lci_lca', 'pre', 12.35));
    expect((c.data, c.vencimento, c.banco), ('2026-12-21', '2028-03-15', 'Banco Horizonte Azul'));
  });

  test('Tesouro IPCA+: ignora preço, taxa de custódia e saldo', () {
    final c = ler('''
Compra de título
Tesouro IPCA+ 2035
Preço unitário R\$ 2.345,67
Quantidade 0,43
Valor da compra R\$ 1.008,64
Taxa de custódia R\$ 0,00
Saldo disponível R\$ 350,00
Rentabilidade IPCA + 7,12%
Data da operação 21/12/2026
Vencimento 15/05/2035
''');
    expect((c.cents, c.produto, c.indexador, c.taxa, c.vencimento), (100864, 'tesouro_ipca', 'ipca', 7.12, '2035-05-15'));
    expect((c.data, c.banco), ('2026-12-21', null));
  });

  test('Tesouro Selic e Reserva não precisam de taxa', () {
    final c = ler('Investimento realizado\nTesouro Selic 2031\nSelic + 0,0512% a.a.\nValor total: R\$ 500,00\n21/12/2026');
    expect((c.cents, c.produto, c.indexador, c.taxa, c.ano, c.data), (50000, 'tesouro_selic', 'selic', null, '2031', '2026-12-21'));
    final r = ler('Tesouro Reserva\nVocê aplicou R\$ 100');
    expect((r.cents, r.produto, r.indexador), (10000, 'tesouro_reserva', 'selic'));
  });

  test('na dúvida, em branco', () {
    // dois valores sem rótulo: não escolhe
    expect(ler('CDB\nR\$ 1.000,00\nR\$ 2.000,00').cents, isNull);
    // só rendimento e líquido: não são o valor aplicado
    expect(ler('CDB\nRendimento R\$ 35,00\nValor líquido R\$ 1.035,00').cents, isNull);
    // duas datas futuras sem rótulo: não escolhe
    expect(ler('CDB\n10/01/2028\n10/01/2030').vencimento, isNull);
    // vários bancos citados: não escolhe
    expect(ler('CDB\nBradesco\nSantander').banco, isNull);
    // vencimento no passado não vale
    expect(ler('CDB\nVencimento 10/01/2020').vencimento, isNull);
    // data impossível
    expect(ler('Data da aplicação 45/13/2026').data, isNull);
    expect(ler('bom dia, tudo bem?').vazio, isTrue);
    expect(ler('').vazio, isTrue);
  });

  test('o rodapé que cita outros produtos não engana', () {
    final c = ler('Aplicação em CDB\nValor R\$ 300,00\nConheça também LCI, LCA e Tesouro Selic');
    expect((c.produto, c.cents), ('cdb', 30000));
    // o limite do FGC não é o valor
    expect(ler('CDB\nValor aplicado R\$ 300,00\nGarantia do FGC até R\$ 250.000,00').cents, 30000);
  });

  test('resgate é reconhecido', () {
    expect(ler('Comprovante de resgate\nCDB\nValor resgatado R\$ 1.200,00').resgate, isTrue);
    expect(ler('CDB\nValor aplicado R\$ 1.200,00\nResgate a qualquer momento').resgate, isFalse);
  });

  test('texto enorme ou estranho não trava', () {
    final t = Stopwatch()..start();
    ler('9' * 20000);
    ler('R\$ ' * 5000);
    ler(List.filled(5000, 'tesouro ipca + 1,1 %  12/12/2026 R\$ 1.000,00').join('\n'));
    ler('1.111' * 4000);
    expect(t.elapsedMilliseconds, lessThan(4000));
  });

  test('junta com o título que a pessoa já tem só quando dá para ter certeza', () {
    const selic31 = Titulo(id: 1, nome: 'Tesouro Selic 2031', produto: 'tesouro_selic', indexador: 'selic', taxa: 0, vencimento: '2031-03-01');
    const selic29 = Titulo(id: 2, nome: 'Tesouro Selic 2029', produto: 'tesouro_selic', indexador: 'selic', taxa: 0, vencimento: '2029-03-01');
    const cdb = Titulo(id: 3, nome: 'CDB', produto: 'cdb', indexador: 'cdi', taxa: 110, instituicao: 'Sofisa', vencimento: '2028-12-22');
    final abertos = [selic31, selic29, cdb];
    expect(mesmoTitulo(ler('Tesouro Selic 2031\nR\$ 500,00'), abertos)?.id, 1);
    expect(mesmoTitulo(ler('Tesouro Selic 2032\nR\$ 500,00'), abertos), isNull);
    expect(mesmoTitulo(ler('Tesouro Selic\nR\$ 500,00'), abertos), isNull); // dois possíveis
    expect(mesmoTitulo(ler('CDB Sofisa 110% do CDI\nVencimento 22/12/2028'), abertos)?.id, 3);
    expect(mesmoTitulo(ler('CDB Sofisa 110% do CDI'), abertos), isNull); // sem o vencimento, pode ser outro
    expect(mesmoTitulo(ler('CDB Sofisa 105% do CDI\nVencimento 22/12/2028'), abertos), isNull);
  });
}
