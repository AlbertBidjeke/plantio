// O relatório para o consultor: o mesmo conteúdo vai para a tela (conferir antes) e para o PDF.
// Só fatos da carteira, sem recomendar nada. Sem valores, nada em reais entra, nem o que deixaria calcular o total.

import 'calc.dart' show ipca12m;
import 'carteira.dart';
import 'format.dart';
import 'model.dart';

/// Uma parte do relatório: linhas de texto ([colunas] vazia), pares "rótulo, valor" (duas colunas sem nome) ou uma tabela.
class Secao {
  final String titulo;
  final String? nota;
  final List<String> colunas;
  final List<List<String>> linhas;
  const Secao(this.titulo, this.linhas, {this.colunas = const [], this.nota});
}

class Relatorio {
  final String titulo, subtitulo, rodape;
  final List<Secao> secoes;
  const Relatorio(this.titulo, this.subtitulo, this.secoes, this.rodape);
}

/// Quantos movimentos cabem no relatório; os mais antigos do período ficam de fora, com aviso.
const maxMovsNoRelatorio = 60;

/// [tela]: respeita o "Esconder valores" do app. No arquivo, os reais aparecem se a pessoa escolheu mostrar.
Relatorio montaRelatorio(Carteira c, Consultor k, {bool tela = false}) {
  final d = c.d, hoje = d.hoje, total = c.total();
  String rs(double v) => money0(v, always: !tela);
  String parte(double v) => total.gross <= 0 ? '0%' : pct(v / total.gross, decimals: 1);

  // a meta de um presente leva o nome de outra pessoa: não interessa ao consultor
  final presentes = {for (final a in d.aniversarios) ?a.metaId};
  final metas = [
    if (k.metas)
      for (final m in d.metas)
        if (!presentes.contains(m.id)) c.metaInfo(m),
  ];
  final titulos = c.abertos
    ..sort((a, b) => (a.vencimento ?? '9999').compareTo(b.vencimento ?? '9999'));

  final perguntas = [
    for (final l in k.perguntas.split('\n'))
      if (l.trim().isNotEmpty) [l.trim()],
  ];

  final pontos = [
    for (final t in c.vencendo(days: 90))
      [t.vencimento!.compareTo(hoje) < 0 ? '${t.nome}: venceu em ${dateBr(t.vencimento!)} e ainda não foi registrado o resgate.' : '${t.nome}: vence em ${dateBr(t.vencimento!)}.'],
    // com a parte de cada título, dizer quem está perto do limite deixaria calcular o total
    if (k.valores)
      for (final b in c.fgc())
        if (b.share >= 0.8) ['${b.name}: ${rs(b.value)}, ${b.value > fgcLimit ? 'acima' : 'perto'} do limite do FGC (R\$ 250 mil por banco).'],
    for (final m in metas)
      if (m.status == MetaStatus.atrasada) ['Meta "${m.meta.nome}": atrás do ritmo para ${monthLong(m.meta.prazo!)}${k.valores ? '. Precisa de ${rs(m.needed)} por mês' : ''}.'],
    for (final t in c.needBalance()) ['${t.nome}: valor estimado, falta informar o saldo do extrato.'],
  ];

  final renda = c.rendaMensal(), p = d.pessoa;
  final seisMeses = c.monthlyContributions(n: 7).sublist(0, 6);
  final resumo = [
    if (k.valores) ...[
      ['Total hoje (bruto)', rs(total.gross)],
      ['Se sacar hoje (líquido de IR e IOF)', rs(total.net)],
      ['Rendimento em ${hoje.substring(0, 4)} (bruto)', rs(c.earningsOfYear(int.parse(hoje.substring(0, 4))))],
      ['Renda mensal estimada (líquida)', rs(renda)],
      if (p.objetivo != 'metas') p.porTotal ? ['Total que quer juntar (em valores de hoje)', rs(p.totalAlvoCents! / 100)] : ['Renda mensal desejada', rs(p.rendaAlvo)],
      if (p.objetivo != 'metas' && p.planoPrazo != null) ['Prazo do plano', monthLong(p.planoPrazo!)],
      ['Média guardada por mês (6 meses)', rs(c.avgContribution())],
    ] else ...[
      if (p.objetivo != 'metas') [p.porTotal ? 'Quanto do total desejado já foi juntado' : 'Quanto da renda desejada já é paga', pct(c.plano().feito, decimals: 0)],
      ['Meses com dinheiro novo (últimos 6)', '${seisMeses.where((v) => v > 0).length} de 6'],
    ],
    ['Rendimento médio por mês (líquido)', pct(c.avgNetMonthlyRate())],
    ['Objetivo', switch (d.pessoa.objetivo) { 'renda' => 'Renda todo mês', 'metas' => 'Juntar para planos', _ => 'Renda e planos' }],
    ['Selic (meta) e IPCA de 12 meses', '${pct(c.curves.selicMetaNow())} e ${pct(ipca12m(d.ipca))}'],
  ];

  final inicio = k.inicioDoPeriodo(hoje);
  final movs = [
    for (final m in d.movs.reversed)
      if (m.tipo != 'saldo' && m.data.compareTo(inicio) >= 0) m,
  ];

  return Relatorio(
    'Relatório da carteira de renda fixa',
    '${d.pessoa.nome.split(' ').first} para ${k.nome} · ${dateBr(hoje)}',
    [
      if (perguntas.isNotEmpty) Secao('O que quero conversar', perguntas),
      if (pontos.isNotEmpty) Secao('Pontos de atenção', pontos),
      Secao('Resumo', resumo),
      Secao('Divisão por tipo', [
        for (final (p, v) in c.byProduct()) [produtos[p] ?? p, k.valores ? '${rs(v)} (${parte(v)})' : parte(v)],
      ]),
      Secao(
        'Títulos',
        [
          for (final t in titulos)
            [
              t.nome,
              t.instituicao ?? (t.tesouro ? 'Tesouro' : '-'),
              t.rendeComo,
              t.vencimento == null ? '-' : dateBr(t.vencimento!),
              if (k.valores) ...[rs(c.snapOf(t).gross), rs(c.snapOf(t).net)],
              parte(c.snapOf(t).gross),
            ],
        ],
        colunas: ['Título', 'Banco', 'Rende', 'Vence', if (k.valores) ...['Bruto', 'Líquido'], 'Parte'],
      ),
      if (metas.isNotEmpty)
        Secao(
          'Metas',
          [
            for (final m in metas)
              [
                m.meta.nome,
                m.meta.prazo == null ? 'Sem prazo' : monthShort(m.meta.prazo!),
                if (k.valores) '${rs(m.value)} de ${rs(m.meta.alvo)}',
                '${(m.progress * 100).floor()}%',
                switch (m.status) { MetaStatus.concluida => 'Concluída', MetaStatus.noRitmo => 'No ritmo', MetaStatus.atrasada => 'Atrasada', MetaStatus.semPrazo => '-' },
              ],
          ],
          colunas: ['Meta', 'Prazo', if (k.valores) 'Guardado', 'Feito', 'Situação'],
        ),
      Secao(
        'Movimentos desde ${dateBr(inicio)}',
        movs.isEmpty
            ? const [['Nenhuma aplicação nem resgate no período.']]
            : [
                for (final m in movs.take(maxMovsNoRelatorio))
                  [dateBr(m.data), d.titulo(m.tituloId)?.nome ?? '-', m.tipo == 'resgate' ? 'Resgate' : 'Aplicação', if (k.valores) rs(m.valor)],
              ],
        colunas: movs.isEmpty ? const [] : ['Data', 'Título', 'Tipo', if (k.valores) 'Valor'],
        nota: movs.length > maxMovsNoRelatorio ? 'Mostrando os $maxMovsNoRelatorio mais recentes, de ${movs.length}.' : null,
      ),
    ],
    'Feito no celular pelo app Plantio, com o que foi registrado à mão e as taxas do Banco Central e do IBGE. '
        'Os valores são estimativas: confira com os extratos dos bancos.',
  );
}
