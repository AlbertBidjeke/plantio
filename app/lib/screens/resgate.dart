// Registrar um resgate: pelo que caiu na conta ou pelo valor bruto, vendo o imposto e o que sobra antes de salvar.
// Depois de salvar, mostra o resultado, com Desfazer e Replantar.

import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'aporte.dart';

/// [mov]: o resgate que está sendo corrigido; [sugestao]: o valor provável dele, em centavos.
Future<void> openResgate(BuildContext context, AppState s, Titulo t, {Mov? mov, int? sugestao}) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => ResgatePage(s, t, mov: mov, sugestao: sugestao)));

String _campo(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

class ResgatePage extends StatefulWidget {
  final AppState s;
  final Titulo t;
  final Mov? mov;
  final int? sugestao;
  const ResgatePage(this.s, this.t, {super.key, this.mov, this.sugestao});
  @override
  State<ResgatePage> createState() => _ResgatePageState();
}

class _ResgatePageState extends State<ResgatePage> {
  late final Titulo t = widget.t;
  late final Mov? mov = widget.mov;
  late final TituloCalc _calc = mov == null ? widget.s.carteira!.calcs[t.id]! : widget.s.carteira!.calcs[t.id]!.sem(mov!.id);
  final _valor = TextEditingController();
  late String _data;
  late bool _liquido; // o valor digitado é o que caiu na conta (senão, o bruto do extrato)
  late bool _tudo;
  String? _auto; // o que "Resgatei tudo" preencheu: muda junto com a data, até a pessoa digitar outro valor
  late final (String, String, bool) _inicio;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _abre();
    _inicio = (_valor.text, _data, _tudo);
  }

  void _abre() {
    final hoje = widget.s.data!.hoje, m = mov;
    if (m != null) {
      _data = m.data;
      _liquido = false; // o registro guarda o bruto
      _tudo = m.tudo;
      _valor.text = _campo((widget.sugestao ?? m.cents) / 100);
      return;
    }
    // venceu: o banco paga tudo sozinho, no dia do vencimento
    _tudo = t.vencimento != null && t.vencimento!.compareTo(hoje) <= 0;
    _data = _tudo ? t.vencimento! : hoje;
    _liquido = true;
    if (_tudo) _preenche();
  }

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  Snap get _vale => _calc.at(_data);

  void _preenche() => _valor.text = _auto = _campo(_liquido ? _vale.net : _vale.gross);

  /// Data ou jeito de informar mudou: refaz o valor, se foi o app que preencheu.
  void _muda(VoidCallback f) => setState(() {
        final eraAuto = _auto != null && _valor.text == _auto;
        f();
        if (_tudo && eraAuto) _preenche();
      });

  ContaResgate? _conta({bool? tudo}) {
    final cents = parseCents(_valor.text);
    if (cents == null || cents <= 0) return null;
    final v = cents / 100, x = tudo ?? _tudo;
    final conta = _liquido ? _calc.paraReceber(_data, v, tudo: x) : _calc.contaResgate(_data, v, tudo: x);
    // digitou o valor inteiro sem marcar "tudo": a diferença é só de arredondamento
    if (!x && conta.vale > 0.005 && (conta.bruto - conta.vale).abs() < 0.03) return _conta(tudo: true);
    return conta;
  }

  Future<void> _save() async {
    var conta = _conta();
    if (conta == null) return showMsg(context, 'Digite o valor.');
    if (conta.vale <= 0.005) return showMsg(context, 'Em ${dateBr(_data)} não havia dinheiro neste título. Confira a data.');
    final vale = _liquido ? _vale.net : _vale.gross;
    final digitado = parseCents(_valor.text)! / 100;
    if (conta.alem > 0) {
      final ok = await confirm(
        context,
        'É mais do que o título tem',
        'Pelas contas do app, ele valia ${money(vale, always: true)}${_liquido ? ' já sem imposto' : ''} em ${dateBr(_data)}, e você digitou ${money(digitado, always: true)}. '
            'Se resgatou tudo, o título é encerrado com o valor que você digitou.',
        yes: 'Resgatei tudo',
        no: 'Corrigir',
      );
      if (!ok || !mounted) return;
      setState(() => _tudo = true);
      conta = _conta()!;
    } else if (conta.tudo && (digitado - vale).abs() > vale * 0.05) {
      final ok = await confirm(
        context,
        'O valor está certo?',
        'Pelas contas do app, o título todo valia ${money(vale, always: true)}${_liquido ? ' já sem imposto' : ''}, e você digitou ${money(digitado, always: true)}.',
        yes: 'Está certo',
        no: 'Corrigir',
      );
      if (!ok || !mounted) return;
    }
    final s = widget.s, cents = (conta.bruto * 100).round(), tudo = conta.tudo;
    setState(() => _busy = true);
    final err = await s.run(() => mov == null
        ? s.store.addMov(t.id, type: 'resgate', date: _data, cents: cents, tudo: tudo)
        : s.store.editMov(mov!.id, type: 'resgate', date: _data, cents: cents, tudo: tudo));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    if (mov != null) {
      Navigator.pop(context);
      showDesfazer(context, s, 'Registro corrigido.');
    } else {
      final versao = s.store.versao, pronta = conta;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ResgateFeitoPage(s, t, pronta, versao)));
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Apagar este registro?', 'Ele sai do histórico do título.', yes: 'Apagar', danger: true) || !mounted) return;
    final s = widget.s;
    setState(() => _busy = true);
    final err = await s.run(() => s.store.deleteMov(mov!.id));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showDesfazer(context, s, 'Registro apagado.');
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.s.data!, vale = _vale;
    final isento = _calc.irLongoPrazo(_data) == 0; // sem imposto, bruto e líquido são o mesmo
    return SairSemSalvar(
      mudou: () => mov == null ? _valor.text.trim().isNotEmpty && _valor.text != _auto : (_valor.text, _data, _tudo) != _inicio,
      ocupado: _busy,
      child: Scaffold(
      appBar: AppBar(title: Text(mov == null ? 'Registrar resgate' : 'Corrigir resgate')),
      body: SafeArea(
        child: Discreet(builder: (context) {
          final conta = _conta();
          final quando = _data == d.hoje ? 'Hoje o título vale' : 'Em ${dateBr(_data)} o título valia';
          return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
            Text(t.nome, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text('Peça o resgate no app do banco. Aqui você só anota.', style: TextStyle(fontSize: 16, color: P.apagado)),
            const SizedBox(height: 16),
            if (!isento) ...[
              SegmentedButton<bool>(
                segments: const [ButtonSegment(value: true, label: Text('Caiu na conta')), ButtonSegment(value: false, label: Text('Valor bruto'))],
                selected: {_liquido},
                showSelectedIcon: false,
                onSelectionChanged: (v) => _muda(() => _liquido = v.first),
              ),
              const SizedBox(height: 16),
            ],
            MoneyField(
              controller: _valor,
              label: isento ? 'Quanto você resgatou?' : (_liquido ? 'Quanto caiu na conta?' : 'Quanto você resgatou (bruto)?'),
              helper: isento
                  ? '$quando ${money(vale.gross)}.'
                  : (_liquido ? '$quando ${money(vale.net)}, já sem imposto.' : 'Antes do imposto, como no extrato. $quando ${money(vale.gross)}.'),
              big: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Resgatei tudo', style: TextStyle(fontSize: 18)),
              subtitle: const Text('O título é encerrado. Se o banco pagou outro valor, corrija acima.', style: TextStyle(fontSize: 15, color: P.apagado)),
              value: _tudo,
              onChanged: (v) => setState(() {
                _tudo = v;
                if (v && _valor.text.trim().isEmpty) _preenche();
                if (!v && _valor.text == _auto) _valor.clear();
              }),
            ),
            const SizedBox(height: 12),
            DateField(label: 'Quando', value: _data, first: '2000-01-01', last: d.hoje, onChanged: (v) => _muda(() => _data = v ?? d.hoje)),
            if (conta != null && conta.vale > 0.005) ...[
              const SizedBox(height: 20),
              if (conta.alem > 0)
                Notice(
                  icon: Icons.error_outline,
                  title: 'É mais do que o título tem',
                  text: 'Passa em ${money(conta.alem)} do valor bruto que o app calcula. Confira o valor ou marque "Resgatei tudo".',
                )
              else
                Box(child: _Resumo(conta, isento: isento)),
            ],
            const SizedBox(height: 24),
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Salvar resgate')),
            if (mov != null) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: _busy ? null : _delete, style: TextButton.styleFrom(foregroundColor: P.vermelho), child: const Text('Apagar registro')),
            ],
          ]);
        }),
      ),
      ),
    );
  }
}

