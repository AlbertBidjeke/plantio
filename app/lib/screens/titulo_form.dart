// Os campos de um título (tipo, como rende, taxa, vencimento, banco, nome e meta), usados ao criar e ao editar.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../conferencia.dart';
import '../format.dart';
import '../model.dart';
import '../theme.dart';
import '../widgets.dart';

/// O que a pessoa preencheu de um título.
class TituloDraft {
  String produto = 'cdb';
  String indexador = 'cdi';
  final taxa = TextEditingController(); // vazia: uma taxa que ninguém digitou passaria despercebida
  final banco = TextEditingController();
  final nome = TextEditingController();
  String? vencimento;
  int? metaId;
  bool emissaoAntiga = false; // LCI/LCA de 2026 comprada de outra pessoa
  bool nomeEditado = false;
  String? saque; // null (não sei), saqueSempre, saqueNoVencimento ou 'data' (a partir de [saqueDe])
  String? saqueDe;
  String? juros; // null (só no fim), 'mensal' ou 'semestral'

  TituloDraft();

  void leSaque(String? x) {
    final fixo = x == null || x == saqueSempre || x == saqueNoVencimento;
    saque = fixo ? x : 'data';
    saqueDe = fixo ? null : x;
  }

  factory TituloDraft.of(Titulo t) {
    final d = TituloDraft()
      ..produto = t.produto
      ..indexador = t.indexador
      ..vencimento = t.vencimento
      ..metaId = t.metaId
      ..emissaoAntiga = t.emissaoAntiga
      ..nomeEditado = true
      ..juros = t.juros
      ..leSaque(t.saque);
    d.taxa.text = t.taxa == null ? '' : t.taxa!.toStringAsFixed(t.taxa == t.taxa!.roundToDouble() ? 0 : 2).replaceAll('.', ',');
    d.banco.text = t.instituicao ?? '';
    d.nome.text = t.nome;
    return d;
  }

  bool get tesouro => produto.startsWith('tesouro_');
  bool get precisaTaxa => indexador != 'poupanca' && indexador != 'selic';
  /// O Tesouro Reserva não tem data para resgatar: o vencimento é opcional (e a poupança antiga não tem).
  bool get precisaVencimento => produto != 'poupanca' && produto != 'tesouro_reserva';

  String get taxaLabel => switch (indexador) {
        'cdi' => 'Quantos % do CDI?',
        'pre' => 'Taxa fixa (% ao ano)',
        'ipca' => 'IPCA + quantos % ao ano?',
        _ => 'Taxa',
      };

  String get taxaHelper => switch (indexador) {
        'cdi' => 'Ex.: 110 para 110% do CDI. Está no comprovante da aplicação.',
        'pre' => 'Ex.: 12,5 para 12,5% ao ano.',
        'ipca' => 'Ex.: 6,2 para IPCA + 6,2%.',
        _ => '',
      };

  /// Os juros durante o prazo, se este tipo de título puder pagar assim.
  String? get jurosPagos => jurosDe(produto).contains(juros) ? juros : null;

  /// Nome sugerido: "CDB Banco Azul 2030", "Tesouro IPCA+ 2035".
  String sugestao() {
    final ano = vencimento?.substring(0, 4) ?? '';
    final b = banco.text.trim();
    return [produtos[produto] ?? '', if (tesouro && jurosPagos != null) 'com juros', if (!tesouro && b.isNotEmpty) b, ano].where((x) => x.isNotEmpty).join(' ');
  }

  /// Confere os campos; devolve a mensagem do primeiro problema, ou null se está tudo certo.
  String? erro() {
    if (precisaTaxa) {
      final t = parseRate(taxa.text);
      if (t == null) return 'Preencha a taxa do título.';
      if (indexador == 'cdi' && (t < 1 || t > 300)) return 'A taxa em % do CDI costuma ficar entre 80 e 150.';
      if (indexador == 'pre' && (t <= 0 || t > 60)) return 'Confira a taxa ao ano.';
      if (indexador == 'ipca' && (t < -5 || t > 30)) return 'Confira a taxa acima do IPCA.';
    }
    if (precisaVencimento && vencimento == null) return 'Escolha a data de vencimento.';
    if (podePrenderDe(produto) && saque == 'data' && saqueDe == null) return 'Escolha a partir de quando dá para resgatar.';
    if ((nome.text.trim().isEmpty ? sugestao() : nome.text.trim()).isEmpty) return 'Dê um nome ao título.';
    if (produto == 'cdb' || produto == 'lci_lca') {
      if (banco.text.trim().isEmpty) return 'Diga o banco: é ele que conta para a garantia do FGC.';
    }
    return null;
  }

