// Botão Registrar: "Apliquei" ou "Resgatei"; no resgate, de qual título saiu o dinheiro.

import 'package:material_ui/material_ui.dart';

import '../bancos.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'aporte.dart';
import 'resgate.dart';

Future<void> openRegistrar(BuildContext context, AppState s) async {
  final abertos = s.carteira!.abertos;
  if (abertos.isEmpty) return openAporte(context, s); // sem títulos, não há o que resgatar
  final resgate = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: P.creme,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('O que você fez?', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 16),
          _Escolha(Icons.south_west, 'Apliquei', 'Coloquei dinheiro em um título', () => Navigator.pop(ctx, false)),
          const SizedBox(height: 12),
          _Escolha(Icons.north_east, 'Resgatei', 'Tirei dinheiro de um título', () => Navigator.pop(ctx, true)),
        ]),
      ),
    ),
  );
  if (resgate == null || !context.mounted) return;
  if (!resgate) return openAporte(context, s);
  if (abertos.length == 1) return openResgate(context, s, abertos.single);
  await Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => DeQualPage(s)));
}

/// Na volta do app de um banco: aplicou, resgatou ou só olhou?
Future<void> perguntaDaVolta(BuildContext context, AppState s, AppBanco banco) async {
  final abertos = s.carteira!.abertos;
  final resgate = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: P.creme,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Aplicou agora?', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text('Você voltou do app ${banco.nome}.', style: const TextStyle(fontSize: 17, color: P.texto)),
          const SizedBox(height: 16),
          _Escolha(Icons.south_west, 'Apliquei', 'Registrar o que coloquei', () => Navigator.pop(ctx, false)),
          if (abertos.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Escolha(Icons.north_east, 'Resgatei', 'Registrar o que tirei', () => Navigator.pop(ctx, true)),
          ],
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Só olhei')),
        ]),
      ),
    ),
  );
  if (resgate == null || !context.mounted) return;
  if (!resgate) return openAporte(context, s, banco: banco);
  final dele = [for (final t in abertos) if (tituloDoApp(banco, t)) t];
  if (dele.length == 1) return openResgate(context, s, dele.single);
  if (abertos.length == 1) return openResgate(context, s, abertos.single);
  await Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => DeQualPage(s)));
}

class _Escolha extends StatelessWidget {
  final IconData icon;
  final String titulo, texto;
  final VoidCallback onTap;
  const _Escolha(this.icon, this.titulo, this.texto, this.onTap);
  @override
  Widget build(BuildContext context) => Box(
        onTap: onTap,
        child: Row(children: [
          Icon(icon, size: 32, color: P.douradoTexto),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: P.tinta)),
              Text(texto, style: const TextStyle(fontSize: 17, color: P.texto)),
            ]),
          ),
          const Icon(Icons.chevron_right, color: P.apagado),
        ]),
      );
}

/// De qual título saiu o dinheiro: os vencidos primeiro, depois os livres, os que falta confirmar e os presos.
class DeQualPage extends StatelessWidget {
  final AppState s;
  const DeQualPage(this.s, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = s.carteira!, hoje = c.hoje;
    bool venceu(Titulo t) => t.vencimento != null && t.vencimento!.compareTo(hoje) <= 0;
    int grupo(Titulo t) => venceu(t) ? 0 : switch (t.livre(hoje)) { true => 1, null => 2, false => 3 };
    final titulos = [
      for (var g = 0; g < 4; g++)
        for (final t in c.abertos)
          if (grupo(t) == g) t,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('De qual título saiu?')),
      body: SafeArea(
        child: Discreet(
          builder: (context) => ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
            for (final t in titulos) ...[
              Box(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
                // troca de tela: depois de salvar, volta para onde a pessoa estava
                onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => ResgatePage(s, t))),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.nome, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta)),
                      const SizedBox(height: 2),
                      Text('Vale ${money(c.snapOf(t).net)}, já sem imposto', style: const TextStyle(fontSize: 16, color: P.texto)),
                      if (venceu(t)) Text('Venceu em ${dateBr(t.vencimento!)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: P.douradoTexto)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: P.apagado),
                ]),
              ),
              const SizedBox(height: 12),
            ],
          ]),
        ),
      ),
    );
  }
}
