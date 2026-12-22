// Acha no texto de um comprovante o que o aporte precisa: valor, data, tipo, taxa, vencimento e banco.
// Na dúvida deixa em branco: a pessoa preenche. Um campo vazio é visto na hora; um número errado, não.

import 'format.dart';
import 'model.dart';

class Comprovante {
  final int? cents;
  final String? data, produto, indexador, vencimento, banco;
  final String? saque; // quando dá para resgatar (ver Titulo.saque)
  final String? juros; // paga juros durante o prazo (ver Titulo.juros)
  final double? taxa;
  /// O ano no nome do Tesouro ("Tesouro IPCA+ 2035"), quando a data do vencimento não aparece.
  final String? ano;
  /// Parece um resgate, não uma aplicação.
  final bool resgate;
  /// O texto lido, para aprender com a correção da pessoa. Só na memória: nunca é gravado.
  final String texto;
  /// Os campos achados por uma correção anterior (ver aprendizado.dart).
  final Set<String> aprendidos;
  const Comprovante({this.cents, this.data, this.produto, this.indexador, this.taxa, this.vencimento, this.banco, this.saque, this.juros, this.ano, this.resgate = false, this.texto = '', this.aprendidos = const {}});

  Comprovante com({int? cents, String? data, String? indexador, double? taxa, String? vencimento, String? banco, required Set<String> aprendidos}) => Comprovante(
        cents: cents ?? this.cents,
        data: data ?? this.data,
        produto: produto,
        indexador: indexador ?? this.indexador,
        taxa: taxa ?? this.taxa,
        vencimento: vencimento ?? this.vencimento,
        banco: banco ?? this.banco,
        saque: saque,
        juros: juros,
        ano: ano,
        resgate: resgate,
        texto: texto,
        aprendidos: aprendidos,
      );

  bool get vazio => cents == null && produto == null;
}

const _acentos = {'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'é': 'e', 'ê': 'e', 'í': 'i', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ú': 'u', 'ü': 'u', 'ç': 'c'};

/// Minúsculas e sem acento, do mesmo tamanho do original (para poder voltar a ele).
String semAcento(String s) => s.toLowerCase().replaceAllMapped(RegExp('[áàâãéêíóôõúüç]'), (m) => _acentos[m[0]]!);

/// Bancos que emitem CDB, LCI e LCA: como aparecem no papel e o nome curto.
final _bancos = <RegExp, String>{
  RegExp(r'\bitau\b'): 'Itaú',
  RegExp(r'\bbradesco\b'): 'Bradesco',
  RegExp(r'\bsantander\b'): 'Santander',
  RegExp(r'\bbanco do brasil\b'): 'Banco do Brasil',
  RegExp(r'\bcaixa economica\b'): 'Caixa',
  RegExp(r'\b(nubank|nu financeira|nu pagamentos)\b'): 'Nubank',
  RegExp(r'\bbanco inter\b'): 'Banco Inter',
  RegExp(r'\bc6\b'): 'C6 Bank',
  RegExp(r'\bbtg\b'): 'BTG Pactual',
  RegExp(r'\bbanco xp\b'): 'Banco XP',
  RegExp(r'\bsofisa\b'): 'Sofisa',
  RegExp(r'\bdaycoval\b'): 'Daycoval',
  RegExp(r'\bbanco pan\b'): 'Banco Pan',
  RegExp(r'\bbmg\b'): 'BMG',
  RegExp(r'\bbanco abc\b'): 'Banco ABC',
  RegExp(r'\bsafra\b'): 'Safra',
  RegExp(r'\bsicoob\b'): 'Sicoob',
  RegExp(r'\bsicredi\b'): 'Sicredi',
  RegExp(r'\bbanrisul\b'): 'Banrisul',
  RegExp(r'\bpicpay\b'): 'PicPay',
  RegExp(r'\bmercado pago\b'): 'Mercado Pago',
  RegExp(r'\bpagbank\b'): 'PagBank',
  RegExp(r'\bagibank\b'): 'Agibank',
  RegExp(r'\bbanco pine\b'): 'Banco Pine',
  RegExp(r'\brodobens\b'): 'Rodobens',
};

