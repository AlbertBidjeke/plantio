// Registrar aporte: quanto, onde (um título que a pessoa já tem ou um novo) e quando.
// Mostra antes de salvar quanto a renda por mês sobe com este aporte.

import 'package:material_ui/material_ui.dart';

import '../carteira.dart';
import '../comprovante.dart';
import '../conferencia.dart';
import '../dates.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'titulo_form.dart';

/// [lido]: o que foi achado num comprovante; os campos já abrem preenchidos para a pessoa conferir.
Future<void> openAporte(BuildContext context, AppState s, {int? tituloId, Comprovante? lido}) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => AportePage(s, tituloId: tituloId, lido: lido)));

class AportePage extends StatefulWidget {
  final AppState s;
  final int? tituloId;
  final Comprovante? lido;
  const AportePage(this.s, {super.key, this.tituloId, this.lido});
  @override
  State<AportePage> createState() => _AportePageState();
}

class _AportePageState extends State<AportePage> {
  final _valor = TextEditingController();
  final _saldo = TextEditingController();
  final _draft = TituloDraft();
  late String _data = widget.s.data!.hoje;
  int? _titulo; // null: título novo
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // padrão: o título da aplicação mais recente (quem aplica todo mês costuma repetir o mesmo)
    final abertos = {for (final t in widget.s.carteira!.abertos) t.id};
    Mov? ultima;
    for (final m in widget.s.data!.movs) {
      if (m.tipo == 'aplicacao' && abertos.contains(m.tituloId) && (ultima == null || m.data.compareTo(ultima.data) >= 0)) ultima = m;
    }
    _titulo = widget.tituloId ?? ultima?.tituloId;
    final lido = widget.lido;
    if (lido != null) _preenche(lido);
  }

  @override
  void dispose() {
    _valor.dispose();
    _saldo.dispose();
    _draft.dispose();
    super.dispose();
  }

  void _preenche(Comprovante x) {
    final hoje = widget.s.data!.hoje;
    if (x.cents != null) _valor.text = money(x.cents! / 100, always: true).replaceAll(RegExp(r'[^\d.,]'), '');
    if (x.data != null && x.data!.compareTo(hoje) <= 0) _data = x.data!;
    if (x.vazio) return;
    _titulo = mesmoTitulo(x, widget.s.carteira!.abertos)?.id;
    if (x.produto != null) {
      _draft.produto = x.produto!;
      _draft.indexador = x.indexador ?? indexadoresDe[x.produto]!.first;
    } else if (x.indexador != null && indexadoresDe[_draft.produto]!.contains(x.indexador)) {
      _draft.indexador = x.indexador!;
    }
    // sem a taxa no comprovante, o campo fica vazio: um "100" que ninguém digitou passaria despercebido
    _draft.taxa.text = x.taxa == null ? '' : x.taxa!.toString().replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');
    _draft.vencimento = x.vencimento;
    if (x.banco != null) _draft.banco.text = x.banco!;
    _draft.nome.text = _draft.sugestao();
  }

  /// O que o comprovante não disse e a pessoa precisa preencher.
  List<String> _falta(Comprovante x) => [
        if (x.cents == null) 'o valor',
        if (x.data == null) 'a data',
        if (_titulo == null) ...[
          if (x.produto == null) 'o tipo do título',
          if (_draft.precisaTaxa && x.taxa == null) 'a taxa',
          if (_draft.precisaVencimento && x.vencimento == null) 'o vencimento',
          if ((_draft.produto == 'cdb' || _draft.produto == 'lci_lca') && x.banco == null) 'o banco',
        ],
      ];

  /// O mesmo comprovante pode ter sido compartilhado duas vezes.
  bool _repetido() {
    final cents = parseCents(_valor.text);
    return widget.s.data!.movs.any((m) => m.tipo == 'aplicacao' && m.cents == cents && m.data == _data);
  }

  Widget _lido(Comprovante x) {
    final falta = _falta(x);
    final lista = falta.length < 2 ? falta.join() : '${falta.sublist(0, falta.length - 1).join(', ')} e ${falta.last}';
    return Box(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(children: [
        const Mascot(size: 72, cena: Cena.guardando),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x.vazio ? 'Não entendi este comprovante' : 'Li o seu comprovante', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
            const SizedBox(height: 4),
            Text(
              x.vazio ? 'Preencha os campos abaixo.' : 'Confira tudo antes de salvar.${falta.isEmpty ? '' : ' Não achei $lista: preencha abaixo.'}',
              style: const TextStyle(fontSize: 16, color: P.texto),
            ),
            if (_repetido()) ...[
              const SizedBox(height: 6),
              const Text('Já existe um aporte com este valor nesta data. Será o mesmo?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: P.douradoTexto)),
            ],
          ]),
        ),
      ]),
    );
  }

  /// Aplicação antiga: pede o saldo de hoje para a conta começar certa.
  bool get _pedeSaldo => _titulo == null && daysBetween(_data, widget.s.data!.hoje) > 31;

  /// Renda mensal depois do aporte (com a taxa do título escolhido ou do novo).
  (double, double)? _preview() {
    final cents = parseCents(_valor.text);
    if (cents == null || cents <= 0) return null;
    final c = widget.s.carteira!;
    final antes = c.rendaMensal();
    double rate;
    if (_titulo != null) {
      final t = widget.s.data!.titulo(_titulo!);
      if (t == null) return null;
      rate = c.netMonthlyRate(t);
    } else {
      final j = _draft.toJson();
      final taxa = j['taxa'] as double?;
      if (_draft.precisaTaxa && taxa == null) return null;
      final r = c.curves.monthlyRate(_draft.indexador, taxa);
      rate = (_draft.produto == 'lci_lca' || _draft.produto == 'poupanca') ? r : r * (1 - longTermIr);
    }
    return (antes + cents / 100 * rate, cents / 100 * rate);
  }

  Future<void> _save() async {
    final cents = parseCents(_valor.text);
    if (cents == null || cents <= 0) return showMsg(context, 'Digite quanto você aplicou.');
    final s = widget.s;
    String? err;
    if (_titulo == null) {
      final e = _draft.erro();
      if (e != null) return showMsg(context, e);
      int? saldo;
      if (_pedeSaldo && _saldo.text.trim().isNotEmpty) {
        saldo = parseCents(_saldo.text);
        if (saldo == null) return showMsg(context, 'Confira o saldo de hoje.');
      }
      if (!await confereValor(context, cents, s.data!.movs) || !mounted) return;
      setState(() => _busy = true);
      err = await s.run(() => s.store.createTitulo(_draft.toJson(), date: _data, cents: cents, balanceCents: saldo, balanceDate: s.data!.hoje));
    } else {
      if (!await confereValor(context, cents, s.data!.movs) || !mounted) return;
      setState(() => _busy = true);
      err = await s.run(() => s.store.addMov(_titulo!, type: 'aplicacao', date: _data, cents: cents));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showMsg(context, 'Aporte salvo. Mais uma semente plantada!', cena: Cena.comemorando);
  }

  /// O valor do último aporte (quem aplica o mesmo todo mês acerta com um toque) e valores redondos.
  List<(String, String)> _atalhosValor(AppData d) {
    final aplicacoes = [for (final m in d.movs) if (m.tipo == 'aplicacao') m]..sort((a, b) => a.data.compareTo(b.data));
    final ultimo = aplicacoes.isEmpty ? null : plainNumber(aplicacoes.last.valor);
    return [
      if (ultimo != null) ('Último: R\$ $ultimo', ultimo),
      for (final v in const ['500', '1.000', '2.000', '5.000', '10.000'])
        if (v != ultimo) ('R\$ $v', v),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final d = s.data!, c = s.carteira!;
    final abertos = c.abertos;
    final p = _preview();
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar aporte')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          if (widget.lido != null) _lido(widget.lido!) else Box(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: const Row(children: [
              Mascot(size: 72, cena: Cena.plantando),
              SizedBox(width: 12),
              Expanded(
                child: Text('O valor, a taxa e o vencimento estão no comprovante da aplicação, no app do banco ou da corretora.',
                    style: TextStyle(fontSize: 16, color: P.texto)),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          MoneyField(controller: _valor, label: 'Quanto você aplicou?', big: true, onChanged: (_) => setState(() {})),
          QuickValues(controller: _valor, options: _atalhosValor(d), onPicked: () => setState(() {})),
          const SizedBox(height: 18),
          DateField(label: 'Quando', value: _data, first: '2000-01-01', last: d.hoje, onChanged: (v) => setState(() => _data = v ?? d.hoje)),
          const SizedBox(height: 24),
          Text('Onde você aplicou?', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          RadioGroup<int?>(
            groupValue: _titulo,
            onChanged: (v) => setState(() => _titulo = v),
            child: Column(children: [
              for (final t in abertos)
                RadioListTile<int?>(
                  value: t.id,
                  title: Text(t.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  subtitle: Text('${t.rendeComo}${t.vencimento == null ? '' : ' · vence ${dateBr(t.vencimento!)}'}', style: const TextStyle(fontSize: 15)),
                ),
              const RadioListTile<int?>(value: null, title: Text('Um título novo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
            ]),
          ),
          if (_titulo == null) ...[
            const SizedBox(height: 12),
            Box(child: TituloForm(draft: _draft, metas: d.metas, hoje: d.hoje, selicMeta: c.curves.selicMetaNow(), onChanged: () => setState(() {}))),
            if (_pedeSaldo) ...[
              const SizedBox(height: 16),
              MoneyField(
                controller: _saldo,
                label: 'Saldo de hoje no extrato (opcional)',
                helper: 'Aplicação antiga: com o saldo bruto de hoje, a conta do app começa igual à do banco.',
              ),
            ],
          ],
          if (p != null) ...[
            const SizedBox(height: 20),
            Discreet(
              builder: (_) => Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: P.marinho, borderRadius: BorderRadius.circular(20)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Com este aporte, sua renda por mês sobe para', style: TextStyle(fontSize: 17, color: P.azulClaro)),
                  const SizedBox(height: 4),
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Text(money0(p.$1), style: const TextStyle(fontFamily: serif, fontSize: 30, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(width: 10),
                    Text('+ ${money(p.$2)}', style: const TextStyle(fontSize: 18, color: P.verdeClaro, fontWeight: FontWeight.w700)),
                  ]),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)) : const Text('Salvar aporte')),
        ]),
      ),
    );
  }
}

