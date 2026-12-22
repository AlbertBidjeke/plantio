import 'package:material_ui/material_ui.dart';

import '../carteira.dart';
import '../conferencia.dart';
import '../config.dart';
import '../dates.dart';
import '../format.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ajustes.dart';
import 'aniversarios.dart';
import 'bancos.dart';
import 'conferir.dart';
import 'consultor.dart';
import 'copia.dart';
import 'plano.dart';
import 'resgate.dart';
import 'titulo_page.dart';

/// Início: quanto a pessoa tem, quanto rende por mês, a renda que ela quer, o que vence e as metas.
class InicioPage extends StatelessWidget {
  final AppState s;
  final ValueChanged<int> goTo;
  const InicioPage(this.s, {super.key, required this.goTo});

  static String _hello() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Bom dia,' : (h < 18 ? 'Boa tarde,' : 'Boa noite,');
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data!, c = s.carteira!;
    return Discreet(
      builder: (context) {
        final total = c.total();
        final renda = c.rendaMensal();
        final plano = c.plano(), porTotal = d.pessoa.porTotal;
        final mesAtual = c.monthlyEarnings(n: 1).first.earned;
        final vencendo = c.vencendo();
        final metas = [for (final m in d.metas) c.metaInfo(m)];
        final fgc = [
          for (final b in c.fgc())
            if (b.share >= 0.8) b,
        ];
        final antigos = c.needBalance();
        final suspeitos = valoresSuspeitos(d);
        // quem quer juntar para metas vê as metas logo depois do total; quem quer renda, a renda
        final focoMetas = d.pessoa.objetivo == 'metas';
        List<Widget> rendaCard() => [
          const SizedBox(height: 16),
          Box(
            onTap: () => goTo(3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // com letra grande, o valor desce para a linha de baixo
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(porTotal ? 'Quanto quer juntar' : 'Sua meta de renda', style: Theme.of(context).textTheme.titleLarge),
                    Text(
                      porTotal ? money0(plano.total!, always: true) : '${money0(d.pessoa.rendaAlvo, always: true)}/mês',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: P.marinho),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Bar(plano.feito, height: 14),
                const SizedBox(height: 12),
                Text(
                  fraseDoPlano(c),
                  style: const TextStyle(fontSize: 17, color: P.texto),
                ),
                LinkText(plano.feito >= 1 ? 'Ver minha renda' : 'Ver quando eu chego lá'),
              ],
            ),
          ),
        ];
        List<Widget> metasCard() => [
          const SizedBox(height: 24),
          SectionTitle('Suas metas', action: 'Ver todas', onAction: () => goTo(2)),
          const SizedBox(height: 8),
          if (metas.isEmpty)
            Box(
              onTap: () => goTo(2),
              child: const Text('Uma viagem, uma reforma, um presente para os netos? Crie uma meta e ligue a ela os títulos que vão pagar por ela.', style: TextStyle(fontSize: 17, color: P.texto)),
            ),
          for (final m in metas.take(3)) ...[
            Box(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              onTap: () => goTo(2),
              child: Row(
                children: [
                  Casinha(m.progress, size: 64),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(m.meta.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Text(
                              '${(m.progress * 100).floor()}%',
                              style: const TextStyle(fontWeight: FontWeight.w700, color: P.marinho),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Bar(m.progress, color: P.dourado, height: 10),
                        const SizedBox(height: 10),
                        Text(
                          discreet.value ? 'Valores escondidos' : '${money0(m.value)} de ${money0(m.meta.alvo)}${m.meta.prazo == null ? '' : ' · ${monthShort(m.meta.prazo!)}'}',
                          style: const TextStyle(fontSize: 16, color: P.apagado),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ];
        return RefreshIndicator(
          onRefresh: s.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
            children: [
              Row(
                children: [
                  const Mascot(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_hello(), style: const TextStyle(fontSize: 16, color: P.apagado)),
                        // só o primeiro nome, para caber ao lado dos três botões
                        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(d.pessoa.nome.split(' ').first, style: Theme.of(context).textTheme.headlineSmall)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  _RoundButton(
                    icon: Icons.card_giftcard,
                    tooltip: 'Aniversários e presentes',
                    aviso: d.aniversarios.any((a) => daysBetween(d.hoje, a.proximo(d.hoje)) <= 7),
                    onTap: () => openAniversarios(context, s),
                  ),
                  const SizedBox(width: 6),
                  _RoundButton(
                    icon: discreet.value ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    tooltip: discreet.value ? 'Mostrar valores' : 'Esconder valores',
                    onTap: () => discreet.value = !discreet.value,
                  ),
                  const SizedBox(width: 6),
                  _RoundButton(
                    icon: Icons.settings_outlined,
                    tooltip: 'Ajustes',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AjustesPage(s))),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // --- cartão marinho: total e renda ---
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(color: P.marinho, borderRadius: BorderRadius.circular(24)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Tudo o que você guardou', style: TextStyle(fontSize: 17, color: P.azulClaro)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        money(total.gross),
                        style: const TextStyle(fontFamily: serif, fontSize: 40, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      discreet.value ? 'Valores escondidos' : (mesAtual >= 0 ? '+ ${money(mesAtual)} neste mês, até hoje' : '${money(mesAtual)} este mês'),
                      style: const TextStyle(fontSize: 17, color: P.verdeClaro),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(color: P.linhaMarinho),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Rende por mês, mais ou menos', style: TextStyle(fontSize: 16, color: P.azulClaro)),
                              Text(
                                money0(renda),
                                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: P.douradoClaro),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          flex: 2,
                          child: Text('já sem\no imposto', textAlign: TextAlign.right, style: TextStyle(fontSize: 14, color: P.azulClaro)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // valor gravado errado estraga todas as contas: vem antes de tudo
              if (suspeitos.isNotEmpty) ...[
                const SizedBox(height: 16),
                if (discreet.value)
                  const Notice(icon: Icons.rule, title: 'Há um valor para conferir', text: 'Toque no olho, no alto da tela, para mostrar os valores.')
                else
                  ConferirValores(s, suspeitos),
              ],
              MeusBancos(s),
              if (focoMetas) ...metasCard() else ...rendaCard(),
              // --- avisos ---
              CorrigirPlano(s),
              RitmoDoPlano(s),
              for (final a in d.aniversarios)
                if (daysBetween(d.hoje, a.proximo(d.hoje)) <= 7) ...[
                  const SizedBox(height: 16),
                  Notice(
                    icon: Icons.cake_outlined,
                    title: 'Aniversário de ${a.nome}',
                    text: '${diaMesBr(a.dia)}: ${quandoE(a.proximo(d.hoje), d.hoje)}.',
                    action: a.proximo(d.hoje) == d.hoje ? 'Dar parabéns' : 'Ver aniversários e presentes',
                    onAction: () => a.proximo(d.hoje) == d.hoje ? darParabens(context, a) : openAniversarios(context, s),
                  ),
                ],
              for (final t in vencendo) ...[
                const SizedBox(height: 16),
                Notice(
                  icon: Icons.event_outlined,
                  title: t.vencimento!.compareTo(d.hoje) < 0
                      ? 'Um título já venceu'
                      : (t.vencimento == d.hoje ? 'Um título vence hoje' : 'Um título vence em ${daysBetween(d.hoje, t.vencimento!)} dias'),
                  text: '${t.nome} · ${dateBr(t.vencimento!)}\n${money0(c.snapOf(t).net)} vão cair na sua conta (já sem imposto).',
                  action: t.vencimento!.compareTo(d.hoje) <= 0 ? 'Registrar o resgate' : 'Ver o título',
                  onAction: () => t.vencimento!.compareTo(d.hoje) <= 0
                      ? openResgate(context, s, t)
                      : Navigator.push(context, MaterialPageRoute(builder: (_) => TituloPage(s, t.id))),
                ),
              ],
              if (d.consultor case final k? when k.naHora(d.hoje) && d.titulos.isNotEmpty) ...[
                const SizedBox(height: 16),
                Notice(
                  icon: Icons.handshake_outlined,
                  title: 'Hora de falar com ${k.nome}',
                  text: k.ultimo == null ? 'Prepare o primeiro relatório da sua carteira.' : 'O último relatório é de ${dateBr(k.ultimo!)}. Veja o que mudou e mande um novo.',
                  action: 'Preparar o relatório',
                  onAction: () => openConsultor(context, s),
                ),
              ],
              for (final b in fgc) ...[
                const SizedBox(height: 16),
                Notice(
                  icon: Icons.shield_outlined,
                  title: b.value > fgcLimit ? 'Passou do limite do FGC' : 'Perto do limite do FGC',
                  text:
                      '${b.name} tem ${money0(b.value)} seus. O FGC garante até R\$ 250 mil por banco: '
                      '${b.value > fgcLimit ? 'o que passar disso fica sem garantia.' : 'no próximo aporte, prefira outro banco ou o Tesouro.'}',
                  action: 'Ver na carteira',
                  onAction: () => goTo(1),
                ),
              ],
              if (antigos.isNotEmpty) ...[
                const SizedBox(height: 16),
                Notice(
                  icon: Icons.receipt_long_outlined,
                  title: 'Informe o saldo de hoje',
                  text:
                      '${antigos.length == 1 ? '"${antigos.first.nome}" foi aplicado' : '${antigos.length} títulos foram aplicados'} antes do histórico de taxas do app. '
                      'Copie o saldo do extrato do banco para a conta ficar certa.',
                  action: 'Informar o saldo',
                  onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TituloPage(s, antigos.first.id))),
                ),
              ],
              if (s.copiaAuto case final c? when c.parou(d.hoje)) ...[
                const SizedBox(height: 16),
                Notice(
                  icon: Icons.sync_problem,
                  title: 'A cópia automática parou',
                  text: c.perdida
                      ? 'O arquivo da cópia sumiu ou o app perdeu o acesso a ele. Escolha o lugar de novo.'
                      : 'Faz dias que não consigo gravar a cópia ${c.onde}. Confira a internet ou escolha outro lugar.',
                  action: 'Escolher o lugar',
                  onAction: () => ligaCopiaAuto(context, s, mesmaSenha: true),
                ),
              ],
              // com a automática fora do celular, não é preciso lembrar de salvar outra
              if ((s.copiaAuto == null || s.copiaAuto!.local) && d.titulos.isNotEmpty && (s.store.lastCopy == null || daysBetween(s.store.lastCopy!, d.hoje) >= copyReminderDays)) ...[
                const SizedBox(height: 16),
                Notice(
                  icon: Icons.save_alt,
                  title: s.store.lastCopy == null ? 'Guarde uma cópia dos seus dados' : 'Hora de uma cópia nova',
                  text: s.store.lastCopy == null
                      ? 'Tudo fica só neste celular. Uma cópia com senha no Drive, que se atualiza sozinha, garante seus registros se o celular for perdido ou trocado.'
                      : 'A última cópia é de ${dateBr(s.store.lastCopy!)}. Com a cópia automática, os registros novos entram sozinhos.',
                  action: s.copiaAuto == null ? 'Ligar a cópia automática' : 'Mudar para o Drive',
                  onAction: () => ligaCopiaAuto(context, s, mesmaSenha: s.copiaAuto != null),
                ),
              ],
              // quem só quer juntar para planos não escolheu uma renda: o cartão da renda fica na aba Renda
          if (!focoMetas) ...metasCard(),
              // --- mascote: o lembrete do mês ---
              const SizedBox(height: 4),
              Box(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Row(
                  children: [
                    Mascot(size: 72, cena: c.contributedThisMonth() ? Cena.comemorando : Cena.regando),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text.rich(
                        c.contributedThisMonth()
                            ? TextSpan(
                                children: [
                                  TextSpan(
                                    text: 'Aporte de ${monthName(d.hoje)} feito. ',
                                    style: const TextStyle(fontWeight: FontWeight.w700, color: P.tinta),
                                  ),
                                  TextSpan(text: d.pessoa.lembreteAtivo ? 'O próximo lembrete é no dia ${d.pessoa.diaLembrete}.' : 'Tijolo por tijolo, a casa sobe.'),
                                ],
                              )
                            : TextSpan(
                                children: [
                                  TextSpan(
                                    text: 'Ainda sem aporte em ${monthName(d.hoje)}. ',
                                    style: const TextStyle(fontWeight: FontWeight.w700, color: P.tinta),
                                  ),
                                  const TextSpan(text: 'Um pouco todo mês já faz diferença.'),
                                ],
                              ),
                        style: const TextStyle(fontSize: 17, color: P.texto),
                      ),
                    ),
                  ],
                ),
              ),
              if (d.selic.isNotEmpty && d.selic.last.estimated) ...[
                const SizedBox(height: 12),
                Text('A Selic de ${dateBr(d.selic.last.date)} ainda é estimada: o Banco Central publica no dia seguinte.', style: const TextStyle(fontSize: 15, color: P.apagado)),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool aviso; // uma bolinha dourada: há algo para ver
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap, this.aviso = false});
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white,
      shape: const CircleBorder(side: BorderSide(color: Color(0xFFD9D2BF))),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Badge(isLabelVisible: aviso, backgroundColor: P.dourado, smallSize: 12, alignment: const Alignment(0.55, -0.55), child: Center(child: Icon(icon, color: P.marinho, size: 25))),
        ),
      ),
    ),
  );
}