final _tipos = <RegExp, String>{
  RegExp(r'tesouro\s+reserva'): 'tesouro_reserva',
  RegExp(r'tesouro\s+selic'): 'tesouro_selic',
  RegExp(r'tesouro\s+ipca'): 'tesouro_ipca',
  RegExp(r'tesouro\s+pre-?\s?fixado'): 'tesouro_pre',
  RegExp(r'\b(cdb|rdb)\b'): 'cdb',
  RegExp(r'\blc[ila1]\b'): 'lci_lca', // o leitor confunde o I de LCI com l ou 1
};

const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
final _dataNum = RegExp(r'(?<!\d)(\d{2})\s?[/.-]\s?(\d{2})\s?[/.-]\s?(\d{4}|\d{2})(?!\d)');
final _dataExt = RegExp(r'(?<!\d)(\d{1,2})[ºo]?\s*(?:de\s+|/)?(jan|fev|mar|abr|mai|jun|jul|ago|set|out|nov|dez)[a-z]*\.?,?\s*(?:de\s+|/)?(\d{4})(?!\d)');

/// As linhas do comprovante, como estão no papel (no máximo 400).
List<String> linhasDe(String texto) => [for (final l in texto.replaceAll('\u00A0', ' ').split(RegExp(r'[\r\n]+'))) if (l.trim().isNotEmpty) l.trim()].take(400).toList();

/// Os bancos conhecidos citados num texto já sem acento.
Set<String> bancosEm(String t) => {for (final MapEntry(key: r, value: n) in _bancos.entries) if (r.hasMatch(t)) n};

/// Os valores em reais de uma linha (já sem acento): onde começam e quanto são, em centavos.
List<(int, int)> valoresEm(String l) => [
      for (final m in [..._reais.allMatches(l), if (!l.contains(r'$')) ..._numero.allMatches(l)])
        if (parseCents(m[1]!) case final c? when c > 0) (m.start, c),
    ];

List<String> _datas(String l) => [for (final x in datasEm(l)) x.$2];

/// As datas de uma linha (já sem acento): onde começam e a data em AAAA-MM-DD.
List<(int, String)> datasEm(String l) {
  final out = <(int, String)>[];
  void add(int pos, String d, int m, String a) {
    final iso = parseDateBr('$d/$m/${a.length == 2 ? '20$a' : a}');
    if (iso != null) out.add((pos, iso));
  }

  for (final x in _dataNum.allMatches(l)) {
    add(x.start, x[1]!, int.parse(x[2]!), x[3]!);
  }
  for (final x in _dataExt.allMatches(l)) {
    add(x.start, x[1]!, _meses.indexOf(x[2]!) + 1, x[3]!);
  }
  out.sort((a, b) => a.$1.compareTo(b.$1));
  return out;
}

final _reais = RegExp(r'r\s?\$\s*(\d{1,3}(?:\.\d{3})+(?:,\d{2})?|\d+(?:,\d{2})?)(?![\d,%])');
final _numero = RegExp(r'(?<![\d.,])(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})(?!\s?%|\d)');
final _valorForte = RegExp(r'aplicad|da aplicacao|investid|do investimento|valor total|total da (compra|operacao)|valor da (compra|operacao)|voce (aplicou|investiu|guardou)|valor bruto da');
final _valorNao = RegExp(r'saldo|rendiment|rentabil|\btaxa|\biof\b|imposto|\bir\b|\birrf\b|vencimento|resgate|unitario|\bpu\b|preco|minim|disponivel|tarifa|custodia|limite|estimad|projet|previst|liquido|garanti|\bfgc\b|cotac|corretagem');

