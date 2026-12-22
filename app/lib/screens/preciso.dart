// "Preciso de dinheiro": a pessoa diz quanto quer na conta, e o app compara o imposto e a renda que cada título deixaria.
// Mostra os números; quem escolhe é a pessoa. Os títulos livres vêm antes; os que faltam confirmar perguntam ali mesmo.

import 'package:material_ui/material_ui.dart';

import '../carteira.dart';
import '../dates.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'titulo_page.dart';

Future<void> openPreciso(BuildContext context, AppState s) => Navigator.push(context, MaterialPageRoute(builder: (_) => PrecisoPage(s)));

class PrecisoPage extends StatefulWidget {
  final AppState s;
  const PrecisoPage(this.s, {super.key});
  @override
  State<PrecisoPage> createState() => _PrecisoPageState();
}

class _PrecisoPageState extends State<PrecisoPage> {
  final _valor = TextEditingController();

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Preciso de dinheiro')),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: widget.s,
            builder: (context, _) => Discreet(
              builder: (context) => ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
                MoneyField(controller: _valor, label: 'Quanto você precisa na conta?', helper: 'Já sem imposto.', big: true, onChanged: (_) => setState(() {})),
                QuickValues(controller: _valor, options: [for (final v in const ['1.000', '5.000', '10.000', '20.000']) ('R\$ $v', v)], onPicked: () => setState(() {})),
                const SizedBox(height: 20),
                ..._resultado(context),
                ..._presos(context),
              ]),
            ),
          ),
        ),
      );

  List<Widget> _resultado(BuildContext context) {
    final cents = parseCents(_valor.text);
    final c = widget.s.carteira!;
    final (livre, duvida) = c.livreHoje();
    if (cents == null || cents <= 0) {
      return [
        Box(
          child: Column(children: [
            KV('Livre para resgatar hoje', money(livre), bold: true),
            if (duvida > 0.005) KV('Falta confirmar no banco', money(duvida)),
          ]),
        ),
      ];
    }
    final quer = cents / 100;
    final opcoes = c.ondeTirar(quer);
    if (opcoes.isNotEmpty) {
      return [
        for (final (nome, grupo) in [
          ('Livres para resgatar hoje', [for (final o in opcoes) if (o.t.livre(c.hoje) == true) o]),
          ('Falta confirmar', [for (final o in opcoes) if (o.t.livre(c.hoje) == null) o]),
        ])
          if (grupo.isNotEmpty) ...[
            Text(nome, style: Theme.of(context).textTheme.titleLarge),
            if (grupo.length > 1) const Text('Do menor imposto para o maior.', style: TextStyle(fontSize: 16, color: P.apagado)),
            const SizedBox(height: 12),
            for (final o in grupo) ...[_Opcao(widget.s, o, pagina: context), const SizedBox(height: 12)],
          ],
        _aviso,
      ];
    }
    final tem = livre + duvida, juntos = c.juntar(quer), preso = c.total().net >= quer;
    if (juntos.isEmpty) {
      return [
        Notice(
          icon: Icons.info_outline,
          title: preso ? 'Uma parte ainda está presa' : 'É mais do que você tem',
          text: 'Resgatando ${preso ? 'o que dá' : 'tudo'} hoje, cairiam ${money(tem)} na sua conta. Faltam ${money(quer - tem)}.',
        ),
      ];
    }
    final imposto = juntos.fold(0.0, (a, o) => a + o.conta.imposto), renda = juntos.fold(0.0, (a, o) => a + o.rendaPerdida);
    return [
      Text('Juntando ${juntos.length} títulos', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      const Text('Nenhum título sozinho tem esse valor. A conta começa pelos livres e pelos que pagam menos imposto.', style: TextStyle(fontSize: 16, color: P.apagado)),
      const SizedBox(height: 12),
      Box(
        child: Column(children: [
          KV('Imposto no total', money(imposto), bold: true),
          KV('Sua renda por mês cai', money(renda)),
        ]),
      ),
      const SizedBox(height: 12),
      for (final o in juntos) ...[_Opcao(widget.s, o, pagina: context, parte: true), const SizedBox(height: 12)],
      _aviso,
    ];
  }

  /// O que hoje não dá para resgatar, e quando fica livre.
  List<Widget> _presos(BuildContext context) {
    final presos = widget.s.carteira!.presos;
    if (presos.isEmpty) return const [];
    return [
      const SizedBox(height: 24),
      Text('Ainda não dá para resgatar', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      Box(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        child: Column(children: [
          for (final t in presos)
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 64,
              leading: const Icon(Icons.lock_clock_outlined, color: P.apagado),
              title: Text(t.nome, style: const TextStyle(fontSize: 18)),
              subtitle: Text(t.livreEm == null ? 'Preso' : 'Livre em ${dateBr(t.livreEm!)}', style: const TextStyle(fontSize: 16)),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TituloPage(widget.s, t.id))),
            ),
        ]),
      ),
    ];
  }

  static const _aviso = Text(
    'O imposto é uma estimativa com os valores de hoje. O app não faz o resgate: ele é pedido no banco ou na corretora.',
    style: TextStyle(fontSize: 15, color: P.apagado),
  );
}

