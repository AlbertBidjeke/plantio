// Metas: a renda mensal (a principal) e os objetivos com prazo, com quanto guardar por mês para chegar lá.

import 'package:material_ui/material_ui.dart';

import '../carteira.dart';
import '../dates.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

class MetasPage extends StatelessWidget {
  final AppState s;
  const MetasPage(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = s.data!, c = s.carteira!;
    return Discreet(builder: (context) {
      final renda = c.rendaMensal();
      final feito = s.carteira!.plano().feito;
      final infos = [for (final m in d.metas) c.metaInfo(m)];
      final quase = infos.where((m) => m.progress >= 0.7 && m.progress < 1).toList();
      return RefreshIndicator(
        onRefresh: s.load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 110), children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Suas metas', style: Theme.of(context).textTheme.headlineMedium),
                const Text('O que você está plantando', style: TextStyle(fontSize: 17, color: P.apagado)),
              ]),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: () => editMeta(context, s),
              icon: const Icon(Icons.add),
              label: const Text('Nova'),
            ),
          ]),
          // quem só quer juntar para planos nunca escolheu uma renda
          if (d.pessoa.objetivo != 'metas') ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: P.marinho, borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(d.pessoa.porTotal ? 'Quanto quero juntar' : 'Meta de renda', style: const TextStyle(fontFamily: serif, fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white))),
                  Text('${(feito * 100).floor()}%', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: P.douradoClaro)),
                ]),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: LinearProgressIndicator(value: feito.clamp(0, 1).toDouble(), minHeight: 14, color: P.dourado, backgroundColor: P.linhaMarinho),
                ),
                const SizedBox(height: 12),
                Text(d.pessoa.porTotal
                    ? 'Você já tem ${money0(s.carteira!.total().gross)} dos ${money0(d.pessoa.totalAlvoCents! / 100, always: true)} que quer juntar'
                    : 'Seu dinheiro rende ${money0(renda)} dos ${money0(d.pessoa.rendaAlvo, always: true)} por mês que você quer', style: const TextStyle(fontSize: 17, color: P.azulClaro)),
              ]),
            ),
          ],
          for (final m in quase) ...[
            const SizedBox(height: 16),
            Box(
              color: P.avisoFundo,
              border: P.avisoBorda,
              child: Row(children: [
                const Mascot(size: 72, cena: Cena.construindo),
                const SizedBox(width: 14),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'Passou de ${(m.progress * 100).floor() ~/ 10 * 10}%! ', style: const TextStyle(fontWeight: FontWeight.w700, color: P.tinta)),
                      TextSpan(text: '${m.meta.nome} está quase lá.'),
                    ]),
                    style: const TextStyle(fontSize: 17, color: P.texto),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          if (infos.isEmpty)
            Box(
              onTap: () => editMeta(context, s),
              child: const Text(
                'Além da renda, quer juntar para algo com data? Uma viagem, a reforma da casa, o carro novo. '
                'Crie a meta e, ao registrar um aporte, diga que ele é para ela.',
                style: TextStyle(fontSize: 17, color: P.texto),
              ),
            ),
          for (final m in infos) ...[_MetaCard(s, m), const SizedBox(height: 12)],
          if (infos.isNotEmpty)
            const Text('A casinha cresce com a sua meta e fica pronta nos 100%.', style: TextStyle(fontSize: 15, color: P.apagado)),
        ]),
      );
    });
  }
}

class _MetaCard extends StatelessWidget {
  final AppState s;
  final MetaInfo m;
  const _MetaCard(this.s, this.m);

  @override
  Widget build(BuildContext context) {
    final (status, cor) = switch (m.status) {
      MetaStatus.concluida => ('Pronta para colher', P.verde),
      MetaStatus.noRitmo => ('No ritmo', P.verde),
      MetaStatus.atrasada => ('Precisa de atenção', P.douradoTexto),
      MetaStatus.semPrazo => ('Sem prazo', P.apagado),
    };
    final ligados = s.data!.titulos.where((t) => t.metaId == m.meta.id).length;
    return Box(
      onTap: () => editMeta(context, s, meta: m.meta),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Casinha(m.progress, size: 88),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.meta.nome, style: Theme.of(context).textTheme.titleLarge),
              if (m.meta.prazo != null) Text('até ${monthLong(m.meta.prazo!)}', style: const TextStyle(fontSize: 16, color: P.apagado)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: cor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                child: Text(status, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: cor)),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('${money0(m.value)} de ${money0(m.meta.alvo)}', style: const TextStyle(fontSize: 17))),
          Text('${(m.progress * 100).floor()}%', style: const TextStyle(fontWeight: FontWeight.w700, color: P.marinho)),
        ]),
        const SizedBox(height: 8),
        Bar(m.progress, color: P.dourado),
        const SizedBox(height: 12),
        if (m.status == MetaStatus.atrasada || m.status == MetaStatus.noRitmo)
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Guarde '),
              TextSpan(text: money0(m.needed), style: const TextStyle(fontWeight: FontWeight.w700, color: P.tinta)),
              TextSpan(text: m.needed <= 0 ? '' : ' por mês para chegar no prazo'),
              if (m.needed <= 0) const TextSpan(text: ': o que já tem chega lá só rendendo'),
            ]),
            style: const TextStyle(fontSize: 17, color: P.texto),
          ),
        if (ligados == 0)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Nenhum título ligado ainda: ao registrar um aporte, escolha esta meta.', style: TextStyle(fontSize: 15, color: P.apagado)),
          ),
      ]),
    );
  }
}

