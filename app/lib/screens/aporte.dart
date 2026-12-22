// Registrar aporte: quanto, onde (um título que a pessoa já tem ou um novo) e quando.
// Mostra antes de salvar quanto a renda por mês sobe com este aporte.

import 'package:material_ui/material_ui.dart';

import '../aprendizado.dart';
import '../calc.dart';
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

/// O dinheiro de um resgate que vai para outro título: quanto caiu na conta e de onde veio.
typedef Replantio = ({int cents, Titulo de});

/// [lido]: o que foi achado num comprovante; os campos já abrem preenchidos para a pessoa conferir.
Future<void> openAporte(BuildContext context, AppState s, {int? tituloId, Comprovante? lido}) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => AportePage(s, tituloId: tituloId, lido: lido)));

class AportePage extends StatefulWidget {
  final AppState s;
  final int? tituloId;
  final Comprovante? lido;
  final Replantio? replantio;
  const AportePage(this.s, {super.key, this.tituloId, this.lido, this.replantio});
  @override
  State<AportePage> createState() => _AportePageState();
}

class _AportePageState extends State<AportePage> {
  final _valor = TextEditingController();
  final _saldo = TextEditingController();
  final _draft = TituloDraft();
  late String _data = widget.s.data!.hoje;
  int? _titulo; // null: título novo
  Corrigido? _aberto; // como os campos estavam ao abrir o comprovante: só ensina o que a pessoa mudou
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // padrão: o título da aplicação mais recente (quem aplica todo mês costuma repetir o mesmo)
    final r = widget.replantio;
    final abertos = {for (final t in widget.s.carteira!.abertos) if (t.id != r?.de.id) t.id};
    Mov? ultima;
    for (final m in widget.s.data!.movs) {
      if (m.tipo == 'aplicacao' && abertos.contains(m.tituloId) && (ultima == null || m.data.compareTo(ultima.data) >= 0)) ultima = m;
    }
    _titulo = widget.tituloId ?? ultima?.tituloId;
    if (r != null) {
      _valor.text = money(r.cents / 100, always: true).replaceAll(RegExp(r'[^\d.,]'), '');
      if (widget.s.data!.meta(r.de.metaId) != null) _draft.metaId = r.de.metaId; // continua guardado para a mesma meta
    }
    final lido = widget.lido;
    if (lido != null) {
      _preenche(lido);
      _aberto = _campos();
    }
  }

  @override
  void dispose() {
    _valor.dispose();
    _saldo.dispose();
    _draft.dispose();
    super.dispose();
  }

  Corrigido _campos() => (
        cents: parseCents(_valor.text),
        data: _data,
        vencimento: _titulo == null && _draft.precisaVencimento ? _draft.vencimento : null,
        taxa: _titulo == null && _draft.precisaTaxa ? parseRate(_draft.taxa.text) : null,
        indexador: _titulo == null && _draft.precisaTaxa ? _draft.indexador : null,
        banco: _titulo == null && !_draft.tesouro ? _draft.banco.text.trim() : null,
      );

  /// Depois de salvar: o que a pessoa corrigiu ensina a ler o próximo comprovante igual. Devolve o que foi aprendido.
  Future<Set<String>> _aprende() async {
    final lido = widget.lido, antes = _aberto;
    if (lido == null || antes == null) return const {};
    final c = _campos();
    try {
      final s = widget.s;
      final (novo, campos) = aprende(s.store.aprendido, lido, (
        cents: c.cents == antes.cents ? null : c.cents,
        data: c.data == antes.data ? null : c.data,
        vencimento: c.vencimento == antes.vencimento ? null : c.vencimento,
        taxa: c.taxa == antes.taxa && c.indexador == antes.indexador ? null : c.taxa,
        indexador: c.indexador,
        banco: c.banco == antes.banco ? null : c.banco,
      ));
      if (campos.isEmpty || await s.run(() => s.store.guardaAprendido(novo)) != null) return const {};
      return campos;
    } catch (_) {
      return const {}; // aprender é um extra: nunca atrapalha o aporte, que já foi salvo
    }
  }

  static const _nomeCampo = {'valor': 'o valor', 'data': 'a data', 'vencimento': 'o vencimento', 'taxa': 'a taxa', 'banco': 'o banco'};

  /// "o valor, a data e a taxa"
  static String _lista(List<String> l) => l.length < 2 ? l.join() : '${l.sublist(0, l.length - 1).join(', ')} e ${l.last}';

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
    _draft
      ..leSaque(x.saque)
      ..juros = x.juros;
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
    final sei = [for (final e in _nomeCampo.entries) if (x.aprendidos.contains(e.key)) e.value];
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
              x.vazio ? 'Preencha os campos abaixo.' : 'Confira tudo antes de salvar.${falta.isEmpty ? '' : ' Não achei ${_lista(falta)}: preencha abaixo.'}',
              style: const TextStyle(fontSize: 16, color: P.texto),
            ),
            if (sei.isNotEmpty) Text('Achei ${_lista(sei)} pelas suas correções anteriores.', style: const TextStyle(fontSize: 16, color: P.verde)),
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
      rate = c.netMonthlyRateNova(t, _data);
    } else {
      final j = _draft.toJson();
      final taxa = j['taxa'] as double?;
      if (_draft.precisaTaxa && taxa == null) return null;
      final r = c.curves.monthlyRate(_draft.indexador, taxa);
      rate = r * (1 - (irFixoDe(_draft.produto, _data, emissaoAntiga: _draft.emissaoAntiga) ?? longTermIr));
    }
    return (antes + cents / 100 * rate, cents / 100 * rate);
  }

  /// Antes de salvar: este aporte deixa o banco perto ou acima do limite do FGC?
  Widget? _avisoFgc(Carteira c) {
    final cents = parseCents(_valor.text);
    final t = _titulo == null ? null : widget.s.data!.titulo(_titulo!);
    final produto = t?.produto ?? _draft.produto;
    if (cents == null || (produto != 'cdb' && produto != 'lci_lca')) return null;
    final b = c.fgcCom(t == null ? _draft.banco.text : t.instituicao, cents / 100);
    if (b == null) return null;
    final passa = b.value > fgcLimit;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Discreet(
        builder: (_) => Notice(
          icon: Icons.shield_outlined,
          title: passa ? 'Passa do limite do FGC' : 'Fica perto do limite do FGC',
          text: 'Com este aporte, ${b.name} fica com ${money0(b.value)}. O FGC garante até R\$ 250 mil por banco. '
              '${passa ? 'O que passar disso (${money0(b.value - fgcLimit)}) fica sem garantia. Prefira outro banco ou o Tesouro.' : 'Os juros também contam: no próximo, prefira outro banco ou o Tesouro.'}',
        ),
      ),
    );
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
      if ((cents != widget.replantio?.cents && !await confereValor(context, cents, s.data!.movs)) || !mounted) return;
      setState(() => _busy = true);
      err = await s.run(() => s.store.createTitulo(_draft.toJson(), date: _data, cents: cents, balanceCents: saldo, balanceDate: s.data!.hoje));
    } else {
      if ((cents != widget.replantio?.cents && !await confereValor(context, cents, s.data!.movs)) || !mounted) return;
      setState(() => _busy = true);
      err = await s.run(() => s.store.addMov(_titulo!, type: 'aplicacao', date: _data, cents: cents));
    }
    if (!mounted) return;
    if (err != null) {
      setState(() => _busy = false);
      return showMsg(context, err);
    }
    final sei = await _aprende();
    if (!mounted) return;
    Navigator.pop(context);
    final nomes = _lista([for (final e in _nomeCampo.entries) if (sei.contains(e.key)) e.value]);
    showMsg(context, sei.isEmpty ? 'Aporte salvo. Mais uma semente plantada!' : 'Aporte salvo. Aprendi onde fica $nomes neste tipo de comprovante.', cena: Cena.comemorando);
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
            child: Row(children: [
              const Mascot(size: 72, cena: Cena.plantando),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    widget.replantio == null
                        ? 'O valor, a taxa e o vencimento estão no comprovante da aplicação, no app do banco ou da corretora.'
                        : 'Este é o dinheiro que saiu de ${widget.replantio!.de.nome}. Se aplicou só uma parte, mude o valor.',
                    style: const TextStyle(fontSize: 16, color: P.texto)),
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
            Box(child: TituloForm(draft: _draft, metas: d.metas, hoje: d.hoje, selicMeta: c.curves.selicMetaNow(),
                // só para aplicação recente: as antigas eram de outra Selic
                ipca12m: daysBetween(_data, d.hoje) <= 60 ? ipca12m(d.ipca) : null, aplicadoEm: _data, onChanged: () => setState(() {}))),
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
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, children: [
                    Text(money0(p.$1), style: const TextStyle(fontFamily: serif, fontSize: 30, fontWeight: FontWeight.w700, color: Colors.white)),
                    Text('+ ${money(p.$2)}', style: const TextStyle(fontSize: 18, color: P.verdeClaro, fontWeight: FontWeight.w700)),
                  ]),
                ]),
              ),
            ),
          ],
          ?_avisoFgc(c),
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)) : const Text('Salvar aporte')),
        ]),
      ),
    );
  }
}

