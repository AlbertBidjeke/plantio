// Aprender com a correção: usa no próximo comprovante igual, não atrapalha os outros, e não guarda nada pessoal.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:plantio/aprendizado.dart';
import 'package:plantio/comprovante.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/store.dart';

const hoje = '2026-12-22';
Corrigido certo({int? cents, String? data, String? vencimento, double? taxa, String? indexador, String? banco}) =>
    (cents: cents, data: data, vencimento: vencimento, taxa: taxa, indexador: indexador, banco: banco);
Comprovante ler(String t, [Aprendido a = const Aprendido()]) => lerComOAprendido(t, a, hoje: hoje);

String lua({String v = '1.000,00', String liq = '1.200,00', String venc = '10/01/2029', String nome = 'Helena Souza', String taxa = '12,35'}) => '''
Lua Nova Investimentos
Cliente $nome
CDB
Montante: R\$ $v
Projeção: R\$ $liq
Contratada em 20/12/2026
Fim do contrato $venc
Remuneração contratada $taxa
Papel de Banco Horizonte Azul Multiplo
''';

void main() {
  test('aprende valor, data, vencimento e taxa e usa no próximo', () {
    final x = ler(lua(v: '1.000,00', liq: '1.200,00'));
    expect(x.cents, isNull);
    final (a, campos) = aprende(const Aprendido(), x, certo(cents: 100000, vencimento: '2029-01-10', taxa: 12.35, indexador: 'pre'));
    expect(campos, containsAll(['valor', 'taxa']));
    final y = ler(lua(v: '3.500,00', liq: '4.000,00', venc: '05/06/2030', nome: 'Outra Pessoa', taxa: '11,9'), a);
    expect((y.cents, y.taxa, y.indexador, y.vencimento), (350000, 11.9, 'pre', '2030-06-05'));
    expect(y.aprendidos, containsAll(['valor', 'taxa']));
  });

  test('não guarda nome, valor nem texto do comprovante', () {
    final x = ler(lua());
    final (a, _) = aprende(const Aprendido(), x, certo(cents: 100000, taxa: 12.35, indexador: 'pre', banco: 'Horizonte Azul'));
    final j = jsonEncode(a.toJson()).toLowerCase();
    for (final p in ['helena', 'souza', '1.000', '100000', '12,35', '12.35', 'cliente']) {
      expect(j.contains(p), isFalse, reason: p);
    }
  });

  test('comprovante de outro jeito ou de outro banco não usa a regra', () {
    final (a, _) = aprende(const Aprendido(), ler(lua()), certo(cents: 100000));
    expect(a.regras.length, 1);
    // o mesmo rótulo num papel diferente
    expect(ler('Extrato de tarifas\nMontante: R\$ 12,00\nOutra coisa: R\$ 15,00\nMais um texto qualquer\nE outro', a).aprendidos, isEmpty);
    // o mesmo papel, mas de bancos diferentes
    String p(String b, String v) => 'Banco $b\nCDB\nMontante: R\$ $v\nProjecao: R\$ 9.000,00\nObrigado pela preferencia';
    final (b, _) = aprende(const Aprendido(), ler(p('Bradesco', '1.000,00')), certo(cents: 100000));
    expect(ler(p('Bradesco', '2.000,00'), b).cents, 200000);
    expect(ler(p('Santander', '2.000,00'), b).cents, isNull);
  });

  test('na dúvida não aprende', () {
    final x = ler(lua());
    // valor que não está no papel: a pessoa quis outro
    expect(aprende(const Aprendido(), x, certo(cents: 77700)).$2, isEmpty);
    // o mesmo valor em dois lugares: não dá para saber qual
    expect(aprende(const Aprendido(), ler(lua(v: '1.000,00', liq: '1.000,00')), certo(cents: 100000)).$2.contains('valor'), isFalse);
    // nada foi corrigido
    expect(aprende(const Aprendido(), x, certo()).$2, isEmpty);
    // papel curto demais para reconhecer depois
    expect(aprende(const Aprendido(), ler('Montante: R\$ 10,00\n'), certo(cents: 1000)).$2, isEmpty);
  });

  test('a regra respeita os limites: data no futuro e vencimento passado não valem', () {
    final x = ler(lua());
    final (a, _) = aprende(const Aprendido(), x, certo(cents: 100000));
    final r = a.regras.single;
    final torta = Aprendido([
      Regra(campo: 'data', rotulo: 'fim do contrato', acima: false, bancos: r.bancos, marcas: r.marcas),
      Regra(campo: 'vencimento', rotulo: 'contratada em', acima: false, bancos: r.bancos, marcas: r.marcas),
    ]);
    expect(ler(lua(), torta).aprendidos, isEmpty);
  });

  test('a correção mais nova vale', () {
    final x = ler(lua());
    final (a, _) = aprende(const Aprendido(), x, certo(cents: 120000)); // errou: escolheu a projeção
    expect(ler(lua(), a).cents, 120000);
    final (b, _) = aprende(a, ler(lua(), a), certo(cents: 100000));
    expect(b.regras.where((r) => r.campo == 'valor').length, 1);
    expect(ler(lua(v: '5.000,00'), b).cents, 500000);
  });

  test('banco: nome preferido e lugar do nome', () {
    // lido certo, mas comprido: guarda o apelido
    const t = 'Aplicação\nCDB\nEmissor: Banco Horizonte Azul Multiplo\nValor aplicado R\$ 100,00\nObrigado';
    final x = ler(t);
    expect(x.banco, 'Banco Horizonte Azul Multiplo');
    final (a, c) = aprende(const Aprendido(), x, certo(banco: 'Horizonte'));
    expect(c, {'banco'});
    expect(ler(t, a).banco, 'Horizonte');
    // não lido: aprende o lugar
    final y = ler(lua());
    expect(y.banco, isNull);
    final (b, _) = aprende(const Aprendido(), y, certo(banco: 'Horizonte Azul'));
    expect(ler(lua(v: '7.000,00'), b).banco, 'Horizonte Azul');
  });

  test('letras trocadas pelo leitor de imagem ainda casam', () {
    final (a, _) = aprende(const Aprendido(), ler(lua()), certo(cents: 100000));
    expect(ler(lua(v: '2.000,00').replaceAll('Montante', 'M0ntante'), a).cents, anyOf(200000, isNull)); // com número no rótulo, prefere não achar
    expect(ler(lua(v: '2.000,00').replaceAll('Investimentos', 'lnvestimentos'), a).cents, 200000);
  });

  test('guardado no celular, vai na cópia, e regra estragada é ignorada sem perder os dados', () async {
    final s = Store(MemoryStorage(), today: () => hoje);
    await s.open();
    await s.create('Helena');
    final (a, _) = aprende(const Aprendido(), ler(lua()), certo(cents: 100000, banco: 'Horizonte Azul'));
    await s.guardaAprendido(a);
    final outro = Store(MemoryStorage(), today: () => hoje);
    await outro.replaceAll(s.exportJson());
    expect(jsonEncode(outro.aprendido.toJson()), jsonEncode(a.toJson()));
    // estragado de vários jeitos
    for (final lixo in [
      'x', 3, [], {'regras': 'x', 'apelidos': 4}, {'regras': [null, 1, {}, {'campo': 'saldo', 'rotulo': 'x y'}, {'campo': 'valor', 'rotulo': 'a1', 'bancos': [], 'marcas': []}, {'campo': 'valor', 'rotulo': 'montante', 'bancos': [1], 'marcas': ['a']}], 'apelidos': {'a': 1}},
    ]) {
      final j = jsonDecode(s.exportJson()) as Map<String, dynamic>;
      j['leitura'] = lixo;
      await outro.replaceAll(jsonEncode(j));
      expect(outro.aprendido.vazio, isTrue, reason: '$lixo');
      expect(outro.hasProfile, isTrue);
    }
    await s.guardaAprendido(const Aprendido());
    expect(s.exportJson().contains('leitura'), isFalse);
  });

  test('não cresce sem limite', () {
    var a = const Aprendido();
    for (var i = 0; i < 150; i++) {
      final w = String.fromCharCodes([97 + i % 26, 97 + i ~/ 26, 97 + i % 7, 120]);
      final t = 'Linha $w um\nLinha $w dois\nLinha $w tres\nMontante $w: R\$ 10,00\nOutro $w: R\$ 20,00';
      a = aprende(a, ler(t), certo(cents: 1000)).$1;
    }
    expect(a.regras.length, maxRegras);
    expect(Aprendido.fromJson(jsonDecode(jsonEncode(a.toJson()))).regras.length, maxRegras);
  });
}