/// Lê o texto de um comprovante (uma linha por linha do papel). [hoje] em AAAA-MM-DD.
Comprovante lerComprovante(String texto, {required String hoje}) {
  final originais = linhasDe(texto);
  final ls = [for (final l in originais) semAcento(l)];
  final tudo = ls.join('\n');

  // --- tipo: o que aparece primeiro (o rodapé costuma citar outros) ---
  String? produto;
  var onde = tudo.length + 1;
  for (final MapEntry(key: r, value: p) in _tipos.entries) {
    final m = r.firstMatch(tudo);
    if (m != null && m.start < onde) (produto, onde) = (p, m.start);
  }

  // --- como rende ---
  String? indexador;
  double? taxa;
  void rende(String i, String? n) {
    final t = n == null ? null : parseRate(n);
    if (indexador != null || t == null) return;
    (indexador, taxa) = (i, t);
  }

  final aceitos = produto == null ? null : indexadoresDe[produto];
  bool pode(String i) => aceitos == null || aceitos.contains(i);
  if (pode('ipca')) rende('ipca', RegExp(r'ipca\s*\+?\s*(?:de\s*)?(\d{1,2}(?:[.,]\d{1,4})?)\s*%').firstMatch(tudo)?[1]);
  if (pode('cdi')) rende('cdi', RegExp(r'(?<![\d.,])(\d{2,3}(?:[.,]\d{1,2})?)\s*%\s*(?:do\s+|da\s+)?(?:cdi|di)\b').firstMatch(tudo)?[1]);
  if (pode('pre') && !RegExp(r'\bipca\b').hasMatch(tudo)) {
    rende('pre', RegExp(r'(?<![\d.,+])(\d{1,2}(?:[.,]\d{1,4})?)\s*%\s*(?:a\s?\.?\s?a\b|ao ano)').firstMatch(tudo.replaceAll(RegExp(r'(selic|cdi)\s*\+\s*[\d.,]+\s*%'), ''))?[1]);
  }
  if (indexador == null && aceitos != null && aceitos.length == 1) indexador = aceitos.first;

  // --- valor: o rótulo pode estar na mesma linha ou na de cima ---
  var melhor = 0;
  final achados = <int>{};
  for (final (i, l) in ls.indexed) {
    for (final m in [..._reais.allMatches(l), if (!l.contains(r'$')) ..._numero.allMatches(l)]) {
      final comCifrao = m[0]!.startsWith('r');
      var rotulo = l.substring(0, m.start).trim();
      // sozinho na linha: o rótulo é a linha de cima, se ela for só texto
      if (rotulo.isEmpty && i > 0 && !RegExp(r'\d,\d{2}').hasMatch(ls[i - 1])) rotulo = ls[i - 1];
      if (_valorNao.hasMatch(rotulo) && !_valorForte.hasMatch(rotulo)) continue;
      final nota = _valorForte.hasMatch(rotulo) ? 3 : (rotulo.contains('valor') ? 2 : (comCifrao ? 1 : 0));
      final cents = parseCents(m[1]!);
      if (nota == 0 || cents == null || cents == 0 || nota < melhor) continue;
      if (nota > melhor) achados.clear();
      melhor = nota;
      achados.add(cents);
    }
  }

  // --- datas ---
  String? data, vencimento;
  final carencias = <String>{};
  final passadas = <String>[], futuras = <String>{};
  for (final (i, l) in ls.indexed) {
    for (final d in _datas(l)) {
      final antes = l.substring(0, l.indexOf(RegExp(r'\d')));
      final rotulo = antes.trim().isEmpty && i > 0 && _datas(ls[i - 1]).isEmpty ? ls[i - 1] : antes;
      if (rotulo.contains('carencia')) carencias.add(d);
      if (rotulo.contains('carencia') || rotulo.contains('nascimento')) continue;
      if (RegExp(r'venc').hasMatch(rotulo)) {
        // só vale como vencimento do título se ele ainda vai chegar
        if (d.compareTo(hoje) > 0) vencimento ??= d;
      } else if (d.compareTo(hoje) > 0) {
        futuras.add(d);
      } else if (d.compareTo('2000-01-01') >= 0) {
        if (RegExp(r'aplica|compra|investi|operacao|realizad|efetuad').hasMatch(rotulo)) data ??= d;
        passadas.add(d);
      }
    }
  }
  data ??= passadas.toSet().length == 1 ? passadas.first : null;
  vencimento ??= futuras.length == 1 ? futuras.first : null;

  // --- banco: só importa em CDB, LCI e LCA ---
  String? banco;
  if (produto == null || produto == 'cdb' || produto == 'lci_lca') {
    for (final (i, l) in ls.indexed) {
      final m = RegExp(r'^(?:banco\s+|instituicao\s+)?(?:emissor|emissora)\b(?:\s+do titulo)?\s*:?\s*').firstMatch(l);
      if (m == null) continue;
      var v = originais[i].substring(m.end).trim();
      if (v.isEmpty && i + 1 < originais.length) v = originais[i + 1];
      banco = nomeBanco(v);
      if (banco != null) break;
    }
    if (banco == null) {
      final vistos = bancosEm(tudo);
      if (vistos.length == 1) banco = vistos.first;
    }
  }

  // --- quando dá para resgatar: com carência, só depois dela; se o papel diz as duas coisas, fica em branco ---
  String? saque;
  if (produto == 'cdb' || produto == 'lci_lca') {
    final diaria = RegExp(r'\b(?:liquidez|resgate)\s*:?\s*(?:diari[ao]|imediat[ao]|a qualquer (?:momento|hora|dia|tempo)|d\s?\+\s?[01]\b)').hasMatch(tudo);
    final noFim = RegExp(r'\b(?:liquidez|resgate)\s*:?\s*(?:(?:somente|so|apenas)\s+)?(?:no|ao|em)\s+vencimento|\bsem liquidez\b').hasMatch(tudo);
    if (diaria != noFim) saque = noFim ? saqueNoVencimento : (carencias.isEmpty ? saqueSempre : (carencias.length == 1 ? carencias.first : null));
    if (!diaria && !noFim && carencias.length == 1) saque = carencias.first;
  }

  // --- juros durante o prazo: só quando o papel diz com todas as letras ---
  String? juros;
  if (produto != null) {
    final semestral = RegExp(r'\b(?:juros|cupom|cupons)\s*:?\s*(?:semestra(?:l|is)|a cada (?:6|seis) meses)').hasMatch(tudo);
    final mensal = RegExp(r'\b(?:juros|cupom|cupons)\s*:?\s*mensa(?:l|is)\b').hasMatch(tudo);
    final x = semestral == mensal ? null : (semestral ? 'semestral' : 'mensal');
    if (jurosDe(produto).contains(x)) juros = x;
  }

  final aplicou = RegExp(r'aplica|investi|compra').hasMatch(tudo);
  return Comprovante(
    texto: texto,
    cents: achados.length == 1 ? achados.first : null,
    data: data,
    produto: produto,
    indexador: indexador,
    taxa: taxa,
    vencimento: vencimento,
    banco: banco,
    saque: saque,
    juros: juros,
    ano: RegExp(r'tesouro\s[a-z+\s-]{3,45}(20[2-9]\d)\b').firstMatch(tudo)?[1],
    resgate: RegExp(r'(comprovante|solicitacao|confirmacao) de resgate|resgate (realizado|efetuado|solicitado|concluido)|valor (do resgate|resgatado)|voce resgatou').hasMatch(tudo) ||
        (!aplicou && RegExp(r'^resgate\b', multiLine: true).hasMatch(tudo)),
  );
}

