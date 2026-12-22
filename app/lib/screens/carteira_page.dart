// Carteira: total bruto ou "se sacar hoje", a divisão por tipo, os títulos e a proteção do FGC.

import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'aporte.dart';
import 'preciso.dart';
import 'titulo_page.dart';

class CarteiraPage extends StatefulWidget {
  final AppState s;
  const CarteiraPage(this.s, {super.key});
  @override
  State<CarteiraPage> createState() => _CarteiraPageState();
}

class _CarteiraPageState extends State<CarteiraPage> {
  bool _liquido = false; // "Se sacar hoje": já sem IR e IOF
  bool _encerrados = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final d = s.data!, c = s.carteira!;
    return Discreet(builder: (context) {
      final total = c.total();
      final partes = c.byProduct(net: _liquido);
      final soma = partes.fold(0.0, (a, p) => a + p.$2);
      final abertos = c.abertos..sort((a, b) => c.snapOf(b).gross.compareTo(c.snapOf(a).gross));
      final fechados = [for (final t in d.titulos) if (!abertos.contains(t)) t];
      final fgc = c.fgc();
      return RefreshIndicator(
        onRefresh: s.load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 110), children: [
          Text('Sua carteira', style: Theme.of(context).textTheme.headlineMedium),
          const Text('Só renda fixa, tudo num lugar só', style: TextStyle(fontSize: 17, color: P.apagado)),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Valor bruto')), ButtonSegment(value: true, label: Text('Se sacar hoje'))],
            selected: {_liquido},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _liquido = v.first),
          ),
          const SizedBox(height: 16),
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_liquido ? 'Se você sacasse tudo hoje, já sem imposto' : 'Quanto seus títulos valem hoje',
                  style: const TextStyle(fontSize: 17, color: P.apagado)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(money(_liquido ? total.net : total.gross), style: const TextStyle(fontFamily: serif, fontSize: 34, fontWeight: FontWeight.w700, color: P.marinho)),
              ),
              if (_liquido && total.tax > 0)
                Text('${money(total.tax)} de imposto (IR e IOF) sairiam no saque', style: const TextStyle(fontSize: 16, color: P.apagado))
              else
                Text('Você aplicou ${money(total.invested)} · rendeu ${money(total.earnings)}', style: const TextStyle(fontSize: 16, color: P.apagado)),
              if (soma > 0) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 18,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (final p in partes) Expanded(flex: (p.$2 / soma * 1000).round().clamp(1, 1000), child: ColoredBox(color: P.produtos[p.$1] ?? P.apagado)),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 16, runSpacing: 8, children: [
                  for (final p in partes)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 14, height: 14, decoration: BoxDecoration(color: P.produtos[p.$1], borderRadius: BorderRadius.circular(4))),
                      const SizedBox(width: 6),
                      Text('${produtos[p.$1]} ${(p.$2 / soma * 100).round()}%', style: const TextStyle(fontSize: 16, color: P.texto)),
                    ]),
                ]),
              ],
            ]),
          ),
          if (abertos.isNotEmpty) ...[
            const SizedBox(height: 16),
            Box(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 72,
                leading: const Icon(Icons.savings_outlined, size: 30, color: P.douradoTexto),
                title: const Text('Preciso de dinheiro'),
                subtitle: const Text('Compare de qual título sai menos imposto.', style: TextStyle(fontSize: 16)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPreciso(context, s),
              ),
            ),
          ],
          const SizedBox(height: 24),
          SectionTitle('Seus títulos', action: 'Novo aporte', onAction: () => openAporte(context, s)),
          const SizedBox(height: 8),
          if (abertos.isEmpty)
            Box(
              onTap: () => openAporte(context, s),
              child: const Row(children: [
                Mascot(size: 72, cena: Cena.guardando),
                SizedBox(width: 14),
                Expanded(child: Text('Nenhum título ainda. Registre o primeiro aporte: um Tesouro, um CDB ou uma LCI.', style: TextStyle(fontSize: 17, color: P.texto))),
              ]),
            ),
          for (final t in abertos) ...[_TituloCard(s, t, liquido: _liquido), const SizedBox(height: 12)],
          if (fechados.isNotEmpty) ...[
            TextButton.icon(
              onPressed: () => setState(() => _encerrados = !_encerrados),
              icon: Icon(_encerrados ? Icons.expand_less : Icons.expand_more),
              label: Text('${fechados.length} ${fechados.length == 1 ? 'título resgatado' : 'títulos resgatados'}'),
            ),
            if (_encerrados) for (final t in fechados) ...[_TituloCard(s, t, liquido: _liquido), const SizedBox(height: 12)],
          ],
          if (fgc.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Proteção do FGC', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text('Até R\$ 250 mil por banco estão protegidos (CDB, LCI e LCA somados). O Tesouro Direto é garantido pelo governo.',
                style: TextStyle(fontSize: 16, color: P.apagado)),
            const SizedBox(height: 12),
            Box(
              child: Column(children: [
                for (final b in fgc) ...[
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
                      Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${money0(b.value)} de 250 mil', style: TextStyle(fontSize: 16, color: b.share >= 0.8 ? P.douradoTexto : P.apagado, fontWeight: b.share >= 0.8 ? FontWeight.w700 : null)),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Bar(b.share, color: b.share > 1 ? P.vermelho : (b.share >= 0.8 ? P.dourado : P.marinho), height: 10),
                  if (b != fgc.last) const SizedBox(height: 16),
                ],
              ]),
            ),
          ],
        ]),
      );
    });
  }
}

class _TituloCard extends StatelessWidget {
  final AppState s;
  final Titulo t;
  final bool liquido;
  const _TituloCard(this.s, this.t, {required this.liquido});

  @override
  Widget build(BuildContext context) {
    final c = s.carteira!, d = s.data!;
    final snap = c.snapOf(t);
    String? alerta;
    if (t.vencimento != null) {
      final dias = daysBetween(d.hoje, t.vencimento!);
      if (dias < 0 && snap.gross > 0.005) {
        alerta = 'Venceu em ${dateBr(t.vencimento!)}: registre o resgate';
      } else if (dias >= 0 && dias <= 30) {
        alerta = dias == 0 ? 'Vence hoje' : 'Vence em $dias dias';
      }
    }
    final ir = c.irSoon().where((x) => x.$1.id == t.id).firstOrNull;
    return Box(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TituloPage(s, t.id))),
      child: Row(children: [
        Container(width: 6, height: 54, decoration: BoxDecoration(color: P.produtos[t.produto], borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(t.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              const SizedBox(width: 8),
              Text(money0(liquido ? snap.net : snap.gross), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.marinho)),
            ]),
            const SizedBox(height: 2),
            Text('${t.rendeComo}${t.vencimento == null ? '' : ' · vence ${monthShort(t.vencimento!)}'}${c.calcs[t.id]!.irLongoPrazo(c.hoje) == 0 ? ' · sem IR' : ''}',
                style: const TextStyle(fontSize: 16, color: P.apagado)),
            if (alerta != null)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(alerta, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: P.douradoTexto))),
            if (ir != null && alerta == null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Imposto menor em ${ir.$2} ${ir.$2 == 1 ? 'dia' : 'dias'}: se for resgatar, espere', style: const TextStyle(fontSize: 15, color: P.verde)),
              ),
          ]),
        ),
        const Icon(Icons.chevron_right, color: P.apagado),
      ]),
    );
  }
}
