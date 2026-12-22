// Dados do app: a pessoa, os títulos, os registros e as metas (guardados no celular), mais a Selic e o IPCA.

import 'dates.dart';

/// Tipos de título, na ordem em que aparecem na tela.
const produtos = <String, String>{
  'tesouro_selic': 'Tesouro Selic',
  'tesouro_reserva': 'Tesouro Reserva',
  'tesouro_ipca': 'Tesouro IPCA+',
  'tesouro_pre': 'Tesouro Prefixado',
  'cdb': 'CDB',
  'lci_lca': 'LCI / LCA',
  'poupanca': 'Poupança', // não se cria mais; fica só para ler títulos antigos
};

/// Os tipos que aparecem para escolher ao cadastrar um título (a poupança saiu).
final produtosNaTela = {for (final e in produtos.entries) if (e.key != 'poupanca') e.key: e.value};

/// Como cada produto pode render (o primeiro é o padrão).
const indexadoresDe = <String, List<String>>{
  'tesouro_selic': ['selic'],
  'tesouro_reserva': ['selic'],
  'tesouro_ipca': ['ipca'],
  'tesouro_pre': ['pre'],
  'cdb': ['cdi', 'pre', 'ipca'],
  'lci_lca': ['cdi', 'pre', 'ipca'],
  'poupanca': ['poupanca'],
};

const indexadorNome = <String, String>{
  'selic': 'Selic',
  'cdi': '% do CDI',
  'pre': 'Taxa fixa ao ano',
  'ipca': 'IPCA + taxa',
  'poupanca': 'Regra da poupança',
};

class Pessoa {
  final int id;
  final String nome;
  final int rendaAlvoCents;
  final int diaLembrete;
  final bool lembreteAtivo;
  /// 'renda', 'metas' ou 'ambos': muda a ordem do Início.
  final String objetivo;
  /// O plano: juntar este total (em dinheiro de hoje). null: a meta é a renda por mês, [rendaAlvoCents].
  final int? totalAlvoCents;
  /// INSS e outras rendas que a pessoa já descontou da renda que quer.
  final int outrasRendasCents;
  final String? planoPrazo; // AAAA-MM
  /// O mês (AAAA-MM) em que o valor do plano foi dito: é de quando é o "dinheiro de hoje" dele.
  final String? planoDesde;
  /// Até este mês (AAAA-MM), sem ele, o app não fala do ritmo dos aportes.
  final String? ritmoQuietoAte;
  static const minTotal = 100000; // R$ 1.000
  const Pessoa(this.id, this.nome, this.rendaAlvoCents, this.diaLembrete, this.lembreteAtivo,
      [this.objetivo = 'ambos', this.totalAlvoCents, this.outrasRendasCents = 0, this.planoPrazo, this.planoDesde, this.ritmoQuietoAte]);
  double get rendaAlvo => rendaAlvoCents / 100;
  bool get porTotal => totalAlvoCents != null;
  factory Pessoa.fromJson(Map<String, dynamic> j) => Pessoa(
        j['id'] as int,
        j['nome'] as String,
        (j['renda_alvo_centavos'] as num?)?.toInt() ?? 500000,
        (j['dia_lembrete'] as num?)?.toInt() ?? 5,
        j['lembrete_ativo'] == true,
        (j['objetivo'] as String?) ?? 'ambos',
        j['total_alvo_centavos'] as int?,
        (j['outras_rendas_centavos'] as int?) ?? 0,
        j['plano_prazo'] as String?,
        j['plano_desde'] as String?,
        j['ritmo_quieto_ate'] as String?,
      );
}

/// Lei 15.588/2026, arts. 36 e 38: LCI e LCA emitidas a partir desta data pagam 5% sobre o rendimento, em qualquer prazo.
/// As emitidas e pagas antes continuam isentas, mesmo se forem compradas de outra pessoa depois.
const lciPagaDesde = '2027-01-01';
const irLci = 0.05;

