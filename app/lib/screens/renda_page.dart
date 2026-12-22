// Renda, em perguntas: quanto rende por mês, quanto cai na conta, o que acontece se gastar, a meta de renda, quanto rendeu em cada mês
// e as taxas do dia (Selic, CDI e inflação), atualizadas sozinhas.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../carteira.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'imposto.dart';
import 'plano.dart';
import 'titulo_page.dart';

class RendaPage extends StatelessWidget {
  final AppState s;
  const RendaPage(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, c = s.carteira!;
    return Discreet(builder: (context) {
      final renda = c.rendaMensal();
      final real = c.rendaReal();
      final naConta = c.rendaNaConta(), proximos = c.proximosJuros();
      final total = c.total().gross;
      final em10 = total / math.pow(1 + ipca12m(d.ipca), 10); // o que o total de hoje vai comprar daqui a 10 anos
      final semMeta = d.pessoa.objetivo == 'metas'; // só quer juntar para planos: nunca escolheu uma renda
      final titulo = Theme.of(context).textTheme.titleLarge;
      return RefreshIndicator(
        onRefresh: s.load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 110), children: [
          Text('Renda', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 16),
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Quanto meu dinheiro rende?', style: titulo)),
                const SizedBox(width: 12),
                const Mascot(size: 72, cena: Cena.regando),
              ]),
              if (d.titulos.isEmpty)
                const Text('Registre o primeiro aporte e veja aqui quanto ele rende por mês.', style: _texto)
              else ...[
                Text(money0(renda), style: const TextStyle(fontFamily: serif, fontSize: 40, fontWeight: FontWeight.w700, color: P.marinho)),
                const Text('por mês, mais ou menos, já sem o imposto', style: _texto),
                const SizedBox(height: 14),
                if (naConta > 0.5) ...[
                  KV('Cai na sua conta', money0(naConta), bold: true, color: P.verde),
                  if (renda - naConta > 0.5) KV('Continua rendendo no título', money0(renda - naConta), bold: true),
                  const SizedBox(height: 8),
                  Text(
                    d.titulos.any((t) => t.juros == 'semestral')
                        ? 'É uma média por mês: os juros semestrais caem de uma vez, a cada seis meses.'
                        : 'O que não cai na conta vai somando no título até você resgatar ou ele vencer.',
                    style: _miudo,
                  ),
                ] else
                  const _Explica(Icons.savings_outlined, 'Esse dinheiro não cai na sua conta: vai somando dentro do título até você resgatar ou ele vencer.'),
              ],
            ]),
          ),
          if (proximos.isNotEmpty) ...[
            const SizedBox(height: 16),
            Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Próximos juros na conta', style: titulo),
                const SizedBox(height: 4),
                for (final (t, data, valor) in proximos.take(6))
                  InkWell(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TituloPage(s, t.id))),
                    child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: KV('${dateBr(data)} · ${t.nome}', money0(valor), bold: true)),
                  ),
                const Text('Valores aproximados, já sem imposto. O app desconta do título sozinho e o celular avisa no dia.', style: _miudo),
              ]),
            ),
          ],
          if (renda > 0) ...[
            const SizedBox(height: 16),
            Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('E se eu gastar o que rende?', style: titulo),
                const SizedBox(height: 12),
                if (real >= 1) ...[
                  _Item(Icons.check_circle_outline, P.verde, 'Gastar até ${money0(real)} por mês', 'O resto fica guardado e cobre a alta dos preços. Seu dinheiro não perde valor.'),
                  const SizedBox(height: 14),
                  _Item(Icons.trending_down, P.douradoTexto, 'Gastar os ${money0(renda)} inteiros', 'O total fica parado enquanto os preços sobem. Em 10 anos, os ${money0(total)} vão comprar o que hoje custa ${money0(em10)}.'),
                ] else
                  const _Item(Icons.trending_down, P.douradoTexto, 'Hoje, melhor não gastar', 'O que rende só cobre a alta dos preços. Se gastar, o que você guardou perde valor.'),
              ]),
            ),
          ],
          CorrigirPlano(s),
          const SizedBox(height: 16),
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (semMeta) ...[
                Text('Quer planejar a aposentadoria?', style: titulo),
                const SizedBox(height: 8),
                const Text('Diga quanto quer juntar ou quanto quer por mês, e o app mostra quando você chega lá.', style: _texto),
                LinkText('Fazer meu plano', onTap: () => openPlano(context, s)),
              ] else
                ..._plano(context, titulo),
            ]),
          ),
          if (d.titulos.isNotEmpty) ...[
            const SizedBox(height: 16),
            Box(child: _Meses(c.monthlyEarnings(), ano: d.hoje.substring(0, 4), noAno: c.earningsOfYear(int.parse(d.hoje.substring(0, 4))))),
            const SizedBox(height: 16),
            Box(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 72,
                leading: const Icon(Icons.request_quote_outlined, size: 30, color: P.douradoTexto),
                title: const Text('Resumo para o Imposto de Renda'),
                subtitle: const Text('Saldos em 31/12 e o que você resgatou no ano.', style: TextStyle(fontSize: 16)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openImposto(context, s),
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text('Taxas de hoje, ao ano', style: titulo),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _Taxa('Selic', c.curves.selicMetaNow())),
            const SizedBox(width: 10),
            Expanded(child: _Taxa('CDI', c.curves.cdiAnnualNow())),
            const SizedBox(width: 10),
            Expanded(child: _Taxa('Inflação', ipca12m(d.ipca))),
          ]),
          const SizedBox(height: 10),
          const Text('O app atualiza sozinho. A Selic e o CDI dizem quanto a renda fixa rende; a inflação é quanto os preços subiram em 12 meses.', style: _miudo),
        ]),
      );
    });
  }

  /// O plano: quanto do caminho já foi e quando chega (ou quanto guardar, se há uma data).
  List<Widget> _plano(BuildContext context, TextStyle? titulo) {
    final d = s.data!, c = s.carteira!, p = d.pessoa;
    final (:total, :feito) = c.plano();
    final base = c.ritmo(), mais = (base * 1.5 / 100).round() * 100.0;
    final mes = d.hoje.substring(0, 7);
    final prazo = (p.planoPrazo ?? '').compareTo(mes) > 0 ? p.planoPrazo : null;
    String? chega(double v) => total == null ? null : c.mesQueChega(total, v);
    final mes1 = chega(base), mes2 = chega(mais);
    final precisa = prazo == null || total == null ? null : c.porMesAte(total, prazo);
    return [
      Text(p.porTotal ? 'Meu plano: juntar ${money0(total!, always: true)}' : 'Meu plano: ${money0(p.rendaAlvo, always: true)} por mês', style: titulo),
      const SizedBox(height: 12),
      Bar(feito, height: 14),
      const SizedBox(height: 12),
      Text(fraseDoPlano(c), style: _texto),
      if (p.outrasRendasCents > 0) ...[
        const SizedBox(height: 6),
        Text('Com o INSS e outras rendas, são ${money0((p.rendaAlvoCents + p.outrasRendasCents) / 100, always: true)} por mês.', style: _texto),
      ],
      if (p.porTotal) ...[
        const SizedBox(height: 6),
        Text('Esse total rende uns ${estimado(c.rendaDe(total!))} por mês.', style: _texto),
      ],
      if (feito < 1) ...[
        const SizedBox(height: 16),
        const Text('Quando eu chego lá?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
        const SizedBox(height: 4),
        if (precisa != null) KV(precisa == 0 ? 'Só deixando rendendo' : 'Guardando ${money0(precisa)} por mês', monthLong(prazo!), bold: true),
        if (precisa != 0) KV('Guardando ${money0(base, always: true)} por mês${c.temMedia ? ' (sua média)' : ''}', _quando(mes1), bold: true),
        if (precisa == null) ...[
          KV('Guardando ${money0(mais, always: true)} por mês', _quando(mes2), bold: true),
          if (mes1 != null && mes2 != null && _antes(mes1, mes2).isNotEmpty)
            Text('Com ${money0(mais - base, always: true)} a mais por mês, você chega ${_antes(mes1, mes2)} antes.', style: _texto),
        ],
        if (p.planoPrazo != null && prazo == null) const Text('A data que você escolheu já passou. Escolha outra em "Mudar meu plano".', style: _texto),
        const SizedBox(height: 8),
        const Text(avisoDaConta, style: _miudo),
      ],
      LinkText('Mudar meu plano', onTap: () => openPlano(context, s)),
    ];
  }

  static const _texto = TextStyle(fontSize: 17, color: P.texto);
  static const _miudo = TextStyle(fontSize: 16, color: P.apagado);

  static String _quando(String? ym) => ym == null ? 'mais de 50 anos' : monthLong(ym);

  static String _antes(String a, String b) {
    final n = (int.parse(a.substring(0, 4)) * 12 + int.parse(a.substring(5, 7))) - (int.parse(b.substring(0, 4)) * 12 + int.parse(b.substring(5, 7)));
    if (n <= 0) return '';
    if (n < 12) return '$n ${n == 1 ? 'mês' : 'meses'}';
    final anos = n ~/ 12, resto = n % 12;
    return '$anos ${anos == 1 ? 'ano' : 'anos'}${resto == 0 ? '' : ' e $resto ${resto == 1 ? 'mês' : 'meses'}'}';
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final Color cor;
  final String titulo, texto;
  const _Item(this.icon, this.cor, this.titulo, this.texto);
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 28, color: cor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
            const SizedBox(height: 2),
            Text(texto, style: RendaPage._texto),
          ]),
        ),
      ]);
}