/// Do bruto ao que cai na conta, e o que continua aplicado.
class _Resumo extends StatelessWidget {
  final ContaResgate conta;
  final bool isento;
  const _Resumo(this.conta, {required this.isento});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!isento) ...[
          KV('Valor bruto', money(conta.bruto)),
          KV('Imposto (IR e IOF)', '− ${money(conta.imposto)}'),
        ],
        KV('Na sua conta', money(conta.liquido), bold: true),
        KV('Desse valor, rendeu', money(conta.rendimento), color: conta.rendimento >= 0 ? P.verde : P.vermelho),
        const Divider(height: 24),
        if (conta.tudo) const Text('O título fica encerrado.', style: TextStyle(fontSize: 17, color: P.texto)) else KV('Continua aplicado', money(conta.sobra)),
        if (!isento) const Text('O imposto é uma estimativa. O comprovante do banco mostra o valor exato.', style: TextStyle(fontSize: 15, color: P.apagado)),
      ]);
}

/// Resgate salvo: quanto entrou e o que fazer com o dinheiro.
class ResgateFeitoPage extends StatefulWidget {
  final AppState s;
  final Titulo t;
  final ContaResgate conta;
  final Object? versao; // os dados logo depois de salvar, para poder desfazer
  const ResgateFeitoPage(this.s, this.t, this.conta, this.versao, {super.key});
  @override
  State<ResgateFeitoPage> createState() => _ResgateFeitoPageState();
}