class Titulo {
  final int id;
  final String nome, produto, indexador;
  final double? taxa;
  final String? instituicao, vencimento;
  final int? metaId;
  /// LCI/LCA comprada de outra pessoa (mercado secundário) a partir de 2027, mas emitida até 2026: continua isenta.
  final bool emissaoAntiga;
  /// Quando dá para resgatar o CDB ou a LCI/LCA: [saqueSempre], [saqueNoVencimento] ou a data (AAAA-MM-DD) a partir
  /// da qual está livre. null: a pessoa ainda não disse.
  final String? saque;
  /// Paga juros na conta durante o prazo: 'mensal' ou 'semestral'. null: só no resgate ou no vencimento.
  final String? juros;
  const Titulo({
    required this.id,
    required this.nome,
    required this.produto,
    required this.indexador,
    this.taxa,
    this.instituicao,
    this.vencimento,
    this.metaId,
    this.emissaoAntiga = false,
    this.saque,
    this.juros,
  });

  /// Só CDB e LCI/LCA podem ficar presos: o Tesouro é recomprado todo dia útil, e a poupança sai na hora.
  bool get podePrender => podePrenderDe(produto);

  /// Dá para resgatar em [dia]? null: não se sabe.
  bool? livre(String dia) {
    if (!podePrender || (vencimento != null && vencimento!.compareTo(dia) <= 0)) return true;
    return switch (saque) { null => null, saqueSempre => true, saqueNoVencimento => false, final data => data.compareTo(dia) <= 0 };
  }

  /// Para quem está preso: o dia em que fica livre (o vencimento, se vier antes da data marcada).
  String? get livreEm {
    final data = saque == saqueSempre || saque == saqueNoVencimento ? null : saque;
    if (data == null || vencimento == null) return data ?? vencimento;
    return data.compareTo(vencimento!) < 0 ? data : vencimento;
  }

  /// CDB e Tesouro: imposto que cai com o tempo (22,5% a 15%) e IOF nos primeiros 30 dias.
  bool get tabelaRegressiva => irFixo('') == null;

  /// O imposto que não depende do prazo, para o dinheiro aplicado em [data]: 0 (isento) ou 5%. null: tabela regressiva.
  double? irFixo(String data) => irFixoDe(produto, data, emissaoAntiga: emissaoAntiga);

  /// Garantido pelo FGC (até R$ 250 mil por banco): CDB e LCI/LCA. Tesouro é do governo.
  bool get temFgc => produto == 'cdb' || produto == 'lci_lca' || produto == 'poupanca';

  bool get tesouro => produto.startsWith('tesouro_');

  String get tipoNome => produtos[produto] ?? produto;

  /// "110% do CDI", "IPCA + 6,2%", "12,5% ao ano", "Selic".
  String get rendeComo {
    String n(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2).replaceAll('.', ',');
    final t = taxa ?? 0;
    return switch (indexador) {
      'cdi' => '${n(t)}% do CDI',
      'pre' => '${n(t)}% ao ano',
      'ipca' => 'IPCA + ${n(t)}%',
      'selic' => t == 0 ? 'Selic' : 'Selic + ${n(t)}%',
      _ => 'Regra da poupança',
    };
  }

  factory Titulo.fromJson(Map<String, dynamic> j) => Titulo(
        id: j['id'] as int,
        nome: j['nome'] as String,
        produto: j['produto'] as String,
        indexador: j['indexador'] as String,
        taxa: (j['taxa'] as num?)?.toDouble(),
        instituicao: j['instituicao'] as String?,
        vencimento: j['vencimento'] as String?,
        metaId: j['meta_id'] as int?,
        emissaoAntiga: j['emissao_antiga'] == true,
        saque: j['saque'] as String?,
        juros: j['juros'] as String?,
      );
}

/// De quanto em quanto tempo cada tipo pode pagar juros. O Tesouro IPCA+ e o Prefixado têm a versão com juros semestrais.
List<String> jurosDe(String produto) => switch (produto) {
      'cdb' || 'lci_lca' => const ['mensal', 'semestral'],
      'tesouro_ipca' || 'tesouro_pre' => const ['semestral'],
      _ => const [],
    };

