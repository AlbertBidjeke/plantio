// LCI ou CDB? A pessoa digita as duas taxas e o prazo; o app mostra qual deixa mais no bolso, já sem imposto.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Curves;

import '../calc.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

Future<void> openComparar(BuildContext context, AppState s) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => CompararPage(curves: s.carteira!.curves, hoje: s.data!.hoje)));

class CompararPage extends StatefulWidget {
  final Curves curves;
  final String hoje;
  const CompararPage({super.key, required this.curves, required this.hoje});
  @override
  State<CompararPage> createState() => _CompararPageState();
}

class _Lado {
  final String produto, nome;
  String indexador = 'cdi';
  final TextEditingController taxa;
  _Lado(this.produto, this.nome, String inicial) : taxa = TextEditingController(text: inicial);
}

class _CompararPageState extends State<CompararPage> {
  final _lci = _Lado('lci_lca', 'LCI ou LCA', '90'), _cdb = _Lado('cdb', 'CDB', '110');
  final _valor = TextEditingController(text: '10.000');
  int _meses = 24;
  bool _em2027 = false;

  bool get _ja2027 => widget.hoje.compareTo(lciPagaDesde) >= 0;
  String get _data => !_ja2027 && _em2027 ? lciPagaDesde : widget.hoje;

  @override
  void dispose() {
    _lci.taxa.dispose();
    _cdb.taxa.dispose();
    _valor.dispose();
    super.dispose();
  }

  double? _liquido(_Lado x, double valor) {
    final t = parseRate(x.taxa.text);
    final ok = t != null && (switch (x.indexador) { 'cdi' => t >= 1 && t <= 300, 'pre' => t > 0 && t <= 60, _ => t >= 0 && t <= 30 });
    return ok ? liquidoNoFim(widget.curves, valor: valor, produto: x.produto, indexador: x.indexador, taxa: t, meses: _meses, data: _data) : null;
  }

  Widget _campo(_Lado x) => Box(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(x.nome, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta)),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'cdi', label: Text('% do CDI')),
              ButtonSegment(value: 'pre', label: Text('Fixa')),
              ButtonSegment(value: 'ipca', label: Text('IPCA +')),
            ],
            selected: {x.indexador},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() {
              x.indexador = v.first;
              x.taxa.clear();
            }),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: x.taxa,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(6)],
            style: const TextStyle(fontSize: 20),
            decoration: InputDecoration(labelText: 'Taxa ${x.nome == 'CDB' ? 'do CDB' : 'da LCI ou LCA'}', suffixText: x.indexador == 'cdi' ? '% do CDI' : '% ao ano'),
            onChanged: (_) => setState(() {}),
          ),
        ]),
      );

  Widget _resultado() {
    final cents = parseCents(_valor.text);
    final valor = cents == null || cents <= 0 ? null : cents / 100;
    final a = valor == null ? null : _liquido(_lci, valor), b = valor == null ? null : _liquido(_cdb, valor);
    const branco = TextStyle(fontSize: 17, color: Colors.white);
    if (valor == null || a == null || b == null) {
      return const Text('Preencha o valor e as duas taxas para comparar.', style: branco);
    }
    final dif = (a - b).abs();
    // menos de R$ 1 a cada mil: na prática, dá na mesma
    final empate = dif < valor * 0.001;
    final empata = cdiQueEmpata(widget.curves, valor: valor, liquido: a, meses: _meses, data: _data);
    Widget linha(String nome, double v, bool ganha) => Padding(
          padding: const EdgeInsets.only(top: 8),
          // com letra grande, o valor desce para a linha de baixo
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, children: [
            Text(nome, style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: ganha ? FontWeight.w700 : FontWeight.w400)),
            Text('+ ${money(v - valor, always: true)}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ganha ? P.douradoClaro : Colors.white)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
        empate ? 'Dá quase na mesma' : '${a > b ? 'A LCI ou LCA' : 'O CDB'} deixa ${money(dif, always: true)} a mais',
        style: const TextStyle(fontFamily: serif, fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white),
      ),
      const SizedBox(height: 4),
      const Text('Quanto rende até o fim, já sem imposto:', style: TextStyle(fontSize: 16, color: P.azulClaro)),
      linha('LCI ou LCA', a, !empate && a > b),
      linha('CDB', b, !empate && b > a),
      if (empata != null) ...[
        const SizedBox(height: 12),
        Text('Para empatar com essa LCI, um CDB precisa pagar ${plainNumber((empata * 10).round() / 10)}% do CDI.', style: branco),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('LCI ou CDB?')),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
            _campo(_lci),
            const SizedBox(height: 12),
            _campo(_cdb),
            const SizedBox(height: 20),
            const Text('Por quanto tempo?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (m, nome) in const [(6, '6 meses'), (12, '1 ano'), (24, '2 anos'), (36, '3 anos'), (60, '5 anos')])
                ChoiceChip(
                  label: Text(nome, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _meses == m ? Colors.white : P.tinta)),
                  selected: _meses == m,
                  selectedColor: P.marinho,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _meses = m),
                ),
            ]),
            const SizedBox(height: 18),
            MoneyField(controller: _valor, label: 'Quanto vai aplicar?', onChanged: (_) => setState(() {})),
            if (!_ja2027)
              SwitchListTile(
                contentPadding: const EdgeInsets.only(top: 8),
                value: _em2027,
                onChanged: (v) => setState(() => _em2027 = v),
                title: const Text('Vou aplicar em 2027', style: TextStyle(fontSize: 18)),
                subtitle: const Text('A LCI e a LCA novas passam a pagar 5% de imposto.', style: TextStyle(fontSize: 15)),
              ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: P.marinho, borderRadius: BorderRadius.circular(20)),
              child: _resultado(),
            ),
            const SizedBox(height: 14),
            const Text(
              'Conta feita com a Selic e a inflação de hoje, que mudam com o tempo. O prazo, o banco e o limite do FGC também contam na escolha.',
              style: TextStyle(fontSize: 15, color: P.apagado),
            ),
          ]),
        ),
      );
}
