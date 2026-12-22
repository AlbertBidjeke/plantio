// Meu plano: a pessoa diz só o que já sabe (o total que quer juntar ou a renda por mês) e o app calcula o resto,
// já descontando a alta dos preços.

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../carteira.dart';
import '../dates.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

Future<void> openPlano(BuildContext context, AppState s) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => PlanoPage(s)));

/// O que está escrito: na primeira abertura do app e na tela do plano.
class PlanoDraft {
  bool porTotal;
  final total = TextEditingController();
  final renda = TextEditingController();
  final outras = TextEditingController(); // INSS, pensão, aluguel
  bool temOutras = false;
  String? prazo; // AAAA-MM
  PlanoDraft({this.porTotal = true});

  factory PlanoDraft.de(Pessoa p, String hoje) {
    final d = PlanoDraft(porTotal: p.porTotal || p.objetivo == 'metas'); // nunca escolheu: começa pelo total
    if (p.totalAlvoCents case final t?) d.total.text = plainNumber(t / 100);
    if (p.objetivo != 'metas' && !p.porTotal) d.renda.text = plainNumber((p.rendaAlvoCents + p.outrasRendasCents) / 100);
    if (p.outrasRendasCents > 0) {
      d.temOutras = true;
      d.outras.text = plainNumber(p.outrasRendasCents / 100);
    }
    if ((p.planoPrazo ?? '').compareTo(hoje.substring(0, 7)) > 0) d.prazo = p.planoPrazo;
    return d;
  }

  int? get totalCents => porTotal ? parseCents(total.text) : null;
  int get outrasCents => porTotal || !temOutras ? 0 : (parseCents(outras.text) ?? 0);
  int? get rendaCents => porTotal ? null : parseCents(renda.text);

  /// O que falta corrigir, ou null.
  String? confere() {
    if (porTotal) return (totalCents ?? 0) < Pessoa.minTotal ? 'Diga quanto você quer juntar (a partir de R\$ 1.000).' : null;
    if ((rendaCents ?? 0) < 10000) return 'Diga quanto quer por mês (a partir de R\$ 100).';
    if (rendaCents! - outrasCents < 10000) return 'Suas outras rendas já cobrem esse valor. Escolha uma renda maior.';
    return null;
  }

  void dispose() {
    for (final c in [total, renda, outras]) {
      c.dispose();
    }
  }
}

/// A escolha, o valor e, com [carteira], o que aquele valor significa.
class PlanoCampos extends StatelessWidget {
  final PlanoDraft d;
  final Carteira? carteira;
  final VoidCallback onChanged;
  const PlanoCampos(this.d, {super.key, this.carteira, required this.onChanged});

  static const _texto = TextStyle(fontSize: 17, color: P.texto);

  Widget _opcao(bool total, IconData icon, String titulo) {
    final sel = d.porTotal == total;
    return Semantics(
      selected: sel,
      inMutuallyExclusiveGroup: true,
      child: Box(
        color: sel ? P.avisoFundo : Colors.white,
        border: sel ? P.dourado : P.borda,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        onTap: () {
          d.porTotal = total;
          onChanged();
        },
        child: Row(children: [
          Icon(icon, size: 28, color: P.douradoTexto),
          const SizedBox(width: 14),
          Expanded(child: Text(titulo, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta))),
          Icon(sel ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: P.marinho),
        ]),
      ),
    );
  }

  /// O outro lado da conta: do total para a renda, ou da renda para o total.
  String? _traducao() {
    final c = carteira;
    if (c == null || d.confere() != null) return null;
    if (d.porTotal) {
      final t = d.totalCents! / 100, gasto = c.gastoSemPerder(t);
      return '${money0(t, always: true)} rendem uns ${estimado(c.rendaDe(t))} por mês, com as taxas de hoje.'
          '${gasto >= 1 ? ' Gastando até ${estimado(gasto, paraBaixo: true)}, o dinheiro não perde valor.' : ''}';
    }
    final falta = (d.rendaCents! - d.outrasCents) / 100, total = c.totalPara(falta);
    if (total == null) return null;
    return '${d.outrasCents > 0 ? 'Seus investimentos precisam render ${money0(falta, always: true)} por mês. ' : ''}'
        'Para isso, é preciso juntar uns ${estimado(total)}.';
  }

  @override
  Widget build(BuildContext context) {
    final traducao = _traducao();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _opcao(true, Icons.savings_outlined, 'Sei quanto quero juntar'),
      const SizedBox(height: 10),
      _opcao(false, Icons.calendar_month_outlined, 'Sei quanto quero por mês'),
      const SizedBox(height: 20),
      if (d.porTotal) ...[
        MoneyField(key: const ValueKey('total'), controller: d.total, label: 'Quanto quer juntar?', big: true, onChanged: (_) => onChanged()),
        QuickValues(
          controller: d.total,
          options: const [('R\$ 300 mil', '300.000'), ('R\$ 500 mil', '500.000'), ('R\$ 1 milhão', '1.000.000'), ('R\$ 2 milhões', '2.000.000')],
          onPicked: onChanged,
        ),
      ] else ...[
        MoneyField(key: const ValueKey('renda'), controller: d.renda, label: 'Quanto quer por mês?', big: true, onChanged: (_) => onChanged()),
        QuickValues(
          controller: d.renda,
          options: [for (final v in const ['2.000', '3.000', '5.000', '8.000', '10.000']) ('R\$ $v', v)],
          onPicked: onChanged,
        ),
        const SizedBox(height: 4),
        if (d.temOutras) ...[
          const SizedBox(height: 12),
          MoneyField(
            key: const ValueKey('outras'),
            controller: d.outras,
            label: 'INSS e outras rendas',
            helper: 'Por mês. O app desconta: seus investimentos só precisam pagar o resto.',
            onChanged: (_) => onChanged(),
          ),
        ] else
          Align(
            alignment: Alignment.centerLeft,
            child: LinkText('Já tenho INSS ou outra renda', onTap: () {
              d.temOutras = true;
              onChanged();
            }),
          ),
      ],
      if (traducao != null) ...[const SizedBox(height: 14), Text(traducao, style: _texto)],
    ]);
  }
}

