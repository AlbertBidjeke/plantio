// Acompanhamento com consultor, aberto em Ajustes: a pessoa escolhe o que mostrar, confere o relatório na tela e envia.
// O consultor não entra no app: recebe só o arquivo que a pessoa mandar.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../conferencia.dart';
import '../format.dart';
import '../model.dart';
import '../native.dart';
import '../relatorio.dart';
import '../relatorio_pdf.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

Future<void> openConsultor(BuildContext context, AppState s) => Navigator.push(context, MaterialPageRoute(builder: (_) => ConsultorPage(s)));

class ConsultorPage extends StatefulWidget {
  final AppState s;
  const ConsultorPage(this.s, {super.key});
  @override
  State<ConsultorPage> createState() => _ConsultorPageState();
}

class _ConsultorPageState extends State<ConsultorPage> {
  AppState get s => widget.s;
  Consultor? get k => s.data!.consultor;

  late final _nome = TextEditingController(text: k?.nome ?? '');
  late final _perguntas = TextEditingController(text: k?.perguntas ?? '');
  late bool _valores = k?.valores ?? true;
  late bool _metas = k?.metas ?? true;
  late int _cada = k?.cada ?? 3;
  bool _busy = false;

  @override
  void dispose() {
    _nome.dispose();
    _perguntas.dispose();
    super.dispose();
  }

  Future<bool> _grava() async {
    if (_nome.text.trim().isEmpty) {
      showMsg(context, 'Diga o nome do consultor.');
      return false;
    }
    setState(() => _busy = true);
    final err = await s.run(() => s.store.saveConsultor(nome: _nome.text, valores: _valores, metas: _metas, cada: _cada, perguntas: _perguntas.text));
    if (!mounted) return false;
    setState(() => _busy = false);
    if (err != null) showMsg(context, err);
    return err == null;
  }

  Future<void> _ver() async {
    if (s.carteira!.abertos.isEmpty) return showMsg(context, 'Registre um título primeiro: o relatório é feito com a sua carteira.');
    if (!await _grava() || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => RelatorioPage(s)));
    if (mounted) setState(() {});
  }

  Future<void> _salvar() async {
    if (!await _grava() || !mounted) return;
    Navigator.pop(context);
    showMsg(context, 'Acompanhamento guardado.');
  }

  Future<void> _parar() async {
    if (!await confirm(context, 'Parar o acompanhamento?', 'O nome, as perguntas e o lembrete saem do app. Os relatórios que você já enviou continuam com quem recebeu.', yes: 'Parar', danger: true)) return;
    final err = await s.run(s.store.deleteConsultor);
    if (!mounted) return;
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showDesfazer(context, s, 'Acompanhamento encerrado.');
  }

  Widget _opcao(bool valor, String titulo, String texto) => ListTile(
        contentPadding: EdgeInsets.zero,
        minTileHeight: 64,
        selected: _valores == valor,
        leading: Icon(_valores == valor ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: P.marinho),
        title: Text(titulo, style: const TextStyle(fontSize: 18, color: P.tinta)),
        subtitle: Text(texto, style: const TextStyle(fontSize: 15, color: P.apagado)),
        onTap: () => setState(() => _valores = valor),
      );

  @override
  Widget build(BuildContext context) {
    final k = this.k;
    return Scaffold(
      appBar: AppBar(title: const Text('Consultor')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          const Box(
            padding: EdgeInsets.all(18),
            child: Row(children: [
              Mascot(size: 72, cena: Cena.construindo),
              SizedBox(width: 14),
              Expanded(child: Text('O app monta um relatório da sua carteira. Você confere e manda para quem orienta você.', style: TextStyle(fontSize: 17, color: P.texto))),
            ]),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _nome,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 20),
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            decoration: const InputDecoration(labelText: 'Nome do consultor'),
          ),
          const SizedBox(height: 20),
          Box(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('O que vai no relatório', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              _opcao(true, 'Valores em reais', 'Quanto você tem, quanto rende e cada título.'),
              _opcao(false, 'Só percentuais', 'A divisão da carteira, as taxas e os vencimentos, sem nenhum valor.'),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _metas,
                onChanged: (v) => setState(() => _metas = v),
                title: const Text('Incluir minhas metas', style: TextStyle(fontSize: 18)),
                subtitle: const Text('As de presente de aniversário nunca entram.', style: TextStyle(fontSize: 15)),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _perguntas,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(fontSize: 18),
            inputFormatters: [LengthLimitingTextInputFormatter(Consultor.maxPerguntas)],
            decoration: const InputDecoration(labelText: 'O que quero conversar', alignLabelWithHint: true, helperText: 'Uma pergunta por linha. Vai no começo do relatório.', helperMaxLines: 2),
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<int>(
            initialValue: _cada,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Lembrar de mandar um novo'),
            items: [
              for (final (v, t) in const [(1, 'Todo mês'), (3, 'A cada 3 meses'), (6, 'A cada 6 meses'), (12, 'Uma vez por ano'), (0, 'Não lembrar')])
                DropdownMenuItem(value: v, child: Text(t, style: const TextStyle(fontSize: 18))),
            ],
            onChanged: (v) => setState(() => _cada = v ?? _cada),
          ),
          const Padding(padding: EdgeInsets.only(top: 6, left: 4), child: Text('O aviso aparece no Início do app.', style: TextStyle(fontSize: 15, color: P.apagado))),
          const SizedBox(height: 20),
          if (valoresSuspeitos(s.data!).isNotEmpty) ...[
            const Notice(icon: Icons.rule, title: 'Há um valor para conferir', text: 'Veja o aviso no Início antes de enviar, para o relatório sair certo.'),
            const SizedBox(height: 16),
          ],
          FilledButton.icon(onPressed: _busy ? null : _ver, icon: const Icon(Icons.description_outlined), label: const Text('Ver o relatório')),
          const SizedBox(height: 8),
          TextButton(onPressed: _busy ? null : _salvar, child: const Text('Só guardar')),
          if (k?.ultimo case final u?) Text('Último relatório preparado em ${dateBr(u)}.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: P.apagado)),
          const SizedBox(height: 16),
          const Notice(
            icon: Icons.lock_outline,
            title: 'Só você envia',
            text: 'Ninguém mais entra no app nem na sua conta. Para receber orientação, você nunca precisa dar a sua senha nem passar o dinheiro para a conta de outra pessoa.',
          ),
          if (k != null) ...[
            const SizedBox(height: 12),
            TextButton(onPressed: _busy ? null : _parar, style: TextButton.styleFrom(foregroundColor: P.vermelho), child: const Text('Parar o acompanhamento')),
          ],
        ]),
      ),
    );
  }
}

