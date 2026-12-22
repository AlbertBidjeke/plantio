// Um título: quanto vale, o imposto se sacar hoje, quanto rende por mês, o histórico e os botões
// de aplicar mais, resgatar e informar o saldo do extrato.

import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../conferencia.dart';
import '../dates.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'aporte.dart';
import 'resgate.dart';
import 'titulo_form.dart';

class TituloPage extends StatelessWidget {
  final AppState s;
  final int id;
  const TituloPage(this.s, this.id, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final t = s.data?.titulo(id);
          if (t == null) return const Scaffold(body: Center(child: Text('Título não encontrado')));
          return _Body(s, t);
        },
      );
}

class _Body extends StatelessWidget {
  final AppState s;
  final Titulo t;
  const _Body(this.s, this.t);

  static const _tipos = {'aplicacao': 'Aplicação', 'resgate': 'Resgate', 'saldo': 'Saldo do extrato'};

  static String _valor(Mov m) => '${m.tipo == 'resgate' ? '− ' : ''}${money(m.valor)}';

  Future<void> _editar(BuildContext context) => Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => _EditTitulo(s, t)));

  Future<void> _apagar(BuildContext context) async {
    if (!await confirm(context, 'Apagar "${t.nome}"?', 'O título e todo o histórico dele saem do app. Isso não mexe no seu dinheiro no banco.', yes: 'Apagar', danger: true)) {
      return;
    }
    if (!context.mounted) return;
    final err = await s.run(() => s.store.deleteTitulo(t.id));
    if (!context.mounted) return;
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showDesfazer(context, s, 'Título apagado.');
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data!, c = s.carteira!;
    final calc = c.calcs[t.id]!;
    final movs = calc.movs.reversed.toList();
    final meta = d.meta(t.metaId);
    final grande = MediaQuery.textScalerOf(context).scale(10) > 12.5; // letra grande: o valor vai embaixo da data
    return Scaffold(
      appBar: AppBar(
        title: Text(t.nome, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Editar título', icon: const Icon(Icons.edit_outlined), onPressed: () => _editar(context)),
          IconButton(tooltip: 'Apagar título', icon: const Icon(Icons.delete_outline), onPressed: () => _apagar(context)),
        ],
      ),
      body: SafeArea(
        child: Discreet(builder: (context) {
          final snap = c.snapOf(t);
          final naConta = c.caiNaConta(t), proximo = c.proximoJuros(t);
          final recebidos = calc.jurosAte(d.hoje).fold(0.0, (a, j) => a + j.liquido);
          // o ajuste do primeiro pagamento (juros de antes da compra) só interessa ao imposto: aqui aparece o que a pessoa aplicou
          final ajuste = movs.any((m) => m.tipo == 'resgate') ? 0.0 : calc.jurosAte(d.hoje).fold(0.0, (a, j) => a + j.devolvido);
          final mensal = snap.gross * c.netMonthlyRate(t);
          final dates = calc.openLotDates(d.hoje);
          final lciPaga = dates.any((x) => (t.irFixo(x) ?? 0) > 0);
          final ir = c.irSoon(days: 400).where((x) => x.$1.id == t.id).firstOrNull;
          return ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
            Text('${t.tipoNome} · ${t.rendeComo}', style: const TextStyle(fontSize: 18, color: P.texto)),
            Text(
              [
                if (t.instituicao != null) t.instituicao!,
                if (t.vencimento != null) 'vence ${dateBr(t.vencimento!)}',
                if (meta != null) 'para: ${meta.nome}',
              ].join(' · '),
              style: const TextStyle(fontSize: 16, color: P.apagado),
            ),
            if (jurosTexto(t) case final texto?) Text(texto, style: const TextStyle(fontSize: 16, color: P.apagado)),
            if (saqueTexto(t) case final texto?)
              Text(texto, style: const TextStyle(fontSize: 16, color: P.apagado))
            else if (t.livre(d.hoje) == null)
              LinkText('Dizer quando dá para resgatar', onTap: () => _editar(context)),
            const SizedBox(height: 16),
            Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Vale hoje', style: TextStyle(fontSize: 17, color: P.apagado)),
                Text(money(snap.gross), style: const TextStyle(fontFamily: serif, fontSize: 34, fontWeight: FontWeight.w700, color: P.marinho)),
                const SizedBox(height: 8),
                KV('Você aplicou', money(snap.invested + ajuste)),
                if (t.juros != null) KV('Juros que já caíram na conta', money(recebidos), color: P.verde),
                KV(t.juros == null ? 'Rendeu até hoje' : 'Rendeu e ainda está no título', money(snap.earnings - ajuste), color: snap.earnings - ajuste >= 0 ? P.verde : P.vermelho),
                if (t.tabelaRegressiva || lciPaga) KV('Imposto se sacar hoje', money(snap.tax)),
                KV('Se sacar hoje, recebe', money(snap.net), bold: true),
                const Divider(height: 24),
                KV('Rende por mês, já sem imposto', money(mensal), bold: true, color: P.douradoTexto),
                if (naConta > 0.005) KV('Disso, cai na conta', money(naConta)),
                if (proximo != null) KV('Próximos juros, em ${dateBr(proximo.$1)}', 'cerca de ${money(proximo.$2)}'),
              ]),
            ),
            if (t.tabelaRegressiva && dates.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                ir == null
                    ? 'O imposto deste título já está na menor faixa (15%).'
                    : 'O imposto cai de ${(irRate(daysBetween(dates.first, d.hoje)) * 100).toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')}% '
                        'para a próxima faixa em ${ir.$2} ${ir.$2 == 1 ? 'dia' : 'dias'}. Quanto mais tempo, menos imposto: 22,5% até 6 meses, 15% depois de 2 anos.',
                style: const TextStyle(fontSize: 16, color: P.apagado),
              ),
            ],
            if (!t.tabelaRegressiva)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  !lciPaga
                      ? 'Este título não paga imposto de renda.'
                      : 'O que você aplicou a partir de 2027 paga 5% de imposto sobre o rendimento, em qualquer prazo.'
                          '${dates.any((x) => t.irFixo(x) == 0) ? ' O que aplicou antes continua sem imposto.' : ''}',
                  style: const TextStyle(fontSize: 16, color: P.apagado),
                ),
              ),
            if (calc.needsBalance()) ...[
              const SizedBox(height: 16),
              Notice(
                icon: Icons.receipt_long_outlined,
                title: 'Informe o saldo de hoje',
                text: 'A aplicação é anterior ao histórico de taxas do app. Copie o saldo bruto do extrato para a conta ficar igual à do banco.',
                action: 'Informar o saldo',
                onAction: () => _movimento(context, tipo: 'saldo'),
              ),
            ],
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: FilledButton.icon(onPressed: () => openAporte(context, s, tituloId: t.id), icon: const Icon(Icons.add), label: const Text('Aplicar'))),
              const SizedBox(width: 12),
              Expanded(child: OutlinedButton.icon(onPressed: calc.at(d.hoje).gross > 0.005 ? () => openResgate(context, s, t) : null, icon: const Icon(Icons.remove), label: const Text('Resgatar'))),
            ]),
            const SizedBox(height: 8),
            TextButton.icon(onPressed: () => _movimento(context, tipo: 'saldo'), icon: const Icon(Icons.fact_check_outlined), label: const Text('Conferir com o extrato do banco')),
            const SizedBox(height: 16),
            Text('Histórico', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Box(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(children: [
                for (final m in movs) ...[
                  ListTile(
                    minTileHeight: 64,
                    leading: Icon(
                      m.tipo == 'aplicacao' ? Icons.south_west : (m.tipo == 'resgate' ? Icons.north_east : Icons.fact_check_outlined),
                      color: m.tipo == 'resgate' ? P.douradoTexto : P.marinho,
                    ),
                    title: Text(m.tudo ? 'Resgate de tudo' : _tipos[m.tipo]!, style: const TextStyle(fontSize: 18)),
                    subtitle: Text('${dateBr(m.data)}${grande ? '\n${_valor(m)}' : ''}', style: const TextStyle(fontSize: 15)),
                    trailing: grande ? null : Text(_valor(m), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    onTap: () => _movimento(context, mov: m),
                  ),
                  if (m != movs.last) const Divider(),
                ],
              ]),
            ),
            const SizedBox(height: 8),
            const Text('Toque num registro para corrigir ou apagar.', style: TextStyle(fontSize: 15, color: P.apagado)),
          ]);
        }),
      ),
    );
  }

  Future<void> _movimento(BuildContext context, {String? tipo, Mov? mov}) => mov?.tipo == 'resgate'
      ? openResgate(context, s, t, mov: mov)
      : showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          backgroundColor: P.creme,
          builder: (_) => _MovSheet(s, t, tipo: mov?.tipo ?? tipo!, mov: mov),
        );
}

