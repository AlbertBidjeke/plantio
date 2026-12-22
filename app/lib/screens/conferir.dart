// Aviso do Início para um valor já gravado que parece errado (quase sempre o ponto de milhar lido como vírgula).
// Mostra um de cada vez, o mais recente primeiro; nada muda sem a pessoa tocar.

import 'package:material_ui/material_ui.dart';

import '../conferencia.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'metas_page.dart';
import 'titulo_page.dart';

class ConferirValores extends StatefulWidget {
  final AppState s;
  final List<Suspeito> suspeitos;
  const ConferirValores(this.s, this.suspeitos, {super.key});
  @override
  State<ConferirValores> createState() => _ConferirValoresState();
}

class _ConferirValoresState extends State<ConferirValores> {
  bool _busy = false;

  /// [cents] null: o valor está certo.
  Future<void> _responde(Suspeito x, int? cents) async {
    final s = widget.s;
    setState(() => _busy = true);
    final err = await s.run(() => s.store.confereValor(movId: x.mov?.id, metaId: x.meta?.id, cents: cents));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    showDesfazer(context, s, cents == null ? 'Certo, não pergunto mais.' : 'Corrigido para ${money(cents / 100)}.', cena: cents == null ? null : Cena.construindo);
  }

  void _digitar(Suspeito x) {
    final s = widget.s, m = x.mov;
    if (m == null) {
      editMeta(context, s, meta: x.meta, sugestao: x.sugestao);
      return;
    }
    final t = s.data!.titulo(m.tituloId);
    if (t != null) corrigeMov(context, s, t, m, sugestao: x.sugestao);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.suspeitos.first, n = widget.suspeitos.length;
    final m = x.mov;
    final valor = money(x.cents / 100, always: true);
    final onde = m == null
        ? 'A meta ${x.meta!.nome} está com o valor de $valor.'
        : '${switch (m.tipo) { 'resgate' => 'Resgate', 'saldo' => 'Saldo do extrato', _ => 'Aplicação' }} de $valor em ${widget.s.data!.titulo(m.tituloId)?.nome ?? 'um título'}, em ${dateBr(m.data)}.';
    final sug = x.sugestao;
    final motivo = sug == null
        ? 'É um valor muito baixo. Confira se está certo.'
        : sug > x.cents
            ? 'Uma versão antiga do app lia errado o ponto de milhar: "2.000" virava R\$\u00A02,00.'
            : 'É cem vezes mais do que você costuma aplicar: pode ter faltado a vírgula dos centavos.';
    return Box(
      color: P.avisoFundo,
      border: P.avisoBorda,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.rule, size: 30, color: P.douradoTexto),
          const SizedBox(width: 14),
          Expanded(child: Text(n == 1 ? 'Este valor está certo?' : 'Este valor está certo? (faltam $n)', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta))),
        ]),
        const SizedBox(height: 8),
        Text('$onde\n$motivo', style: const TextStyle(fontSize: 17, color: P.texto)),
        const SizedBox(height: 14),
        if (sug != null && x.exata)
          FilledButton(onPressed: _busy ? null : () => _responde(x, sug), child: Text('Corrigir para ${money(sug / 100, always: true)}', textAlign: TextAlign.center))
        else
          FilledButton(onPressed: _busy ? null : () => _digitar(x), child: const Text('Corrigir')),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _busy ? null : () => _responde(x, null), child: Text('$valor está certo', textAlign: TextAlign.center)),
        if (sug != null && x.exata) Center(child: LinkText('Digitar outro valor', onTap: _busy ? null : () => _digitar(x))),
      ]),
    );
  }
}