/// O relatório inteiro na tela, igual ao que vai no arquivo.
class RelatorioPage extends StatefulWidget {
  final AppState s;
  const RelatorioPage(this.s, {super.key});
  @override
  State<RelatorioPage> createState() => _RelatorioPageState();
}

class _RelatorioPageState extends State<RelatorioPage> {
  bool _busy = false;

  Future<void> _enviar() async {
    final s = widget.s, d = s.data!, k = d.consultor!;
    if (!Native.available) return showMsg(context, 'O relatório só pode ser enviado pelo celular.');
    setState(() => _busy = true);
    try {
      final bytes = await relatorioPdf(montaRelatorio(s.carteira!, k));
      await Native.shareFile('Plantio-relatorio-${d.hoje}.pdf', bytes, tipo: 'application/pdf', assunto: 'Relatório da carteira', titulo: 'Enviar o relatório');
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showMsg(context, 'Não consegui preparar o relatório. Tente de novo.');
      }
      return;
    }
    final err = await s.run(s.store.marcaRelatorio);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) showMsg(context, err);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Relatório')),
        body: SafeArea(
          child: Discreet(builder: (context) {
            final k = widget.s.data!.consultor;
            if (k == null) return const SizedBox.shrink(); // o acompanhamento acabou de ser encerrado
            final r = montaRelatorio(widget.s.carteira!, k, tela: true);
            return Column(children: [
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
                  Text(r.titulo, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 4),
                  Text(r.subtitulo, style: const TextStyle(fontSize: 17, color: P.apagado)),
                  if (discreet.value && k.valores)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Notice(icon: Icons.visibility_off_outlined, title: 'Valores escondidos só aqui', text: 'No arquivo, os valores em reais aparecem.'),
                    ),
                  for (final x in r.secoes) SecaoNaTela(x),
                  const SizedBox(height: 16),
                  Text(r.rodape, style: const TextStyle(fontSize: 15, color: P.apagado)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(k.valores ? 'O PDF vai com valores em reais e sem senha.' : 'O PDF vai sem nenhum valor em reais.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: P.texto)),
                  const SizedBox(height: 8),
                  FilledButton.icon(onPressed: _busy ? null : _enviar, icon: const Icon(Icons.send_outlined), label: const Text('Enviar em PDF')),
                ]),
              ),
            ]);
          }),
        ),
      );
}

/// Uma parte do relatório. Na tela estreita, cada linha da tabela vira um bloco: o nome em cima e o resto embaixo.
class SecaoNaTela extends StatelessWidget {
  final Secao x;
  const SecaoNaTela(this.x, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Box(padding: const EdgeInsets.all(18), child: _conteudo()),
      );

  Widget _conteudo() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(x.titulo, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.marinho)),
        const SizedBox(height: 6),
        for (final (i, l) in x.linhas.indexed) ...[
          if (i > 0) const Divider(height: 12),
          if (x.colunas.isNotEmpty) ...[
            Text(l.first, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: P.tinta)),
            for (var c = 1; c < l.length; c++) Text('${x.colunas[c]}: ${l[c]}', style: const TextStyle(fontSize: 16, color: P.texto)),
          ] else if (l.length == 1)
            Text(l.first, style: const TextStyle(fontSize: 17, color: P.texto))
          else
            Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
              SizedBox(width: double.infinity, child: Text(l.first, style: const TextStyle(fontSize: 16, color: P.texto))),
              Text(l.last, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: P.tinta)),
            ]),
        ],
        if (x.nota != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(x.nota!, style: const TextStyle(fontSize: 15, color: P.apagado))),
      ]);
}
