// Resumo do ano para o Imposto de Renda, com o que está registrado no app.
// Bens e Direitos: o que foi aplicado e ainda não voltou, sem o rendimento. Rendimentos: só o que foi resgatado ou pago como juros no ano,
// já sem o imposto. Quem manda é o informe do banco; este resumo serve para conferir.

import 'carteira.dart';
import 'format.dart';
import 'model.dart';
import 'relatorio.dart';

/// Os códigos são os da declaração de 2026 (conferidos em 22/12/2026, nos guias da B3 e do Santander).
/// A LCI/LCA que paga 5%, emitida a partir de 2027, ainda não tem código conhecido.
const semCodigo = 'a conferir';

/// Os anos com alguma coisa registrada, do mais novo para o mais antigo.
List<int> anosDoIr(AppData d) {
  final hoje = int.parse(d.hoje.substring(0, 4));
  final primeiro = d.movs.fold(hoje, (a, m) => int.parse(m.data.substring(0, 4)) < a ? int.parse(m.data.substring(0, 4)) : a);
  return [for (var a = hoje; a >= primeiro; a--) a];
}

/// O ano que a pessoa deve querer: até junho, o que passou (é a época de declarar); depois, o atual.
int anoSugerido(AppData d) {
  final anos = anosDoIr(d);
  return d.hoje.substring(5, 7).compareTo('06') <= 0 && anos.length > 1 ? anos[1] : anos.first;
}

Relatorio resumoIr(Carteira c, int ano, {bool tela = false}) {
  final d = c.d, fim = '$ano-12-31', antes = '${ano - 1}-12-31';
  final parcial = fim.compareTo(d.hoje) > 0;
  final ate = parcial ? d.hoje : fim;
  String rs(double v) => money(v, always: !tela);
  String banco(Titulo t) => t.instituicao ?? (t.tesouro ? 'Tesouro Direto' : 'Banco sem nome');

  final bens = <List<String>>[], conferir = <String>[];
  final rend = <(String, int), double>{}; // (banco, ficha) -> valor líquido
  final titulos = [...d.titulos]..sort((a, b) {
      final x = banco(a).toLowerCase().compareTo(banco(b).toLowerCase());
      return x != 0 ? x : a.nome.compareTo(b.nome);
    });
  for (final t in titulos) {
    final k = c.calcs[t.id]!;
    final a = c.snapOf(t, antes), f = c.snapOf(t, ate);
    final (saques, alem) = k.saquesDoAno(ano, ate: ate);
    if (a.invested > 0.005 || f.invested > 0.005) {
      final nova = t.produto == 'lci_lca' && [...k.openLotDates(antes), ...k.openLotDates(ate)].any((x) => t.irFixo(x) != 0);
      final codigo = nova ? semCodigo : switch (t.produto) { 'poupanca' => '04 / 01', 'lci_lca' => '04 / 03', _ => '04 / 02' };
      bens.add([t.nome, banco(t), codigo, rs(a.invested), rs(f.invested)]);
    }
    for (final s in saques) {
      final ficha = s.ir == null ? 0 : (s.ir == 0 ? 1 : 2);
      rend.update((banco(t), ficha), (v) => v + s.liquido, ifAbsent: () => s.liquido);
    }
    // resgate bem acima do estimado: pode ser a taxa cadastrada, ou um zero a mais
    if (alem > 1 && alem > saques.fold(0.0, (x, s) => x + s.bruto) * 0.02) {
      conferir.add('${t.nome}: o resgate registrado passou em ${rs(alem)} do que o app estimava. Veja se o valor e a taxa estão certos.');
    }
    if (t.vencimento != null && t.vencimento!.compareTo(ate) <= 0 && f.gross > 0.005) {
      conferir.add('${t.nome}: venceu em ${dateBr(t.vencimento!)}, mas ${rs(f.gross)} ainda estão sem resgate registrado. O rendimento dessa parte não entrou.');
    }
    if (k.needsBalance() && (a.invested > 0.005 || saques.isNotEmpty)) conferir.add('${t.nome}: falta informar o saldo do extrato, e o rendimento pode sair errado.');
    if (d.movs.any((m) => m.tituloId == t.id && m.tipo == 'saldo' && m.cents == 0 && m.data.startsWith('$ano-'))) {
      conferir.add('${t.nome}: foi encerrado com saldo zero, sem o valor do resgate. O rendimento é uma estimativa.');
    }
  }
  const fichas = [('Tributação exclusiva', '06'), ('Isentos', '12'), ('LCI/LCA com 5% de imposto', semCodigo)];
  final linhas = [
    for (final e in rend.entries)
      if (e.value > 0.005) [e.key.$1, fichas[e.key.$2].$1, fichas[e.key.$2].$2, rs(e.value)],
  ];

  return Relatorio(
    'Resumo para o Imposto de Renda',
    'Ano de $ano${parcial ? ', até ${dateBr(d.hoje)}' : ''} · declaração de ${ano + 1}',
    [
      Secao(
        'Bens e Direitos',
        bens.isEmpty ? const [['Nada aplicado no começo nem no fim do ano.']] : bens,
        colunas: bens.isEmpty ? const [] : ['Título', 'Banco', 'Código', '31/12/${ano - 1}', parcial ? 'Hoje' : '31/12/$ano'],
        nota: 'É o valor que você aplicou e ainda não resgatou, sem o rendimento.',
      ),
      Secao(
        'Rendimentos',
        linhas.isEmpty ? [['Nenhum resgate com rendimento registrado em $ano.']] : linhas,
        colunas: linhas.isEmpty ? const [] : const ['Banco', 'Ficha', 'Código', 'Valor líquido'],
        nota: 'Só o rendimento do que foi resgatado e os juros pagos no ano, já sem IR e IOF. O que continua aplicado não entra.',
      ),
      if (conferir.isNotEmpty) Secao('Para conferir', [for (final x in conferir) [x]]),
      Secao('Antes de declarar', [
        const ['Use o informe de rendimentos de cada banco ou corretora. Se algum número for diferente, vale o do informe.'],
        const ['Títulos que pagam juros todo mês ou a cada seis meses têm rendimento mesmo sem resgate. O app só conta esses juros se isso estiver marcado no título, e o valor é uma estimativa.'],
        ['Os códigos são os da declaração de 2026${ano > 2025 ? ' e podem mudar na de ${ano + 1}' : ''}.'],
      ]),
    ],
    'Feito no celular pelo app Plantio, com o que foi registrado à mão. É uma estimativa para conferência e não substitui o informe de rendimentos.',
  );
}