class _ResgateFeitoPageState extends State<ResgateFeitoPage> {
  bool _busy = false;

  Future<void> _desfaz() async {
    final s = widget.s;
    setState(() => _busy = true);
    final err = await s.run(() => s.store.desfazer(widget.versao));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showMsg(context, 'Desfeito. Voltou como estava.');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, t = widget.t, conta = widget.conta;
    final meta = s.data!.meta(t.metaId);
    return Scaffold(
      appBar: AppBar(title: const Text('Resgate registrado')),
      body: SafeArea(
        child: Discreet(
          builder: (context) => ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
            const Center(child: Mascot(size: 140, cena: Cena.guardando)),
            const SizedBox(height: 16),
            const Text('Na sua conta', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: P.apagado)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(money(conta.liquido), style: const TextStyle(fontFamily: serif, fontSize: 38, fontWeight: FontWeight.w700, color: P.marinho)),
            ),
            const SizedBox(height: 16),
            Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
                const SizedBox(height: 6),
                KV('Rendeu, já sem imposto', money(conta.rendimento), color: conta.rendimento >= 0 ? P.verde : P.vermelho),
                if (conta.imposto > 0.005) KV('Imposto', money(conta.imposto)),
                if (conta.tudo)
                  const Text('Título encerrado. O histórico continua na carteira, em títulos resgatados.', style: TextStyle(fontSize: 16, color: P.apagado))
                else
                  KV('Continua aplicado', money(conta.sobra)),
                if (meta != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Este dinheiro contava para a meta ${meta.nome}.', style: const TextStyle(fontSize: 16, color: P.texto)),
                  ),
              ]),
            ),
            const SizedBox(height: 24),
            const Text('Vai aplicar de novo?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy || conta.liquido < 0.01
                  ? null
                  : () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(fullscreenDialog: true, builder: (_) => AportePage(s, replantio: (cents: (conta.liquido * 100).round(), de: t))),
                      ),
              icon: const Icon(Icons.spa_outlined),
              label: const Text('Replantar'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Agora não')),
            const SizedBox(height: 12),
            TextButton.icon(onPressed: _busy ? null : _desfaz, icon: const Icon(Icons.undo), label: const Text('Desfazer o resgate')),
          ]),
        ),
      ),
    );
  }
}