/// Abre a correção de um registro, já com o valor provável no campo (se houver).
Future<void> corrigeMov(BuildContext context, AppState s, Titulo t, Mov mov, {int? sugestao}) => mov.tipo == 'resgate'
    ? openResgate(context, s, t, mov: mov, sugestao: sugestao)
    : showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: P.creme,
        builder: (_) => _MovSheet(s, t, tipo: mov.tipo, mov: mov, sugestao: sugestao),
      );

/// Saldo do extrato, ou correção de uma aplicação ou de um saldo (o resgate tem tela própria).
class _MovSheet extends StatefulWidget {
  final AppState s;
  final Titulo t;
  final String tipo;
  final Mov? mov;
  final int? sugestao;
  const _MovSheet(this.s, this.t, {required this.tipo, this.mov, this.sugestao});
  @override
  State<_MovSheet> createState() => _MovSheetState();
}

class _MovSheetState extends State<_MovSheet> {
  late final _valor = TextEditingController(text: widget.mov == null ? '' : ((widget.sugestao ?? widget.mov!.cents) / 100).toStringAsFixed(2).replaceAll('.', ','));
  late String _data = widget.mov?.data ?? widget.s.data!.hoje;
  bool _busy = false;

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = parseCents(_valor.text);
    final saldo = widget.tipo == 'saldo';
    if (cents == null || (!saldo && cents <= 0)) return showMsg(context, 'Digite o valor.');
    final s = widget.s;
    if (widget.tipo == 'aplicacao' && (!await confereValor(context, cents, s.data!.movs, ignorar: widget.mov?.id) || !mounted)) return;
    setState(() => _busy = true);
    final err = await s.run(() => widget.mov == null
        ? s.store.addMov(widget.t.id, type: widget.tipo, date: _data, cents: cents)
        : s.store.editMov(widget.mov!.id, type: widget.tipo, date: _data, cents: cents));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    if (widget.mov != null) showDesfazer(context, s, 'Registro corrigido.');
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Apagar este registro?', 'Ele sai do histórico do título.', yes: 'Apagar', danger: true)) return;
    final s = widget.s;
    setState(() => _busy = true);
    final err = await s.run(() => s.store.deleteMov(widget.mov!.id));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showDesfazer(context, s, 'Registro apagado.');
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.s.data!;
    final (titulo, label, ajuda) = switch (widget.tipo) {
      'saldo' => ('Saldo do extrato', 'Saldo bruto no extrato', 'Copie o saldo bruto do banco. Daqui em diante o app parte desse número. Zero = título resgatado.'),
      _ => ('Aplicação', 'Quanto você aplicou?', null),
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.mov == null ? titulo : 'Corrigir: $titulo', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          MoneyField(controller: _valor, label: label, helper: ajuda, big: true),
          const SizedBox(height: 16),
          DateField(label: 'Data', value: _data, first: '2000-01-01', last: d.hoje, onChanged: (v) => setState(() => _data = v ?? d.hoje)),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Salvar')),
          if (widget.mov != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: _busy ? null : _delete, style: TextButton.styleFrom(foregroundColor: P.vermelho), child: const Text('Apagar registro')),
          ],
        ]),
      ),
    );
  }
}

class _EditTitulo extends StatefulWidget {
  final AppState s;
  final Titulo t;
  const _EditTitulo(this.s, this.t);
  @override
  State<_EditTitulo> createState() => _EditTituloState();
}

class _EditTituloState extends State<_EditTitulo> {
  late final _draft = TituloDraft.of(widget.t);
  bool _busy = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final e = _draft.erro();
    if (e != null) return showMsg(context, e);
    final s = widget.s;
    setState(() => _busy = true);
    final err = await s.run(() => s.store.updateTitulo(widget.t.id, _draft.toJson()));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Editar título')),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
            Box(child: TituloForm(
              draft: _draft,
              metas: widget.s.data!.metas,
              hoje: widget.s.data!.hoje,
              temResgate: widget.s.data!.movs.any((m) => m.tituloId == widget.t.id && m.tipo == 'resgate'),
              aplicadoEm: [for (final m in widget.s.data!.movs) if (m.tituloId == widget.t.id && m.tipo == 'aplicacao') m.data].fold<String>('', (a, b) => a.compareTo(b) > 0 ? a : b),
            )),
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Salvar')),
          ]),
        ),
      );
}