class _Explica extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Explica(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: P.avisoFundo, borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 26, color: P.douradoTexto),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 17, color: P.tinta))),
        ]),
      );
}

/// Quanto rendeu em cada mês: toca-se numa barra e o valor dela aparece escrito.
class _Meses extends StatefulWidget {
  final List<MonthEarn> meses;
  final String ano;
  final double noAno;
  const _Meses(this.meses, {required this.ano, required this.noAno});
  @override
  State<_Meses> createState() => _MesesState();
}

class _MesesState extends State<_Meses> {
  String? _mes; // null: o mês de agora

  @override
  Widget build(BuildContext context) {
    final meses = widget.meses;
    final maximo = meses.fold(0.0, (a, m) => math.max(a, m.earned));
    final atual = meses.last, visto = meses.firstWhere((m) => m.month == _mes, orElse: () => atual);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Quanto rendeu em cada mês?', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      const Text('Toque em uma barra para ver o mês.', style: RendaPage._miudo),
      const SizedBox(height: 14),
      Text('${_maiuscula(monthLong(visto.month))}${visto == atual ? ', até hoje' : ''}', style: RendaPage._texto),
      Text(money0(visto.earned), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: P.marinho)),
      const SizedBox(height: 10),
      SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final m in meses)
            Expanded(
              child: Semantics(
                button: true,
                selected: m == visto,
                label: '${monthLong(m.month)}: ${money0(m.earned)}',
                child: GestureDetector(
                  key: ValueKey(m.month),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _mes = m.month),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: FractionallySizedBox(
                      heightFactor: maximo <= 0 ? 0.02 : (m.earned / maximo).clamp(0.02, 1.0),
                      alignment: Alignment.bottomCenter,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: m == visto ? P.dourado : P.marinho,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 6),
      ExcludeSemantics(
        child: Row(children: [
          for (final (i, m) in meses.indexed)
            Expanded(
              child: Text(i % 3 == 0 || i == meses.length - 1 ? monthShort('${m.month}-01').split('/').first : '', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: P.apagado)),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      KV('Total de ${widget.ano}', money0(widget.noAno), bold: true),
      const Text('Aqui os valores são antes do imposto, que só é cobrado no resgate. Por isso ficam maiores que a conta lá de cima.', style: RendaPage._miudo),
    ]);
  }

  static String _maiuscula(String x) => x[0].toUpperCase() + x.substring(1);
}

class _Taxa extends StatelessWidget {
  final String nome;
  final double valor;
  const _Taxa(this.nome, this.valor);
  @override
  Widget build(BuildContext context) => Box(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(children: [
          Text(nome, style: const TextStyle(fontSize: 15, color: P.apagado)),
          const SizedBox(height: 2),
          FittedBox(child: Text(pct(valor), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: P.marinho))),
        ]),
      );
}