const saqueSempre = 'sempre', saqueNoVencimento = 'vencimento';
bool podePrenderDe(String produto) => produto == 'cdb' || produto == 'lci_lca';

double? irFixoDe(String produto, String data, {bool emissaoAntiga = false}) => switch (produto) {
      'poupanca' => 0,
      'lci_lca' => emissaoAntiga || data.compareTo(lciPagaDesde) < 0 ? 0 : irLci,
      _ => null,
    };

/// Aplicação, resgate ou saldo informado (o saldo do extrato corrige a conta a partir daquela data).
class Mov {
  final int id, tituloId;
  final String data, tipo;
  final int cents;
  final String origem;
  /// O valor já passou pela conferência (ao digitar, ou a pessoa disse que está certo). Registros de versões antigas não têm.
  final bool conferido;
  /// Resgate de tudo: o título fica zerado, mesmo que o banco tenha pago um pouco mais ou menos que a estimativa.
  final bool tudo;
  const Mov(this.id, this.tituloId, this.data, this.tipo, this.cents, [this.origem = 'manual', this.conferido = false, this.tudo = false]);
  double get valor => cents / 100;
  factory Mov.fromJson(Map<String, dynamic> j) =>
      Mov(j['id'] as int, j['titulo_id'] as int, j['data'] as String, j['tipo'] as String, (j['valor_centavos'] as num).toInt(), (j['origem'] as String?) ?? 'manual', j['conferido'] == true, j['tudo'] == true);
}

class Meta {
  final int id;
  final String nome;
  final int alvoCents;
  final String? prazo; // AAAA-MM
  final bool conferido; // como em [Mov.conferido]
  const Meta(this.id, this.nome, this.alvoCents, this.prazo, [this.conferido = false]);
  double get alvo => alvoCents / 100;
  factory Meta.fromJson(Map<String, dynamic> j) => Meta(j['id'] as int, j['nome'] as String, (j['alvo_centavos'] as num).toInt(), j['prazo'] as String?, j['conferido'] == true);
}

/// Aniversário de uma pessoa querida. Só o dia e o mês: a idade não interessa ao app.
class Aniversario {
  final int id;
  final String nome, dia; // MM-DD
  final bool lembrar;
  final int? presenteCents, metaId; // a meta criada para o presente
  const Aniversario(this.id, this.nome, this.dia, {this.lembrar = true, this.presenteCents, this.metaId});
  factory Aniversario.fromJson(Map<String, dynamic> j) => Aniversario(j['id'] as int, j['nome'] as String, j['dia'] as String,
      lembrar: j['lembrar'] == true, presenteCents: (j['presente_centavos'] as num?)?.toInt(), metaId: j['meta_id'] as int?);

  /// O próximo aniversário a partir de [hoje] (hoje, se for o dia), em AAAA-MM-DD.
  String proximo(String hoje) => proximoAniversario(dia, hoje);
}

/// 29 de fevereiro é lembrado no dia 28 nos anos que não têm o 29.
String proximoAniversario(String dia, String hoje) {
  String em(int ano) {
    final bissexto = ano % 4 == 0 && (ano % 100 != 0 || ano % 400 == 0);
    return '${ano.toString().padLeft(4, '0')}-${dia == '02-29' && !bissexto ? '02-28' : dia}';
  }

  final ano = int.parse(hoje.substring(0, 4)), d = em(ano);
  return d.compareTo(hoje) >= 0 ? d : em(ano + 1);
}

/// Quem orienta a pessoa. O app não dá acesso a ninguém: monta um relatório, e a pessoa envia quando quiser.
class Consultor {
  static const intervalos = {0, 1, 3, 6, 12};
  static const maxPerguntas = 600;
  final String nome, perguntas;
  /// [valores]: o relatório mostra reais; senão, só percentuais. [metas]: inclui as metas.
  final bool valores, metas;
  final int cada; // de quantos em quantos meses lembrar (0: não lembrar)
  final String desde; // quando o acompanhamento começou
  final String? ultimo, anterior; // os dois últimos dias em que um relatório foi preparado
  const Consultor(this.nome, {this.perguntas = '', this.valores = true, this.metas = true, this.cada = 3, required this.desde, this.ultimo, this.anterior});
  factory Consultor.fromJson(Map<String, dynamic> j) => Consultor(j['nome'] as String,
      perguntas: j['perguntas'] as String,
      valores: j['valores'] == true,
      metas: j['metas'] == true,
      cada: j['cada'] as int,
      desde: j['desde'] as String,
      ultimo: j['ultimo'] as String?,
      anterior: j['anterior'] as String?);