  Map<String, Object?> toJson() => {
        'nome': (nome.text.trim().isEmpty ? sugestao() : nome.text.trim()),
        'produto': produto,
        'indexador': indexador,
        'taxa': precisaTaxa ? parseRate(taxa.text) : (indexador == 'selic' ? 0 : null),
        'instituicao': banco.text.trim().isEmpty ? null : banco.text.trim(),
        'vencimento': precisaVencimento ? vencimento : null,
        'meta_id': metaId,
        'emissao_antiga': produto == 'lci_lca' && emissaoAntiga,
        'juros': jurosPagos,
        'saque': podePrenderDe(produto) ? (saque == 'data' ? saqueDe : saque) : null,
      };

  void dispose() {
    taxa.dispose();
    banco.dispose();
    nome.dispose();
  }
}

class TituloForm extends StatefulWidget {
  final TituloDraft draft;
  final List<Meta> metas;
  final String hoje;
  /// Meta da Selic de hoje, ao ano (0,1375): os atalhos da taxa fixa ficam em volta dela.
  final double? selicMeta;
  /// Avisa a tela de fora a cada mudança (a prévia da renda depende da taxa e do tipo).
  final VoidCallback? onChanged;
  /// Inflação de 12 meses (0,045). Com ela e a Selic, avisa se a taxa está muito acima do mercado. null: não avisa.
  final double? ipca12m;
  /// Quando o dinheiro foi aplicado (a aplicação mais nova, ao editar): LCI e LCA de 2027 em diante pagam imposto.
  final String? aplicadoEm;
  /// O título já tem resgates registrados: se algum era de juros, passaria a contar duas vezes.
  final bool temResgate;
  /// Título novo: só o essencial à vista; o resto fica em "Mais detalhes".
  final bool curto;
  const TituloForm({super.key, required this.draft, required this.metas, required this.hoje, this.selicMeta, this.ipca12m, this.aplicadoEm, this.temResgate = false, this.curto = false, this.onChanged});
  @override
  State<TituloForm> createState() => _TituloFormState();
}