/// Criar ou editar uma meta.
/// [sugestao]: valor provável, em centavos, quando o gravado parece errado.
Future<void> editMeta(BuildContext context, AppState s, {Meta? meta, int? sugestao}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: P.creme,
      builder: (_) => _MetaSheet(s, meta, sugestao: sugestao),
    );

class _MetaSheet extends StatefulWidget {
  final AppState s;
  final Meta? meta;
  final int? sugestao;
  const _MetaSheet(this.s, this.meta, {this.sugestao});
  @override
  State<_MetaSheet> createState() => _MetaSheetState();
}

class _MetaSheetState extends State<_MetaSheet> {
  late final _nome = TextEditingController(text: widget.meta?.nome ?? '');
  late final _alvo = TextEditingController(text: widget.meta == null ? '' : ((widget.sugestao ?? widget.meta!.alvoCents) ~/ 100).toString());
  late String? _prazo = widget.meta?.prazo;
  bool _busy = false;

  @override
  void dispose() {
    _nome.dispose();
    _alvo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = parseCents(_alvo.text);
    if (_nome.text.trim().isEmpty) return showMsg(context, 'Dê um nome à meta.');
    if (cents == null || cents < 100) return showMsg(context, 'Diga quanto você quer juntar.');
    final s = widget.s;
    setState(() => _busy = true);
    final err = await s.run(() => s.store.saveMeta(id: widget.meta?.id, name: _nome.text.trim(), targetCents: cents, deadline: _prazo));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Apagar a meta?', 'Os títulos ligados a ela continuam na carteira, só deixam de contar para a meta.', yes: 'Apagar', danger: true)) return;
    final s = widget.s;
    final err = await s.run(() => s.store.deleteMeta(widget.meta!.id));
    if (!mounted) return;
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showDesfazer(context, s, 'Meta apagada.');
  }

  @override
  Widget build(BuildContext context) {
    final hoje = widget.s.data!.hoje;
    final mesHoje = hoje.substring(0, 7);
    final anos = [for (var y = int.parse(hoje.substring(0, 4)); y <= int.parse(hoje.substring(0, 4)) + 30; y++) y];
    const meses = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.meta == null ? 'Nova meta' : 'Editar meta', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          TextField(
            controller: _nome,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 60,
            style: const TextStyle(fontSize: 20),
            decoration: const InputDecoration(labelText: 'Nome', hintText: 'Viagem a Portugal'),
          ),
          const SizedBox(height: 8),
          MoneyField(controller: _alvo, label: 'Quanto você quer juntar?'),
          const SizedBox(height: 16),
          SwitchListTile(
            title: const Text('Tem prazo', style: TextStyle(fontSize: 18)),
            value: _prazo != null,
            onChanged: (v) => setState(() => _prazo = v ? addMonths(mesHoje, 12) : null),
          ),
          if (_prazo != null)
            Row(children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<int>(
                  initialValue: int.parse(_prazo!.substring(5, 7)),
                  decoration: const InputDecoration(labelText: 'Mês'),
                  items: [for (var i = 1; i <= 12; i++) DropdownMenuItem(value: i, child: Text(meses[i - 1], style: const TextStyle(fontSize: 18)))],
                  onChanged: (v) => setState(() => _prazo = '${_prazo!.substring(0, 4)}-${v.toString().padLeft(2, '0')}'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int>(
                  initialValue: int.parse(_prazo!.substring(0, 4)).clamp(anos.first, anos.last),
                  decoration: const InputDecoration(labelText: 'Ano'),
                  items: [for (final a in anos) DropdownMenuItem(value: a, child: Text('$a', style: const TextStyle(fontSize: 18)))],
                  onChanged: (v) => setState(() => _prazo = '$v-${_prazo!.substring(5, 7)}'),
                ),
              ),
            ]),
          if (_prazo != null && _prazo!.compareTo(mesHoje) < 0)
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('O prazo já passou: escolha um mês daqui para a frente.', style: TextStyle(color: P.vermelho))),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy || (_prazo != null && _prazo!.compareTo(mesHoje) < 0) ? null : _save, child: const Text('Salvar')),
          if (widget.meta != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: _busy ? null : _delete, style: TextButton.styleFrom(foregroundColor: P.vermelho), child: const Text('Apagar meta')),
          ],
        ]),
      ),
    );
  }
}
