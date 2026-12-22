// Aniversários de pessoas queridas, abertos pelo ícone de presente: o celular lembra, e o presente pode virar uma meta que se renova todo ano.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../format.dart';
import '../model.dart';
import '../native.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// "é hoje", "é amanhã", "faltam 12 dias".
String quandoE(String data, String hoje) => switch (daysBetween(hoje, data)) { 0 => 'é hoje', 1 => 'é amanhã', final n => 'faltam $n dias' };

/// "Ana, minha neta" -> "Ana": o que vem depois da vírgula é só para a pessoa saber de quem se trata.
String mensagemDeParabens(String nome) => 'Feliz aniversário, ${nome.split(RegExp(r'[,(]')).first.trim()}! Muita saúde, paz e alegria. Um grande abraço! 🎂';

/// Abre o WhatsApp com a mensagem pronta; se não der, deixa a mensagem copiada.
Future<void> darParabens(BuildContext context, Aniversario a) async {
  final texto = mensagemDeParabens(a.nome);
  if (await Native.enviaTexto(texto)) return;
  await Clipboard.setData(ClipboardData(text: texto));
  if (context.mounted) showMsg(context, 'Mensagem copiada. Abra a conversa e cole.', cena: Cena.comemorando);
}

Future<void> openAniversarios(BuildContext context, AppState s) => Navigator.push(context, MaterialPageRoute(builder: (_) => AniversariosPage(s)));

/// Aberta pelo ícone de presente do Início.
class AniversariosPage extends StatelessWidget {
  final AppState s;
  const AniversariosPage(this.s, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Aniversários')),
        body: SafeArea(child: ListenableBuilder(listenable: Listenable.merge([s, discreet]), builder: (context, _) => _lista(context))),
      );

  Widget _lista(BuildContext context) {
    final d = s.data!, c = s.carteira!;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
      Box(
        padding: const EdgeInsets.all(18),
        child: const Row(children: [
          Mascot(size: 72, cena: Cena.comemorando),
          SizedBox(width: 14),
          Expanded(child: Text('Guarde a data de quem você ama. O app lembra uma semana antes e pode criar a meta do presente.', style: TextStyle(fontSize: 17, color: P.texto))),
        ]),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(onPressed: () => editAniversario(context, s), icon: const Icon(Icons.add), label: const Text('Adicionar aniversário')),
      const SizedBox(height: 20),
      for (final a in d.aniversarios) ...[
        Box(
          padding: const EdgeInsets.all(18),
          onTap: () => editAniversario(context, s, aniversario: a),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.cake_outlined, size: 30, color: P.douradoTexto),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
                Text('${diaMesBr(a.dia)} · ${quandoE(a.proximo(d.hoje), d.hoje)}', style: const TextStyle(fontSize: 16, color: P.texto)),
                if (a.proximo(d.hoje) == d.hoje) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(onPressed: () => darParabens(context, a), icon: const Icon(Icons.celebration_outlined), label: const Text('Dar parabéns')),
                ],
                if (d.meta(a.metaId) case final m?) ...[
                  const SizedBox(height: 8),
                  Text('Presente: ${money0(c.metaInfo(m).value)} de ${money0(m.alvo)}', style: const TextStyle(fontSize: 16, color: P.apagado)),
                  const SizedBox(height: 6),
                  Bar(c.metaInfo(m).progress, color: P.dourado, height: 10),
                ],
              ]),
            ),
            if (!a.lembrar) const Icon(Icons.notifications_off_outlined, size: 22, color: P.apagado, semanticLabel: 'Sem lembrete'),
          ]),
        ),
        const SizedBox(height: 12),
      ],
    ]);
  }
}

/// Criar ou mudar um aniversário.
Future<void> editAniversario(BuildContext context, AppState s, {Aniversario? aniversario}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: P.creme,
      builder: (_) => _Folha(s, aniversario),
    );

class _Folha extends StatefulWidget {
  final AppState s;
  final Aniversario? a;
  const _Folha(this.s, this.a);
  @override
  State<_Folha> createState() => _FolhaState();
}

class _FolhaState extends State<_Folha> {
  static const _meses = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
  static const _diasNoMes = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

  late final _nome = TextEditingController(text: widget.a?.nome ?? '');
  late final _valor = TextEditingController(text: widget.a?.presenteCents == null ? '' : plainNumber(widget.a!.presenteCents! / 100));
  late int? _mes = widget.a == null ? null : int.parse(widget.a!.dia.substring(0, 2));
  late int? _dia = widget.a == null ? null : int.parse(widget.a!.dia.substring(3, 5));
  late bool _lembrar = widget.a?.lembrar ?? true;
  late bool _presente = widget.a?.metaId != null;
  bool _busy = false;

  @override
  void dispose() {
    _nome.dispose();
    _valor.dispose();
    super.dispose();
  }

