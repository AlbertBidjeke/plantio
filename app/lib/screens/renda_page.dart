// Renda mensal: quanto o dinheiro rende por mês, o caminho até a renda desejada, o rendimento de cada mês
// e as taxas do dia (Selic, CDI e inflação), atualizadas sozinhas.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'imposto.dart';

class RendaPage extends StatelessWidget {
  final AppState s;
  const RendaPage(this.s, {super.key});

  Future<void> _editAlvo(BuildContext context) async {
    final ctrl = TextEditingController(text: (s.data!.pessoa.rendaAlvoCents ~/ 100).toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renda que você quer'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Quanto por mês você quer que o dinheiro pague, sem mexer no que guardou?', style: TextStyle(fontSize: 17)),
          const SizedBox(height: 16),
          MoneyField(controller: ctrl, label: 'Por mês'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(64, 48)), onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
        ],
      ),
    );
    final cents = parseCents(ctrl.text);
    ctrl.dispose();
    if (ok != true || !context.mounted) return;
    if (cents == null || cents < 10000) return showMsg(context, 'Digite um valor de pelo menos R\$ 100.');
    final err = await s.run(() => s.store.updateMe(targetCents: cents));
    if (err != null && context.mounted) showMsg(context, err);
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data!, c = s.carteira!;
    return Discreet(builder: (context) {
      final renda = c.rendaMensal();
      final real = c.rendaReal();
      final alvo = d.pessoa.rendaAlvo;
      final media = c.avgContribution();
      final base = media >= 100 ? (media / 100).round() * 100.0 : 1000.0;
      final mais = (base * 1.5 / 100).round() * 100.0;
      final mes1 = c.monthReaching(alvo, base);
      final mes2 = c.monthReaching(alvo, mais);
      final meses = c.monthlyEarnings();
      final maxMes = meses.fold(0.0, (a, m) => math.max(a, m.earned));
      final ano = int.parse(d.hoje.substring(0, 4));
      final noAno = c.earningsOfYear(ano);
      final selic = c.curves.selicMetaNow();
      final infl = ipca12m(d.ipca);
      return RefreshIndicator(
        onRefresh: s.load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 110), children: [
          Text('Renda mensal', style: Theme.of(context).textTheme.headlineMedium),
          const Text('Quanto o seu dinheiro trabalha por você', style: TextStyle(fontSize: 17, color: P.apagado)),
          const SizedBox(height: 16),
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                Expanded(child: Text('Rende por mês, já sem imposto', style: TextStyle(fontSize: 17, color: P.apagado))),
                SizedBox(width: 12),
                Mascot(size: 72, cena: Cena.regando),
              ]),
              Text(money0(renda), style: const TextStyle(fontFamily: serif, fontSize: 40, fontWeight: FontWeight.w700, color: P.marinho)),
              Text(
                '${alvo <= 0 ? 0 : (renda / alvo * 100).floor()}% da meta · Meta: ${money0(alvo, always: true)}',
                style: const TextStyle(fontSize: 17, color: P.texto),
              ),
              const SizedBox(height: 4),
              Text('Acima da inflação: ${money0(real)} por mês. O resto repõe o poder de compra.', style: const TextStyle(fontSize: 16, color: P.apagado)),
              LinkText('Mudar a renda que eu quero', onTap: () => _editAlvo(context)),
            ]),
          ),
          const SizedBox(height: 24),
          Text('O caminho até ${money0(alvo, always: true)}', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (renda >= alvo)
            const Box(child: Text('Você já chegou: o rendimento paga a renda que você quer. Agora é proteger o que plantou.', style: TextStyle(fontSize: 17)))
          else
            Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Passo(
                  1,
                  TextSpan(children: [
                    TextSpan(text: media >= 100 ? 'Aportando ' : 'Se aportar '),
                    TextSpan(text: money0(base, always: true), style: const TextStyle(fontWeight: FontWeight.w700, color: P.tinta)),
                    TextSpan(text: media >= 100 ? ' por mês (sua média) e reaplicando os rendimentos, você chega lá em ' : ' por mês e reaplicar os rendimentos, chega lá em '),
                    TextSpan(text: mes1 == null ? 'mais de 50 anos' : monthShort(mes1), style: const TextStyle(fontWeight: FontWeight.w700, color: P.douradoTexto)),
                    const TextSpan(text: '.'),
                  ]),
                ),
                const SizedBox(height: 14),
                _Passo(
                  2,
                  TextSpan(children: [
                    const TextSpan(text: 'Aportando '),
                    TextSpan(text: money0(mais, always: true), style: const TextStyle(fontWeight: FontWeight.w700, color: P.tinta)),
                    const TextSpan(text: ', chega em '),
                    TextSpan(text: mes2 == null ? 'mais de 50 anos' : monthShort(mes2), style: const TextStyle(fontWeight: FontWeight.w700, color: P.douradoTexto)),
                    if (mes1 != null && mes2 != null && mes1 != mes2) TextSpan(text: ', ${_antes(mes1, mes2)} antes.') else const TextSpan(text: '.'),
                  ]),
                ),
                const SizedBox(height: 14),
                const Text('Conta feita com as taxas de hoje. O app refaz sozinho a cada dia.', style: TextStyle(fontSize: 15, color: P.apagado)),
              ]),
            ),
          const SizedBox(height: 24),
          Text('Rendimento de cada mês', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                height: 150,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final m in meses)
                    Expanded(
                      child: Semantics(
                        label: '${monthName('${m.month}-01')}: ${money0(m.earned)}',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: FractionallySizedBox(
                            heightFactor: maxMes <= 0 ? 0.02 : math.max(0.02, m.earned / maxMes),
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              decoration: BoxDecoration(
                                color: m == meses.last ? P.dourado : P.marinho,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 6),
              Row(children: [
                for (final (i, m) in meses.indexed)
                  Expanded(
                    child: Text(i % 3 == 0 || i == meses.length - 1 ? monthShort('${m.month}-01').split('/').first : '',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: P.apagado)),
                  ),
              ]),
              const SizedBox(height: 14),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Em $ano o dinheiro rendeu '),
                  TextSpan(text: money0(noAno), style: const TextStyle(fontWeight: FontWeight.w700, color: P.tinta)),
                  const TextSpan(text: ', sem você fazer nada.'),
                ]),
                style: const TextStyle(fontSize: 17, color: P.texto),
              ),
            ]),
          ),
          if (d.titulos.isNotEmpty) ...[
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
          Row(children: [
            Expanded(child: _Taxa('Selic', selic)),
            const SizedBox(width: 10),
            Expanded(child: _Taxa('CDI', c.curves.cdiAnnualNow())),
            const SizedBox(width: 10),
            Expanded(child: _Taxa('Inflação', infl)),
          ]),
          const SizedBox(height: 10),
          const Text('Taxas ao ano, atualizadas sozinhas pelo Banco Central e pelo IBGE. A Selic é a meta do Copom; o CDI e o Tesouro Selic rendem cerca de 0,10 abaixo dela. A inflação é a dos últimos 12 meses.',
              style: TextStyle(fontSize: 15, color: P.apagado)),
        ]),
      );
    });
  }

  static String _antes(String a, String b) {
    final n = (int.parse(a.substring(0, 4)) * 12 + int.parse(a.substring(5, 7))) - (int.parse(b.substring(0, 4)) * 12 + int.parse(b.substring(5, 7)));
    if (n <= 0) return '';
    if (n < 12) return '$n ${n == 1 ? 'mês' : 'meses'}';
    final anos = n ~/ 12, resto = n % 12;
    return '$anos ${anos == 1 ? 'ano' : 'anos'}${resto == 0 ? '' : ' e $resto ${resto == 1 ? 'mês' : 'meses'}'}';
  }
}

class _Passo extends StatelessWidget {
  final int n;
  final TextSpan text;
  const _Passo(this.n, this.text);
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(radius: 16, backgroundColor: P.marinho, child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
        const SizedBox(width: 12),
        Expanded(child: Text.rich(text, style: const TextStyle(fontSize: 17, color: P.texto))),
      ]);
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