/// O nome do emissor como a pessoa conhece; sem CNPJ, sem "S.A.".
String? nomeBanco(String v) {
  final n = semAcento(v);
  for (final MapEntry(key: r, value: nome) in _bancos.entries) {
    if (r.hasMatch(n)) return nome;
  }
  final limpo = v
      .replaceAll(RegExp(r'\d{2}\.?\d{3}\.?\d{3}/?\d{4}-?\d{2}|cnpj:?|[-–]?\s*\bs\.?/?a\.?(?=\s|$)', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s:–-]+|[\s:,–-]+$'), '');
  return limpo.length < 2 || limpo.length > 40 || RegExp(r'\d{3}').hasMatch(limpo) ? null : limpo;
}

/// O título que a pessoa já tem e é o mesmo do comprovante (null: é um novo, ou não dá para ter certeza).
Titulo? mesmoTitulo(Comprovante c, List<Titulo> abertos) {
  if (c.produto == null) return null;
  final iguais = [
    for (final t in abertos)
      if (t.produto == c.produto &&
          (!t.tesouro || t.juros == c.juros) && // com e sem juros semestrais são títulos diferentes
          (c.vencimento == null || t.vencimento == null || t.vencimento == c.vencimento) &&
          (c.ano == null || t.vencimento == null || t.vencimento!.startsWith(c.ano!)) &&
          (c.taxa == null || t.indexador == c.indexador && t.taxa != null && (t.taxa! - c.taxa!).abs() < 0.005) &&
          (c.banco == null || semAcento(t.instituicao ?? '') == semAcento(c.banco!)))
        t,
  ];
  if (iguais.length != 1) return null;
  // no CDB e na LCI/LCA cada aplicação costuma ser um título: só junta se o vencimento confirmar
  final certo = c.vencimento != null && iguais.single.vencimento == c.vencimento;
  return certo || c.produto == 'tesouro_reserva' || (c.produto!.startsWith('tesouro_') && c.vencimento == null) ? iguais.single : null;
}
