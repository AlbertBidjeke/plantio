// Registrar aporte: quanto, onde (um título que a pessoa já tem ou um novo) e quando.
// Mostra antes de salvar quanto a renda por mês sobe com este aporte.

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../aprendizado.dart';
import '../bancos.dart';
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

/// [lembrete]: aberto pela notificação do mês; repete o último aporte, para só confirmar.
/// [banco]: a pessoa acabou de voltar do app deste banco; o título dele já vem escolhido.
/// [lido]: o que foi achado num comprovante; os campos já abrem preenchidos para a pessoa conferir.
Future<void> openAporte(BuildContext context, AppState s, {int? tituloId, Comprovante? lido, bool lembrete = false, AppBanco? banco}) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => AportePage(s, tituloId: tituloId, lido: lido, lembrete: lembrete, banco: banco)));

/// Os atalhos do valor: o último aporte, os valores que a pessoa mais repete e, para completar, valores redondos.
List<(String, String)> atalhosDeAporte(List<Mov> movs) {
  String texto(double v) => v == v.roundToDouble() ? plainNumber(v) : valorNoCampo(v);
  const redondos = [100.0, 300.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0];
  final aplicacoes = [for (final m in movs) if (m.tipo == 'aplicacao') m]..sort((a, b) => a.data != b.data ? b.data.compareTo(a.data) : b.id.compareTo(a.id));
  if (aplicacoes.isEmpty) return [for (final v in redondos) ('R\$ ${texto(v)}', texto(v))];
  final vezes = <double, int>{}; // na ordem do mais novo: no empate, vale o mais recente
  for (final m in aplicacoes) {
    vezes[m.valor] = (vezes[m.valor] ?? 0) + 1;
  }
  final ultimo = aplicacoes.first.valor, ordem = vezes.keys.toList();
  final repetidos = [for (final v in ordem) if (v != ultimo && vezes[v]! > 1) v]
    ..sort((a, b) => vezes[a] != vezes[b] ? vezes[b]!.compareTo(vezes[a]!) : ordem.indexOf(a).compareTo(ordem.indexOf(b)));
  final valores = {ultimo, ...repetidos.take(3), ...redondos}.take(6);
  return [for (final v in valores) ('${v == ultimo ? 'Último: ' : ''}R\$ ${texto(v)}', texto(v))];
}

/// O título de [entre] onde a pessoa costuma aplicar este valor: o que mais aparece nas seis últimas vezes, pelo menos duas.
/// No empate, o mais recente. null: ainda não é um costume, ou é o valor do último aporte (aí vale o título dele).
int? tituloDoValor(List<Mov> movs, int? cents, Set<int> entre) {
  if (cents == null || cents <= 0) return null;
  final l = [for (final m in movs) if (m.tipo == 'aplicacao' && entre.contains(m.tituloId)) m]..sort((a, b) => a.data != b.data ? b.data.compareTo(a.data) : b.id.compareTo(a.id));
  if (l.isEmpty || l.first.cents == cents) return null;
  final vezes = <int, int>{}; // na ordem do mais novo
  for (final m in l.where((m) => m.cents == cents).take(6)) {
    vezes[m.tituloId] = (vezes[m.tituloId] ?? 0) + 1;
  }
  int? melhor;
  for (final e in vezes.entries) {
    if (e.value > 1 && e.value > (vezes[melhor] ?? 0)) melhor = e.key;
  }
  return melhor;
}