class _Opcao extends StatelessWidget {
  final AppState s;
  final OpcaoResgate o;
  final BuildContext pagina; // continua na tela quando este cartão muda de grupo
  final bool parte; // um dos vários títulos juntados: mostra quanto cai na conta por ele
  const _Opcao(this.s, this.o, {required this.pagina, this.parte = false});

  /// O que pode mudar a escolha além do imposto.
  List<String> _notas() {
    final t = o.t, meta = s.data!.meta(t.metaId);
    final antes = t.vencimento != null && !o.venceu;
    return [
      if (o.venceu) t.vencimento == s.data!.hoje ? 'Vence hoje.' : 'Já venceu e parou de render.',
      if (o.diasIof case final n?) 'Ainda paga IOF, que acaba em $n ${n == 1 ? 'dia' : 'dias'}.',
      if (o.diasIr case final n?) 'O imposto cai em $n ${n == 1 ? 'dia' : 'dias'}.',
      if (antes && (t.produto == 'tesouro_ipca' || t.produto == 'tesouro_pre')) 'Antes do vencimento, o preço muda todo dia: pode cair mais ou menos na conta.',
      if (meta != null) 'Está guardado para: ${meta.nome}.',
    ];
  }

  @override
  Widget build(BuildContext context) => Box(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TituloPage(s, o.t.id))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(o.t.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta))),
            const Icon(Icons.chevron_right, color: P.apagado),
          ]),
          const SizedBox(height: 4),
          if (parte) KV('Na sua conta', money(o.conta.liquido), bold: true),
          KV('Imposto', o.conta.imposto > 0.005 ? money(o.conta.imposto) : 'Nenhum', bold: true, color: o.conta.imposto > 0.005 ? null : P.verde),
          KV(o.conta.tudo ? 'Resgatar tudo (bruto)' : 'Resgatar (bruto)', money(o.conta.bruto)),
          KV('Sua renda por mês cai', money(o.rendaPerdida)),
          for (final x in _notas()) Padding(padding: const EdgeInsets.only(top: 4), child: Text(x, style: const TextStyle(fontSize: 16, color: P.douradoTexto))),
          if (o.t.livre(s.data!.hoje) == null) _Pergunta(s, o.t, pagina),
        ]),
      );
}

/// "Quando dá para resgatar?", respondida com um toque: o app guarda no título e não pergunta de novo.
class _Pergunta extends StatelessWidget {
  final AppState s;
  final Titulo t;
  final BuildContext pagina; // a resposta tira este cartão do lugar: os avisos saem pela tela
  const _Pergunta(this.s, this.t, this.pagina);

  Future<void> _marca(String saque) async {
    final err = await s.run(() => s.store.marcaSaque(t.id, saque));
    if (!pagina.mounted) return;
    err == null ? showDesfazer(pagina, s, 'Anotado em ${t.nome}.') : showMsg(pagina, err);
  }

  Future<void> _data(BuildContext context) async {
    final amanha = DateTime.parse(addDays(s.data!.hoje, 1)), fim = DateTime.parse(t.vencimento ?? '2090-12-31');
    final d = await showDatePicker(context: context, initialDate: amanha, firstDate: amanha, lastDate: fim.isBefore(amanha) ? amanha : fim, helpText: 'Livre a partir de');
    if (d != null) await _marca(isoDate(d));
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Divider(height: 24),
        const Text('Quando dá para resgatar?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: P.tinta)),
        const Text('Veja no app do banco: procure "liquidez".', style: TextStyle(fontSize: 16, color: P.apagado)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (nome, toque) in [
            ('Qualquer dia', () => _marca(saqueSempre)),
            ('Só no vencimento', () => _marca(saqueNoVencimento)),
            ('Depois de uma data', () => _data(context)),
          ])
            ActionChip(label: Text(nome, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: P.tinta)), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), onPressed: toque),
        ]),
      ]);
}