class _TituloFormState extends State<TituloForm> {
  TituloDraft get d => widget.draft;
  late bool _mais = !widget.curto;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    widget.onChanged?.call();
  }

  void _produto(String p) => setState(() {
        d.produto = p;
        final ok = indexadoresDe[p]!;
        if (!ok.contains(d.indexador)) {
          d.indexador = ok.first;
          d.taxa.clear();
        }
        _nome();
      });

  /// Taxas comuns para o tipo escolhido; a fixa acompanha a meta da Selic de hoje.
  /// LCI/LCA não paga imposto e por isso rende menos no contrato: as faixas dela são mais baixas.
  List<(String, String)> _atalhosTaxa() {
    final isento = d.produto == 'lci_lca';
    final List<double> v = switch (d.indexador) {
      'cdi' => isento ? [85, 88, 90, 92, 95, 100] : [90, 95, 100, 105, 110, 120],
      'ipca' => isento ? [4, 4.5, 5, 5.5, 6, 6.5] : [5, 5.5, 6, 6.5, 7, 7.5],
      _ => () {
          final base = ((widget.selicMeta ?? 0.12) * 100).round();
          final de = isento ? -4 : -2;
          return [for (var i = de; i <= de + 4; i++) (base + i).toDouble()];
        }(),
    };
    return [
      for (final x in v)
        (switch (d.indexador) { 'cdi' => '${plainNumber(x)}%', 'ipca' => '+${plainNumber(x)}%', _ => '${plainNumber(x)}%' }, plainNumber(x)),
    ];
  }

  /// Na hora de registrar: a taxa está muito acima do que se costuma ver?
  Widget? _avisoTaxa() {
    final selic = widget.selicMeta, ipca = widget.ipca12m;
    if (selic == null || ipca == null) return null;
    final a = taxaAlta(d.produto, d.indexador, parseRate(d.taxa.text), selicMeta: selic, ipca12m: ipca);
    if (a == null) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: P.avisoFundo, border: Border.all(color: a.suspeita ? P.vermelho : P.avisoBorda), borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded, size: 28, color: a.suspeita ? P.vermelho : P.douradoTexto),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.suspeita ? 'Esta taxa não parece real' : 'Taxa bem acima do comum', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
              const SizedBox(height: 4),
              Text(
                a.suspeita
                    ? 'Confira se digitou certo. Se foi isso mesmo que ofereceram, desconfie: pode ser golpe.'
                    : 'Juros altos são o preço do risco. Fique bem abaixo do limite do FGC neste banco e use só dinheiro que pode esperar.',
                style: const TextStyle(fontSize: 16, color: P.texto),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  void _nome() {
    if (!d.nomeEditado) d.nome.text = d.sugestao();
  }

  @override
  Widget build(BuildContext context) {
    final idx = indexadoresDe[d.produto]!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Que tipo de título?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in {...produtosNaTela, if (d.produto == 'poupanca') 'poupanca': 'Poupança'}.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: d.produto == e.key,
            onSelected: (_) => _produto(e.key),
            selectedColor: P.marinho,
            labelStyle: TextStyle(fontSize: 17, color: d.produto == e.key ? Colors.white : P.tinta, fontWeight: FontWeight.w600),
            showCheckmark: false,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          ),
      ]),
      if (idx.length > 1) ...[
        const SizedBox(height: 18),
        const Text('Como ele rende?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: [
            for (final i in idx) ButtonSegment(value: i, label: Text(i == 'cdi' ? '% do CDI' : (i == 'pre' ? 'Fixa' : 'IPCA +'), style: const TextStyle(fontSize: 17))),
          ],
          selected: {d.indexador},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() {
            d.indexador = v.first;
            d.taxa.clear();
          }),
        ),
      ],
      if (d.precisaTaxa) ...[
        const SizedBox(height: 18),
        TextField(
          controller: d.taxa,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]')), LengthLimitingTextInputFormatter(7)],
          style: const TextStyle(fontSize: 20),
          decoration: InputDecoration(labelText: d.taxaLabel, suffixText: d.indexador == 'cdi' ? '% do CDI' : '% ao ano', helperText: d.taxaHelper, helperMaxLines: 2),
          onChanged: (_) => setState(() {}),
        ),
        QuickValues(controller: d.taxa, options: _atalhosTaxa(), onPicked: () => setState(() {})),
        ?_avisoTaxa(),
      ],
      if (d.produto == 'lci_lca' && (widget.aplicadoEm ?? '').compareTo(lciPagaDesde) >= 0) ...[
        const SizedBox(height: 14),
        const Text('LCI e LCA emitidas a partir de 2027 pagam 5% de imposto sobre o rendimento.', style: TextStyle(fontSize: 16, color: P.apagado)),
      ],
      if (d.produto == 'tesouro_reserva')
        const Padding(
          padding: EdgeInsets.only(top: 14),
          child: Text(
              'O Tesouro Reserva rende 100% da Selic do dia e pode ser resgatado a qualquer hora, até pelo Pix. '
              'O valor não oscila e paga imposto de renda como os outros títulos do Tesouro.',
              style: TextStyle(fontSize: 16, color: P.apagado)),
        )
      else if (d.indexador == 'selic')
        const Padding(
          padding: EdgeInsets.only(top: 14),
          child: Text('O Tesouro Selic rende a taxa Selic do dia, que o app busca sozinho no Banco Central.', style: TextStyle(fontSize: 16, color: P.apagado)),
        ),
      if (d.indexador == 'poupanca')
        const Padding(
          padding: EdgeInsets.only(top: 14),
          child: Text('A poupança rende 0,5% ao mês (ou 70% da Selic, quando ela está em 8,5% ou menos) e não paga imposto.',
              style: TextStyle(fontSize: 16, color: P.apagado)),
        ),
      if (d.precisaVencimento) ...[
        const SizedBox(height: 18),
        DateField(
          label: 'Vence em',
          typed: true,
          value: d.vencimento,
          first: '2000-01-01',
          last: '2090-12-31',
          onChanged: (v) => setState(() {
            d.vencimento = v;
            _nome();
          }),
        ),
      ],
      if (!d.tesouro) ..._banco(),
      if (widget.curto) ...[
        const SizedBox(height: 14),
        InkWell(
          onTap: () => setState(() => _mais = !_mais),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Mais detalhes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.douradoTexto)),
                  if (!_mais) Text(_resumo(), style: const TextStyle(fontSize: 16, color: P.apagado)),
                ]),
              ),
              Icon(_mais ? Icons.expand_less : Icons.expand_more, size: 30, color: P.douradoTexto),
            ]),
          ),
        ),
      ],
      if (_mais) ..._detalhes(),
    ]);
  }

  /// O que vale enquanto a pessoa não abre os detalhes.
  String _resumo() => [
        d.nome.text.trim().isEmpty ? d.sugestao() : d.nome.text.trim(),
        if (jurosDe(d.produto).isNotEmpty) switch (d.jurosPagos) { 'mensal' => 'juros todo mês', 'semestral' => 'juros a cada seis meses', _ => 'juros só no fim' },
        if (podePrenderDe(d.produto))
          switch (d.saque) {
            null => 'resgate: não sei quando',
            saqueSempre => 'resgate em qualquer dia',
            saqueNoVencimento => 'resgate só no vencimento',
            _ => d.saqueDe == null ? 'resgate depois de uma data' : 'resgate a partir de ${dateBr(d.saqueDe!)}',
          },
        'para: ${widget.metas.where((m) => m.id == d.metaId).firstOrNull?.nome ?? 'renda mensal'}',
      ].join(' · ');

  List<Widget> _banco() => [
      const SizedBox(height: 18),
      TextField(
        controller: d.banco,
        textCapitalization: TextCapitalization.words,
        style: const TextStyle(fontSize: 20),
        inputFormatters: [LengthLimitingTextInputFormatter(60)],
        decoration: InputDecoration(
          labelText: d.tesouro ? 'Corretora (opcional)' : 'Banco',
          helperText: d.tesouro ? 'O Tesouro é garantido pelo governo.' : 'Quem emitiu o título. Conta para a garantia do FGC.',
          helperMaxLines: 2,
        ),
        onChanged: (_) => setState(_nome),
      ),
      ];

  List<Widget> _detalhes() => [
        if (d.produto == 'lci_lca' && (widget.aplicadoEm ?? '').compareTo(lciPagaDesde) >= 0)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: d.emissaoAntiga,
          onChanged: (v) => setState(() => d.emissaoAntiga = v),
          title: const Text('Foi emitida até 2026', style: TextStyle(fontSize: 18)),
          subtitle: const Text('Só se você comprou de outra pessoa, pela corretora. Essa continua sem imposto.', style: TextStyle(fontSize: 15)),
        ),
      if (jurosDe(d.produto) case final opcoes when opcoes.isNotEmpty) ...[
        const SizedBox(height: 18),
        const Text('Quando ele paga os juros?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          d.tesouro ? 'Os que caem na conta têm "com juros semestrais" no nome.' : 'A maioria paga tudo no fim. Na dúvida, deixe assim.',
          style: const TextStyle(fontSize: 16, color: P.apagado),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, nome) in [(null, 'Só no fim'), if (opcoes.contains('mensal')) ('mensal', 'Todo mês'), ('semestral', 'A cada seis meses')])
            ChoiceChip(
              label: Text(nome),
              selected: d.jurosPagos == v,
              onSelected: (_) => setState(() {
                d.juros = v;
                _nome();
              }),
              selectedColor: P.marinho,
              labelStyle: TextStyle(fontSize: 17, color: d.jurosPagos == v ? Colors.white : P.tinta, fontWeight: FontWeight.w600),
              showCheckmark: false,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            ),
        ]),
        if (d.jurosPagos != null) ...[
          const SizedBox(height: 10),
          Text(
            'Esses juros caem na sua conta. O app calcula cada pagamento sozinho: não precisa registrar.'
            '${widget.temResgate ? ' Se você já registrou juros como resgate, apague esses registros para não contar duas vezes.' : ''}',
            style: const TextStyle(fontSize: 16, color: P.texto),
          ),
        ],
      ],
      if (podePrenderDe(d.produto)) ...[
        const SizedBox(height: 18),
        const Text('Quando dá para resgatar?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text('No comprovante, procure "liquidez" ou "carência".', style: TextStyle(fontSize: 16, color: P.apagado)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, nome) in const [(saqueSempre, 'Qualquer dia'), (saqueNoVencimento, 'Só no vencimento'), ('data', 'Depois de uma data'), (null, 'Não sei')])
            ChoiceChip(
              label: Text(nome),
              selected: d.saque == v,
              onSelected: (_) => setState(() => d.saque = v),
              selectedColor: P.marinho,
              labelStyle: TextStyle(fontSize: 17, color: d.saque == v ? Colors.white : P.tinta, fontWeight: FontWeight.w600),
              showCheckmark: false,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            ),
        ]),
        if (d.saque == 'data') ...[
          const SizedBox(height: 14),
          DateField(label: 'Livre a partir de', typed: true, value: d.saqueDe, first: '2000-01-01', last: '2090-12-31', onChanged: (v) => setState(() => d.saqueDe = v)),
        ],
      ],
      if (d.tesouro) ..._banco(),
      const SizedBox(height: 18),
      TextField(
        controller: d.nome,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(fontSize: 20),
        inputFormatters: [LengthLimitingTextInputFormatter(60)],
        decoration: const InputDecoration(labelText: 'Nome do título', helperText: 'Como ele vai aparecer na carteira.'),
        onChanged: (_) => setState(() => d.nomeEditado = true),
      ),
      const SizedBox(height: 22),
      const Text('Para qual objetivo?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      RadioGroup<int?>(
        groupValue: d.metaId,
        onChanged: (v) => setState(() => d.metaId = v),
        child: Column(children: [
          const RadioListTile<int?>(value: null, title: Text('Renda mensal (aposentadoria)')),
          for (final m in widget.metas) RadioListTile<int?>(value: m.id, title: Text(m.nome)),
        ]),
      ),
      ];
}