class AportePage extends StatefulWidget {
  final AppState s;
  final int? tituloId;
  final Comprovante? lido;
  final Replantio? replantio;
  final bool lembrete;
  final AppBanco? banco;
  const AportePage(this.s, {super.key, this.tituloId, this.lido, this.replantio, this.lembrete = false, this.banco});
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
  late final List<Titulo> _ordem; // o último usado primeiro
  int? _ultimo; // o título da aplicação mais recente
  int? _padrao; // o título já escolhido ao abrir
  Set<int> _sugeriveis = const {}; // onde o valor pode sugerir um título
  int? _doValor; // o título onde a pessoa costuma aplicar o valor digitado
  bool _escolheu = false; // tocou em um título: o valor não muda mais a escolha
  bool _repete = false; // veio do lembrete com o último aporte já preenchido
  bool _todos = false; // a lista inteira, quando há muitos títulos
  late final List<Object?> _inicio;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // padrão: o título da aplicação mais recente (quem aplica todo mês costuma repetir o mesmo)
    final r = widget.replantio;
    final c = widget.s.carteira!;
    final abertos = {for (final t in c.abertos) if (t.id != r?.de.id && !c.vencido(t)) t.id};
    Mov? ultima;
    final datas = <int, String>{}; // a aplicação mais recente de cada título
    for (final m in widget.s.data!.movs) {
      if (m.tipo != 'aplicacao') continue;
      if (m.data.compareTo(datas[m.tituloId] ?? '') > 0) datas[m.tituloId] = m.data;
      if (abertos.contains(m.tituloId) && (ultima == null || m.data.compareTo(ultima.data) >= 0)) ultima = m;
    }
    _ultimo = ultima?.tituloId;
    _titulo = widget.tituloId ?? _ultimo;
    final banco = widget.banco;
    final doBanco = {if (banco != null) for (final t in c.abertos) if (abertos.contains(t.id) && tituloDoApp(banco, t)) t.id};
    if (doBanco.isNotEmpty) {
      _titulo = doBanco.reduce((a, b) => (datas[b] ?? '').compareTo(datas[a] ?? '') > 0 ? b : a); // o mais recente dele
    } else if (banco != null) {
      final emissor = emissorDoApp(banco);
      if (emissor != null || pareceTesouro(banco)) _titulo = null; // ainda não tem título ali: é um novo
      _draft.banco.text = emissor ?? '';
    }
    // já aplicou neste mês: não oferece o mesmo aporte de novo
    if (widget.lembrete && ultima != null && !datas.values.any((x) => x.compareTo(widget.s.data!.hoje.substring(0, 7)) >= 0)) {
      _repete = true;
      _valor.text = money(ultima.valor, always: true).replaceAll(RegExp(r'[^\d.,]'), '');
    }
    if (r != null) {
      _valor.text = money(r.cents / 100, always: true).replaceAll(RegExp(r'[^\d.,]'), '');
      if (widget.s.data!.meta(r.de.metaId) != null) _draft.metaId = r.de.metaId; // continua guardado para a mesma meta
    }
    final lido = widget.lido;
    if (lido != null) {
      _preenche(lido);
      _aberto = _campos();
    }
    _padrao = _titulo;
    // aberto por um título, um comprovante ou um dinheiro que voltou, o lugar já tem motivo: o valor não muda
    if (widget.tituloId == null && lido == null && r == null) _sugeriveis = banco == null ? abertos : doBanco;
    // o escolhido vem primeiro, à vista; depois, do aporte mais recente ao mais antigo; os vencidos, no fim
    int grupo(Titulo t) => t.id == _titulo ? 0 : (t.id == _ultimo || doBanco.contains(t.id) ? 1 : (c.vencido(t) ? 3 : 2));
    _ordem = [...c.abertos]..sort((a, b) {
        final g = grupo(a).compareTo(grupo(b));
        return g != 0 ? g : (datas[b.id] ?? '').compareTo(datas[a.id] ?? '');
      });
    _inicio = _digitado();
  }

  /// O valor mudou: aponta o título onde a pessoa costuma aplicar esse valor, até ela escolher um.
  void _mudouValor() => setState(() {
        _doValor = tituloDoValor(widget.s.data!.movs, parseCents(_valor.text), _sugeriveis);
        if (!_escolheu && _sugeriveis.isNotEmpty) _titulo = _doValor ?? _padrao;
      });

  /// Com muitos títulos, só três: "Um título novo" fica sempre à vista, e o escolhido também.
  List<Titulo> _aVista() {
    if (_todos || _ordem.length <= 4) return _ordem;
    final tres = _ordem.sublist(0, 3);
    if (_titulo == null || tres.any((t) => t.id == _titulo)) return tres;
    return [...tres.take(2), _ordem.firstWhere((t) => t.id == _titulo)];
  }

  /// O que se perderia ao sair sem salvar.
  List<Object?> _digitado() => [
        _valor.text, _saldo.text, _draft.taxa.text, _draft.banco.text, _draft.vencimento, _draft.nomeEditado ? _draft.nome.text : null, //
      ];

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

  /// O que a pessoa corrigiu ensina a ler o próximo comprovante igual. Devolve o que gravar junto com o aporte e os campos.
  (Aprendido?, Set<String>) _aprende() {
    final lido = widget.lido, antes = _aberto;
    if (lido == null || antes == null) return (null, const {});
    final c = _campos();
    try {
      final (novo, campos) = aprende(widget.s.store.aprendido, lido, (
        cents: c.cents == antes.cents ? null : c.cents,
        data: c.data == antes.data ? null : c.data,
        vencimento: c.vencimento == antes.vencimento ? null : c.vencimento,
        taxa: c.taxa == antes.taxa && c.indexador == antes.indexador ? null : c.taxa,
        indexador: c.indexador,
        banco: c.banco == antes.banco ? null : c.banco,
      ));
      return campos.isEmpty ? (null, const {}) : (novo, campos);
    } catch (_) {
      return (null, const {}); // aprender é um extra: nunca atrapalha o aporte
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

  /// Do lembrete do mês: o mesmo aporte da última vez, a um toque de ser salvo.
  Widget _igualAoUltimo() {
    final cents = parseCents(_valor.text), t = _titulo == null ? null : widget.s.data!.titulo(_titulo!);
    return Box(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Mascot(size: 72, cena: Cena.plantando),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Seu aporte de ${monthName(_data)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
              const SizedBox(height: 4),
              if (cents != null && cents > 0 && t != null)
                Discreet(builder: (_) => Text('${money(cents / 100)} em ${t.nome}', style: const TextStyle(fontSize: 18, color: P.texto)))
              else
                const Text('Preencha os campos abaixo.', style: TextStyle(fontSize: 16, color: P.texto)),
            ]),
          ),
        ]),
        if (cents != null && cents > 0 && t != null) ...[
          const SizedBox(height: 10),
          const Text('Já aplicou no banco? Confirme. Se mudou o valor ou o título, corrija abaixo.', style: TextStyle(fontSize: 16, color: P.apagado)),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Foi isso, salvar')),
        ],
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
      final taxa = (j['taxa'] as num?)?.toDouble(); // no Tesouro Selic é o inteiro 0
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

  /// Os títulos onde este aporte entraria: o escolhido ou, para um novo, os que já existem com as mesmas condições.
  Set<int> _mesmosTitulos() {
    if (_titulo != null) return {_titulo!};
    final n = _draft.toJson();
    String banco(Object? x) => semAcento('${x ?? ''}').trim();
    return {
      for (final t in widget.s.data!.titulos)
        if (t.produto == n['produto'] &&
            t.indexador == n['indexador'] &&
            ((t.taxa ?? 0) - ((n['taxa'] as num?) ?? 0)).abs() < 0.005 &&
            t.vencimento == n['vencimento'] &&
            t.juros == n['juros'] &&
            banco(t.instituicao) == banco(n['instituicao']))
          t.id,
    };
  }

  /// Já existe um aporte igual no mesmo dia: pergunta antes. True: pode salvar.
  Future<bool> _naoEDobro(int cents) async {
    final d = widget.s.data!;
    final iguais = aportesIguais(d.movs, cents, _data, _mesmosTitulos());
    if (iguais.isEmpty) return true;
    final r = await perguntaDobro(context, cents: cents, data: _data, titulo: d.titulo(iguais.last.tituloId)!.nome, quantos: iguais.length);
    if (r == Dobro.mesmo && mounted) {
      Navigator.pop(context);
      showMsg(context, 'Nada mudou: esse aporte já estava salvo.');
    }
    return r == Dobro.outro;
  }

  Future<void> _save() async {
    final cents = parseCents(_valor.text);
    if (cents == null || cents <= 0) return showMsg(context, 'Digite quanto você aplicou.');
    final s = widget.s;
    final (aprendido, sei) = _aprende();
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
      if (!await _naoEDobro(cents) || !mounted) return;
      setState(() => _busy = true);
      err = await s.run(() => s.store.createTitulo(_draft.toJson(), date: _data, cents: cents, balanceCents: saldo, balanceDate: s.data!.hoje, aprendido: aprendido));
    } else {
      if ((cents != widget.replantio?.cents && !await confereValor(context, cents, s.data!.movs)) || !mounted) return;
      if (!await _naoEDobro(cents) || !mounted) return;
      setState(() => _busy = true);
      err = await s.run(() => s.store.addMov(_titulo!, type: 'aplicacao', date: _data, cents: cents, aprendido: aprendido));
    }
    if (!mounted) return;
    if (err != null) {
      setState(() => _busy = false);
      return showMsg(context, err);
    }
    final onde = _titulo == null ? _draft.toJson()['nome'] : s.data!.titulo(_titulo!)?.nome;
    Navigator.pop(context);
    final nomes = _lista([for (final e in _nomeCampo.entries) if (sei.contains(e.key)) e.value]);
    showDesfazer(context, s, sei.isEmpty ? 'Aporte salvo em $onde. Mais uma semente plantada!' : 'Aporte salvo em $onde. Aprendi onde fica $nomes neste tipo de comprovante.', cena: Cena.comemorando);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final d = s.data!, c = s.carteira!;
    final abertos = _aVista();
    final p = _preview();
    return SairSemSalvar(
      mudou: () => !listEquals(_digitado(), _inicio),
      ocupado: _busy,
      child: Scaffold(
      appBar: AppBar(title: const Text('Registrar aporte')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          if (widget.lido != null) _lido(widget.lido!) else if (_repete) _igualAoUltimo() else Box(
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
          MoneyField(controller: _valor, label: 'Quanto você aplicou?', big: true, onChanged: (_) => _mudouValor()),
          QuickValues(controller: _valor, options: atalhosDeAporte(d.movs), onPicked: _mudouValor),
          const SizedBox(height: 18),
          DateField(label: 'Quando', value: _data, first: '2000-01-01', last: d.hoje, onChanged: (v) => setState(() => _data = v ?? d.hoje)),
          const SizedBox(height: 24),
          Text('Onde você aplicou?', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          RadioGroup<int?>(
            groupValue: _titulo,
            onChanged: (v) => setState(() {
              _titulo = v;
              _escolheu = true;
            }),
            child: Column(children: [
              for (final t in abertos)
                RadioListTile<int?>(
                  value: t.id,
                  title: Text(t.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    '${t.rendeComo}${t.vencimento == null ? '' : ' · ${c.vencido(t) ? 'venceu' : 'vence'} ${dateBr(t.vencimento!)}'}${t.id == _doValor ? '\nOnde você costuma aplicar este valor' : (t.id == _ultimo ? '\nÚltimo aporte que você fez' : '')}',
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
              const RadioListTile<int?>(value: null, title: Text('Um título novo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
            ]),
          ),
          if (abertos.length < _ordem.length)
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: LinkText('Ver meus outros ${_ordem.length - abertos.length} títulos', onTap: () => setState(() => _todos = true)),
            ),
          if (_titulo == null) ...[
            const SizedBox(height: 12),
            Box(child: TituloForm(curto: true, draft: _draft, metas: d.metas, hoje: d.hoje, selicMeta: c.curves.selicMetaNow(),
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
      ),
    );
  }
}