  String? get _md => _mes == null || _dia == null ? null : '${_mes.toString().padLeft(2, '0')}-${_dia.toString().padLeft(2, '0')}';

  Future<void> _save() async {
    if (_nome.text.trim().isEmpty) return showMsg(context, 'Diga o nome da pessoa.');
    final md = _md;
    if (md == null) return showMsg(context, 'Escolha o dia e o mês.');
    final cents = _presente ? parseCents(_valor.text) : null;
    if (_presente && (cents == null || cents < 100)) return showMsg(context, 'Diga quanto quer gastar no presente.');
    final s = widget.s;
    setState(() => _busy = true);
    final err = await s.run(() => s.store.saveAniversario(id: widget.a?.id, nome: _nome.text, dia: md, lembrar: _lembrar, presenteCents: cents));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    if (widget.a == null) showMsg(context, _presente ? 'Aniversário guardado e meta do presente criada.' : 'Aniversário guardado.');
  }

  Future<void> _delete() async {
    final a = widget.a!;
    if (!await confirm(context, 'Apagar o aniversário?', a.metaId == null ? '${a.nome} sai da lista.' : '${a.nome} sai da lista, junto com a meta do presente. Os títulos ligados a ela continuam na carteira.', yes: 'Apagar', danger: true)) return;
    final s = widget.s;
    final err = await s.run(() => s.store.deleteAniversario(a.id));
    if (!mounted) return;
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showDesfazer(context, s, 'Aniversário apagado.');
  }

  /// "Guardando R$ 50 por mês, chega lá a tempo."
  String? _porMes() {
    final cents = parseCents(_valor.text), md = _md;
    if (cents == null || cents < 100 || md == null) return null;
    final hoje = widget.s.data!.hoje, data = proximoAniversario(md, hoje);
    final meses = monthsBetween(hoje.substring(0, 7), data.substring(0, 7));
    return meses < 1 ? 'O aniversário ${quandoE(data, hoje)}.' : 'São ${money0((cents / 100 / meses).ceilToDouble(), always: true)} por mês até lá.';
  }

  @override
  Widget build(BuildContext context) {
    final porMes = _porMes();
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.a == null ? 'Novo aniversário' : 'Aniversário', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          TextField(
            controller: _nome,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 20),
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            decoration: const InputDecoration(labelText: 'De quem é?', helperText: 'Ex.: Ana, minha neta'),
          ),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<int>(
                key: ValueKey(_mes), // ao mudar o mês, o dia pode ter saído da lista
                initialValue: _dia,
                isExpanded: true,
                menuMaxHeight: 400,
                decoration: const InputDecoration(labelText: 'Dia'),
                items: [for (var i = 1; i <= (_mes == null ? 31 : _diasNoMes[_mes! - 1]); i++) DropdownMenuItem(value: i, child: Text('$i', style: const TextStyle(fontSize: 19)))],
                onChanged: (v) => setState(() => _dia = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: DropdownButtonFormField<int>(
                initialValue: _mes,
                isExpanded: true,
                menuMaxHeight: 400,
                decoration: const InputDecoration(labelText: 'Mês'),
                items: [for (final (i, m) in _meses.indexed) DropdownMenuItem(value: i + 1, child: Text(m, style: const TextStyle(fontSize: 19)))],
                onChanged: (v) => setState(() {
                  _mes = v;
                  if (_dia != null && v != null && _dia! > _diasNoMes[v - 1]) _dia = null;
                }),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _lembrar,
            onChanged: (v) => setState(() => _lembrar = v),
            title: const Text('Lembrar', style: TextStyle(fontSize: 18)),
            subtitle: const Text('Uma semana antes e no dia, todo ano.', style: TextStyle(fontSize: 15)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _presente,
            onChanged: (v) => setState(() => _presente = v),
            title: const Text('Juntar para o presente', style: TextStyle(fontSize: 18)),
            subtitle: const Text('Cria uma meta, que recomeça sozinha a cada ano.', style: TextStyle(fontSize: 15)),
          ),
          if (_presente) ...[
            const SizedBox(height: 8),
            MoneyField(controller: _valor, label: 'Quanto quer gastar?', onChanged: (_) => setState(() {})),
            QuickValues(controller: _valor, options: const [('R\$ 100', '100'), ('R\$ 200', '200'), ('R\$ 300', '300'), ('R\$ 500', '500')], onPicked: () => setState(() {})),
            if (porMes != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(porMes, style: const TextStyle(fontSize: 17, color: P.texto))),
          ],
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Salvar')),
          if (widget.a != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: _busy ? null : _delete, style: TextButton.styleFrom(foregroundColor: P.vermelho), child: const Text('Apagar aniversário')),
          ],
        ]),
      ),
    );
  }
}