/// Um mês e um ano daqui para a frente. Devolve AAAA-MM.
class EscolheMes extends StatefulWidget {
  final String hoje, inicial; // AAAA-MM
  const EscolheMes({super.key, required this.hoje, required this.inicial});
  @override
  State<EscolheMes> createState() => _EscolheMesState();
}

class _EscolheMesState extends State<EscolheMes> {
  late int _mes = int.parse(widget.inicial.substring(5, 7));
  late int _ano = int.parse(widget.inicial.substring(0, 4));

  @override
  Widget build(BuildContext context) {
    final este = int.parse(widget.hoje.substring(0, 4));
    final ym = '$_ano-${_mes.toString().padLeft(2, '0')}';
    final passou = ym.compareTo(widget.hoje) <= 0;
    return AlertDialog(
      scrollable: true,
      title: const Text('Quando quer chegar lá?'),
      content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          key: const ValueKey('mes'),
          isExpanded: true,
          initialValue: _mes,
          decoration: const InputDecoration(labelText: 'Mês'),
          items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(monthName('2000-${m.toString().padLeft(2, '0')}'), style: const TextStyle(fontSize: 18)))],
          onChanged: (v) => setState(() => _mes = v!),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          key: const ValueKey('ano'),
          isExpanded: true,
          initialValue: _ano,
          decoration: const InputDecoration(labelText: 'Ano'),
          items: [for (var a = este; a <= math.max(este + 40, _ano); a++) DropdownMenuItem(value: a, child: Text('$a', style: const TextStyle(fontSize: 18)))],
          onChanged: (v) => setState(() => _ano = v!),
        ),
        if (passou) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Escolha um mês daqui para a frente.', style: TextStyle(fontSize: 16, color: P.vermelho))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: passou ? null : () => Navigator.pop(context, ym),
          child: const Text('Usar esta data'),
        ),
      ],
    );
  }
}

class PlanoPage extends StatefulWidget {
  final AppState s;
  const PlanoPage(this.s, {super.key});
  @override
  State<PlanoPage> createState() => _PlanoPageState();
}

class _PlanoPageState extends State<PlanoPage> {
  AppState get s => widget.s;
  late final _d = PlanoDraft.de(s.data!.pessoa, s.data!.hoje);
  late String? _outra = _prazos().containsKey(_d.prazo) ? null : _d.prazo; // o mês que a pessoa escolheu, fora dos atalhos
  late final List<Object?> _inicio = _estado();
  bool _busy = false;
  String? _error;

  List<Object?> _estado() => [_d.porTotal, _d.porTotal ? _d.total.text : _d.renda.text, _d.outrasCents, _d.prazo];

  @override
  void initState() {
    super.initState();
    _inicio;
  }

  @override
  void dispose() {
    _d.dispose();
    super.dispose();
  }

