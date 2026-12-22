// Aba Dicas: dicas gerais para não cair em golpes e para investir melhor.

import 'package:material_ui/material_ui.dart';

import '../dicas.dart';
import '../theme.dart';
import '../widgets.dart';

class DicasPage extends StatefulWidget {
  final String hoje;
  final VoidCallback? onComparar; // abre o comparador de LCI com CDB
  const DicasPage({super.key, required this.hoje, this.onComparar});
  @override
  State<DicasPage> createState() => _DicasPageState();
}

class _DicasPageState extends State<DicasPage> {
  bool _golpes = true;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final hoje = dicaDoDia(widget.hoje);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 110), children: [
      Text('Dicas', style: t.headlineMedium),
      const Text('Para proteger e cuidar do seu dinheiro', style: TextStyle(fontSize: 17, color: P.apagado)),
      const SizedBox(height: 16),
      Text('Dica de hoje', style: t.titleLarge),
      const SizedBox(height: 8),
      Box(
        color: P.avisoFundo,
        border: P.avisoBorda,
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          Mascot(size: 72, cena: golpes.contains(hoje) ? Cena.descansando : Cena.plantando),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hoje.titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
              const SizedBox(height: 4),
              Text(hoje.resumo, style: const TextStyle(fontSize: 17, color: P.texto)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 24),
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: true, label: Text('Evitar golpes')),
          ButtonSegment(value: false, label: Text('Investir melhor')),
        ],
        selected: {_golpes},
        showSelectedIcon: false,
        onSelectionChanged: (v) => setState(() => _golpes = v.first),
      ),
      const SizedBox(height: 16),
      if (!_golpes && widget.onComparar != null) ...[
        Box(
          padding: const EdgeInsets.all(18),
          onTap: widget.onComparar,
          child: const Row(children: [
            Icon(Icons.balance, size: 34, color: P.douradoTexto),
            SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LCI ou CDB?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: P.tinta)),
                Text('Veja qual deixa mais no seu bolso', style: TextStyle(fontSize: 16, color: P.texto)),
              ]),
            ),
            Icon(Icons.chevron_right, color: P.apagado),
          ]),
        ),
        const SizedBox(height: 12),
      ],
      for (final d in _golpes ? golpes : investir) ...[_DicaCard(d, key: ValueKey(d.titulo)), const SizedBox(height: 12)],
      const Text(
        'Dicas gerais, para aprender. Não são recomendação de investimento para o seu caso. Regras conferidas em $conferidoEm.',
        style: TextStyle(fontSize: 15, color: P.apagado),
      ),
    ]);
  }
}

/// Mostra a frase principal; o toque abre os detalhes.
class _DicaCard extends StatefulWidget {
  final Dica d;
  const _DicaCard(this.d, {super.key});
  @override
  State<_DicaCard> createState() => _DicaCardState();
}

class _DicaCardState extends State<_DicaCard> {
  bool _aberta = false;
  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    return Semantics(
      button: true,
      expanded: _aberta,
      child: Box(
        padding: const EdgeInsets.all(18),
        onTap: () => setState(() => _aberta = !_aberta),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(d.titulo, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta))),
            Icon(_aberta ? Icons.expand_less : Icons.expand_more, color: P.apagado),
          ]),
          const SizedBox(height: 4),
          Text(d.resumo, style: const TextStyle(fontSize: 17, color: P.texto)),
          if (_aberta) ...[
            const SizedBox(height: 8),
            for (final p in d.pontos) _Item(p),
            if (d.fonte != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Fonte: ${d.fonte}', style: const TextStyle(fontSize: 15, color: P.apagado))),
          ],
        ]),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  final String texto;
  const _Item(this.texto);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 9, right: 10), child: CircleAvatar(radius: 3.5, backgroundColor: P.dourado)),
          Expanded(child: Text(texto, style: const TextStyle(fontSize: 17, height: 1.4, color: P.texto))),
        ]),
      );
}