  /// O dia de mandar o próximo relatório (AAAA-MM-DD). null: sem lembrete.
  String? get proximo {
    if (cada == 0) return null;
    final base = ultimo ?? desde, ym = addMonths(base.substring(0, 7), cada);
    final fim = monthEnd(ym), d = '$ym${base.substring(7)}';
    return d.compareTo(fim) > 0 ? fim : d; // 31 de janeiro + 1 mês = 28 de fevereiro
  }

  bool naHora(String hoje) => proximo != null && proximo!.compareTo(hoje) <= 0;

  /// Desde quando contar os movimentos. Preparar o relatório de novo no mesmo dia mostra o mesmo período.
  String inicioDoPeriodo(String hoje) => (ultimo == hoje ? anterior : ultimo) ?? addDays(hoje, -90);
}

/// Selic de um dia útil (% ao dia).
class SelicDay {
  final String date;
  final double rate;
  final bool estimated;
  const SelicDay(this.date, this.rate, [this.estimated = false]);
}

/// O app de um banco no celular: um atalho no Início.
class AppBanco {
  static const max = 8;
  static final _pacote = RegExp(r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$');
  final String pacote, nome; // pacote: o endereço do app no Android (com.banco.app)
  const AppBanco(this.pacote, this.nome);

  /// null se não tiver a forma certa. O nome comprido é cortado.
  static AppBanco? ler(Object? j) {
    if (j is! Map) return null;
    final p = j['pacote'], n = j['nome'];
    if (p is! String || p.length > 200 || !_pacote.hasMatch(p) || n is! String) return null;
    final nome = String.fromCharCodes(n.trim().runes.take(40)).trim();
    return nome.isEmpty ? null : AppBanco(p, nome);
  }

  Map<String, dynamic> toJson() => {'pacote': pacote, 'nome': nome};
}

class AppData {
  final String hoje;
  final Pessoa pessoa;
  final List<Titulo> titulos;
  final List<Mov> movs;
  final List<Meta> metas;
  final List<SelicDay> selic;
  final Map<String, double> ipca; // AAAA-MM -> % no mês
  final List<Aniversario> aniversarios;
  final Consultor? consultor;
  final List<AppBanco>? bancos; // atalhos do Início; null: ainda não escolheu; vazio: não quis
  const AppData({
    required this.hoje,
    required this.pessoa,
    required this.titulos,
    required this.movs,
    required this.metas,
    required this.selic,
    required this.ipca,
    this.aniversarios = const [],
    this.consultor,
    this.bancos,
  });

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
        hoje: j['hoje'] as String,
        pessoa: Pessoa.fromJson(j['pessoa'] as Map<String, dynamic>),
        titulos: [for (final t in j['titulos'] as List) Titulo.fromJson(t as Map<String, dynamic>)],
        movs: [for (final m in j['movimentos'] as List) Mov.fromJson(m as Map<String, dynamic>)],
        metas: [for (final m in j['metas'] as List) Meta.fromJson(m as Map<String, dynamic>)],
        selic: [
          for (final s in j['selic'] as List) SelicDay(s[0] as String, (s[1] as num).toDouble(), s.length > 2 && s[2] == 1),
        ],
        ipca: {for (final i in j['ipca'] as List) i[0] as String: (i[1] as num).toDouble()},
      );

  Meta? meta(int? id) => id == null ? null : metas.where((m) => m.id == id).firstOrNull;
  Titulo? titulo(int id) => titulos.where((t) => t.id == id).firstOrNull;
}