  Future<void> _salva() async {
    final err = _d.confere();
    if (err != null) return setState(() => _error = err);
    setState(() => _busy = true);
    final e = await s.run(() => s.store.setPlano(totalCents: _d.totalCents, rendaCents: _d.rendaCents, outrasCents: _d.outrasCents, prazo: _d.prazo));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = e;
    });
    if (e != null) return;
    showDesfazer(context, s, 'Plano salvo.');
    Navigator.pop(context);
  }

  Widget _prazo(String? ym, String texto) => ChoiceChip(
        label: Text(texto, style: const TextStyle(fontSize: 17)),
        selected: _d.prazo == ym,
        onSelected: (_) => setState(() => _d.prazo = ym),
      );

  Map<String, String> _prazos() => {for (final a in const [2, 5, 10, 15, 20]) addMonths(s.data!.hoje.substring(0, 7), 12 * a): '$a anos'};

  Future<void> _escolheData() async {
    final mes = s.data!.hoje.substring(0, 7);
    final ym = await showDialog<String>(context: context, builder: (_) => EscolheMes(hoje: mes, inicial: _outra ?? _d.prazo ?? addMonths(mes, 12)));
    if (ym == null || !mounted) return;
    setState(() {
      _d.prazo = ym;
      _outra = _prazos().containsKey(ym) ? null : ym;
    });
  }

  /// A resposta, viva enquanto a pessoa mexe nos campos.
  Widget? _resposta() {
    final c = s.carteira!;
    if (_d.confere() != null) return null;
    final alvo = _d.porTotal ? _d.totalCents! / 100 : c.totalPara((_d.rendaCents! - _d.outrasCents) / 100);
    if (alvo == null) return null;
    final (String titulo, String texto) = switch (_d.prazo) {
      _ when c.total().gross >= alvo => ('Você já chegou lá!', 'O que você tem hoje já é o bastante.'),
      final p? => switch (c.porMesAte(alvo, p)) {
          0.0 => ('Só deixar rendendo', 'O que você já tem chega lá até ${monthLong(p)}.'),
          final v => ('Guarde ${money0(v)} por mês', 'Assim você chega em ${monthLong(p)}.'),
        },
      null => switch (c.mesQueChega(alvo, c.ritmo())) {
          null => ('Mais de 50 anos', 'Guardando ${money0(c.ritmo())} por mês. Tente guardar mais ou escolher um valor menor.'),
          final m => (_maiuscula(monthLong(m)), 'É quando você chega, guardando ${money0(c.ritmo())} por mês${c.temMedia ? ', a sua média' : ''}.'),
        },
    };
    return Box(
      color: P.avisoFundo,
      border: P.avisoBorda,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(children: [
        const Mascot(size: 72, cena: Cena.construindo),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: const TextStyle(fontFamily: serif, fontSize: 22, fontWeight: FontWeight.w700, color: P.marinho)),
            const SizedBox(height: 2),
            Text(texto, style: PlanoCampos._texto),
          ]),
        ),
      ]),
    );
  }

  static String _maiuscula(String s) => s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final titulo = Theme.of(context).textTheme.titleLarge;
    return SairSemSalvar(
      ocupado: _busy,
      mudou: () => !listEquals(_estado(), _inicio),
      child: Scaffold(
        appBar: AppBar(title: const Text('Meu plano')),
        body: SafeArea(
          child: Discreet(builder: (context) {
            final resposta = _resposta();
            return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
              Text('O que você já sabe?', style: titulo),
              const SizedBox(height: 12),
              PlanoCampos(_d, carteira: s.carteira, onChanged: () => setState(() => _error = null)),
              const SizedBox(height: 24),
              Text('Para quando?', style: titulo),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _prazo(null, 'Sem data'),
                for (final MapEntry(key: ym, value: t) in _prazos().entries) _prazo(ym, t),
                ChoiceChip(
                  avatar: const Icon(Icons.edit_calendar_outlined, size: 20, color: P.marinho),
                  showCheckmark: false,
                  label: Text(_outra == null ? 'Escolher a data' : 'Até ${monthLong(_outra!)}', style: const TextStyle(fontSize: 17)),
                  selected: _outra != null && _d.prazo == _outra,
                  onSelected: (_) => _escolheData(),
                ),
              ]),
              if (resposta != null) ...[
                const SizedBox(height: 24),
                resposta,
                const SizedBox(height: 10),
                const Text(avisoDaConta, style: TextStyle(fontSize: 16, color: P.apagado)),
              ],
              if (_error != null) ...[const SizedBox(height: 16), Text(_error!, style: const TextStyle(fontSize: 17, color: P.vermelho))],
              const SizedBox(height: 24),
              FilledButton(onPressed: _busy ? null : _salva, child: const Text('Salvar meu plano')),
            ]);
          }),
        ),
      ),
    );
  }
}

const avisoDaConta = 'Os valores são em dinheiro de hoje: a conta já inclui a alta dos preços. Usa as taxas de hoje; se os juros caírem, demora mais.';

/// Uma vez por ano: os preços subiram e o plano compra menos. Um toque corrige, outro deixa como está.
class CorrigirPlano extends StatelessWidget {
  final AppState s;
  const CorrigirPlano(this.s, {super.key});

  Future<void> _faz(BuildContext context, CorrecaoDoPlano c, bool corrige) async {
    final err = await s.run(() => corrige
        ? s.store.corrigePlano(totalCents: c.total, rendaCents: c.renda, outrasCents: c.outras, desde: c.ate)
        : s.store.corrigePlano(desde: c.ate));
    if (!context.mounted) return;
    if (err != null) return showMsg(context, err);
    showDesfazer(context, s, corrige ? 'Plano corrigido.' : 'Tudo bem, ficou como estava. Pergunto de novo daqui a um ano.');
  }

  @override
  Widget build(BuildContext context) {
    final c = s.carteira!.correcaoDoPlano(), p = s.data!.pessoa;
    if (c == null) return const SizedBox.shrink();
    String v(int cents) => '${money0(cents / 100, always: true)}${p.porTotal ? '' : ' por mês'}';
    // com INSS, a pessoa conhece o valor inteiro, não só a parte dos investimentos
    final antes = p.porTotal ? p.totalAlvoCents! : p.rendaAlvoCents + p.outrasRendasCents;
    final depois = p.porTotal ? c.total! : c.renda! + (c.outras ?? 0);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Box(
        color: P.avisoFundo,
        border: P.avisoBorda,
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Row(children: [
            Icon(Icons.trending_up, size: 30, color: P.douradoTexto),
            SizedBox(width: 14),
            Expanded(child: Text('Hora de corrigir seu plano', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta))),
          ]),
          const SizedBox(height: 8),
          Text('Os preços subiram ${pct(c.alta, decimals: 1)} desde ${monthLong(c.desde)}. O que custava ${v(antes)} hoje custa ${v(depois)}.', style: PlanoCampos._texto),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => _faz(context, c, true), child: Text('Mudar para ${money0(depois / 100, always: true)}')),
          const SizedBox(height: 4),
          TextButton(onPressed: () => _faz(context, c, false), child: const Text('Deixar como está')),
        ]),
      ),
    );
  }
}

/// O plano tem data e os aportes não estão dando conta: quanto falta por mês, sem cobrar.
class RitmoDoPlano extends StatelessWidget {
  final AppState s;
  const RitmoDoPlano(this.s, {super.key});

  Future<void> _agoraNao(BuildContext context) async {
    final err = await s.run(() => s.store.adiaRitmo());
    if (!context.mounted) return;
    err != null ? showMsg(context, err) : showDesfazer(context, s, 'Tudo bem. Olho de novo daqui a três meses.');
  }

  @override
  Widget build(BuildContext context) {
    final r = s.carteira!.ritmoAtrasado();
    if (r == null) return const SizedBox.shrink();
    final hoje = r.media < 1 ? 'Nos últimos meses, seus aportes não passaram dos resgates.' : 'Você tem guardado uns ${money0(r.media)} por mês.';
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Box(
        color: P.avisoFundo,
        border: P.avisoBorda,
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Row(children: [
            Icon(Icons.flag_outlined, size: 30, color: P.douradoTexto),
            SizedBox(width: 14),
            Expanded(child: Text('Seu plano precisa de um ajuste', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta))),
          ]),
          const SizedBox(height: 8),
          Text('$hoje Para chegar em ${monthLong(r.prazo)}, faltam ${money0(r.falta)} por mês.', style: PlanoCampos._texto),
          if (r.chega case final m? when m.compareTo(r.prazo) > 0) ...[
            const SizedBox(height: 6),
            Text('Se preferir continuar assim, você chega em ${monthLong(m)}.', style: PlanoCampos._texto),
          ],
          const SizedBox(height: 14),
          FilledButton(onPressed: () => openPlano(context, s), child: const Text('Ver meu plano')),
          const SizedBox(height: 4),
          TextButton(onPressed: () => _agoraNao(context), child: const Text('Agora não')),
        ]),
      ),
    );
  }
}

/// Um valor aproximado, em número redondo: "R\$ 549.000", não "R\$ 548.736".
String estimado(double v, {bool paraBaixo = false}) {
  final passo = v >= 100000 ? 1000 : (v >= 1000 ? 100 : (v >= 100 ? 10 : 1));
  final n = v / passo;
  return money0((paraBaixo ? n.floor() : n.round()) * passo.toDouble(), always: true);
}

/// Quanto do caminho já foi: a mesma frase no Início, em Metas e na Renda.
String fraseDoPlano(Carteira c) {
  final p = c.d.pessoa, feito = c.plano().feito;
  final pct = (feito * 100).floor();
  if (p.porTotal) {
    if (feito >= 1) return 'Você chegou: já juntou o que queria.';
    return 'Você já juntou $pct% disso. Faltam ${money0(p.totalAlvoCents! / 100 - c.total().gross)}.';
  }
  if (feito >= 1) return 'Você chegou: seu dinheiro já rende isso por mês.';
  return 'Seu dinheiro já rende $pct% disso. Faltam ${money0(p.rendaAlvo - c.rendaMensal())} por mês.';
}
