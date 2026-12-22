// Ajustes: nome, lembrete do aporte, esconder valores, cópia de segurança, versão e apagar tudo deste celular.

import 'package:material_ui/material_ui.dart';

import '../aprendizado.dart';
import '../format.dart';
import '../model.dart';
import '../native.dart';
import '../state.dart';
import '../theme.dart';
import '../update.dart';
import '../widgets.dart';
import 'bancos.dart';
import 'consultor.dart';
import 'copia.dart';

class AjustesPage extends StatefulWidget {
  final AppState s;
  const AjustesPage(this.s, {super.key});
  @override
  State<AjustesPage> createState() => _AjustesPageState();
}

class _AjustesPageState extends State<AjustesPage> {
  bool _checking = false;
  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    Updater.loadInfo().then((_) => mounted ? setState(() {}) : null);
  }

  Future<void> _save(Future<void> Function() action) async {
    final err = await s.run(action);
    if (!mounted) return;
    if (err != null) showMsg(context, err);
    setState(() {});
  }

  Future<void> _nome() async {
    final name = (await showDialog<String>(
      context: context,
      builder: (_) => ComTexto(s.data!.pessoa.nome, builder: (ctx, ctrl) => AlertDialog(
        title: const Text('Seu nome'),
        content: TextField(controller: ctrl, maxLength: 40, autofocus: true, textCapitalization: TextCapitalization.words, style: const TextStyle(fontSize: 20)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(64, 48)), onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Salvar')),
        ],
      )),
    ))?.trim();
    if (name != null && name.isNotEmpty) await _save(() => s.store.updateMe(name: name));
  }

  Future<void> _objetivo() async {
    final atual = s.data!.pessoa.objetivo;
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('O que você quer do dinheiro?'),
        children: [
          for (final o in const [('renda', 'Uma renda todo mês'), ('metas', 'Juntar para planos'), ('ambos', 'Os dois')])
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.pop(ctx, o.$1),
              child: Row(children: [
                Icon(atual == o.$1 ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: P.marinho),
                const SizedBox(width: 12),
                Text(o.$2, style: const TextStyle(fontSize: 19)),
              ]),
            ),
        ],
      ),
    );
    if (v != null && v != atual) await _save(() => s.store.updateMe(objetivo: v));
  }

  Future<void> _update() async {
    setState(() => _checking = true);
    try {
      final u = await Updater.check();
      if (!mounted) return;
      if (u == null) {
        showMsg(context, 'Você já está na versão mais nova.');
      } else {
        await showUpdateDialog(context, u);
      }
    } catch (_) {
      if (mounted) showMsg(context, 'Não consegui conferir agora. Tente mais tarde.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _restaurar() async {
    if (!await confirm(context, 'Restaurar uma cópia?', 'Os dados deste celular serão trocados pelos da cópia. O que foi registrado depois dela se perde.', yes: 'Escolher a cópia')) {
      return;
    }
    if (!mounted) return;
    if (await restoreCopy(context, s) && mounted) setState(() {});
  }

  Future<void> _esquecer() async {
    if (!await confirm(context, 'Esquecer as correções?', 'O app volta a ler os comprovantes só pelas regras dele. Seus aportes não mudam.', yes: 'Esquecer')) return;
    final err = await s.run(() => s.store.guardaAprendido(const Aprendido()));
    if (!mounted) return;
    if (err != null) return showMsg(context, err);
    setState(() {});
    showDesfazer(context, s, 'Correções esquecidas.');
  }

  Future<void> _apagar() async {
    if (!await confirm(context, 'Apagar tudo deste celular?',
        'Títulos, aplicações, metas e ajustes somem deste aparelho. Só faça isso se tiver uma cópia ou for passar o celular adiante.',
        yes: 'Continuar', danger: true)) {
      return;
    }
    if (!mounted) return;
    if (!await confirm(context, 'Tem certeza?', 'Não dá para desfazer. Uma cópia salva antes continua servindo para restaurar.', yes: 'Apagar tudo', danger: true)) {
      return;
    }
    await s.eraseAll();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = s.data!.pessoa;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          Box(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Column(children: [
              ListTile(
                minTileHeight: 64,
                title: const Text('Seu nome'),
                subtitle: Text(p.nome, style: const TextStyle(fontSize: 16)),
                trailing: const Icon(Icons.edit_outlined),
                onTap: _nome,
              ),
              const Divider(height: 1),
              ListTile(
                minTileHeight: 64,
                title: const Text('O que você quer do dinheiro'),
                subtitle: Text(switch (p.objetivo) { 'renda' => 'Uma renda todo mês', 'metas' => 'Juntar para planos', _ => 'Os dois' }, style: const TextStyle(fontSize: 16)),
                trailing: const Icon(Icons.edit_outlined),
                onTap: _objetivo,
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lembrete do aporte', style: TextStyle(fontSize: 18)),
                subtitle: Discreet(
                  builder: (_) => Text(
                    '${s.valoresDoLembrete().isNotEmpty ? 'Uma vez por mês, diz quanto seu plano pede. O valor não aparece com a tela bloqueada.' : 'Uma notificação por mês, sem valores.${p.objetivo != 'metas' && p.planoPrazo == null ? ' Com uma data no seu plano, ela diz quanto guardar.' : ''}'}'
                    ' Não toca no mês em que você já aplicou.',
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
                value: p.lembreteAtivo,
                onChanged: (v) => _save(() => s.store.updateMe(reminderOn: v)),
              ),
              if (p.lembreteAtivo)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<int>(
                    initialValue: p.diaLembrete,
                    decoration: const InputDecoration(labelText: 'Dia do lembrete'),
                    items: [for (var i = 1; i <= 28; i++) DropdownMenuItem(value: i, child: Text('Dia $i, às 9h', style: const TextStyle(fontSize: 18)))],
                    onChanged: (v) => v == null ? null : _save(() => s.store.updateMe(reminderDay: v)),
                  ),
                ),
              const Divider(),
              ValueListenableBuilder<bool>(
                valueListenable: discreet,
                builder: (_, on, _) => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Esconder valores', style: TextStyle(fontSize: 18)),
                  subtitle: const Text('Para abrir o app perto de outras pessoas. O olho no Início faz o mesmo.', style: TextStyle(fontSize: 15)),
                  value: on,
                  onChanged: (v) => discreet.value = v,
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Box(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Cópia de segurança', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              CopiaAutomatica(s),
              const Divider(),
              const SizedBox(height: 6),
              Text(
                s.store.lastCopy == null ? 'Você também pode salvar uma cópia à parte.' : 'Última cópia à parte salva em ${dateBr(s.store.lastCopy!)}.',
                style: const TextStyle(fontSize: 16, color: P.texto),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => saveCopy(context, s).then((_) => mounted ? setState(() {}) : null),
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Salvar uma cópia'),
                ),
              ),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 56,
                title: const Text('Restaurar uma cópia'),
                trailing: const Icon(Icons.restore),
                onTap: _restaurar,
              ),
              const Text(
                'A cópia é um arquivo protegido por uma senha que você escolhe. Num celular novo, é só instalar o Plantio e restaurar. '
                'Além disso, o Android guarda os dados na sua conta Google sozinho, criptografados com a senha do celular.',
                style: TextStyle(fontSize: 15, color: P.apagado),
              ),
              const SizedBox(height: 12),
            ]),
          ),
          const SizedBox(height: 16),
          Box(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 72,
              leading: const Icon(Icons.handshake_outlined, size: 30, color: P.douradoTexto),
              title: const Text('Acompanhamento com consultor'),
              subtitle: Text(
                switch (s.data!.consultor) {
                  null => 'Monte um relatório da carteira para quem orienta você.',
                  Consultor(:final nome, ultimo: null) => nome,
                  Consultor(:final nome, :final ultimo?) => '$nome · último relatório em ${dateBr(ultimo)}',
                },
                style: const TextStyle(fontSize: 16),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openConsultor(context, s).then((_) => mounted ? setState(() {}) : null),
            ),
          ),
          if (temAtalhos) ...[
            const SizedBox(height: 16),
            Box(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 72,
                leading: const Icon(Icons.account_balance_outlined, size: 30, color: P.douradoTexto),
                title: const Text('Meus bancos'),
                subtitle: Text(
                  (s.data!.bancos ?? const []).isEmpty ? 'Ponha no Início o atalho dos seus bancos.' : [for (final b in s.data!.bancos!) b.nome].join(', '),
                  style: const TextStyle(fontSize: 16),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openBancos(context, s).then((_) => mounted ? setState(() {}) : null),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Seus dados', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              Text(
                'Tudo fica só neste celular: nenhum servidor nosso recebe seus valores. Se você ligar a cópia automática, só o arquivo trancado com a sua senha vai para o lugar que você escolheu. O app nunca pede a senha do banco nem o seu CPF. '
                'Ele só busca na internet a Selic (Banco Central), a inflação (IBGE) e as atualizações do app. '
                'O relatório para o consultor é montado aqui e só sai quando você mesmo envia. '
                'Quando você compartilha um comprovante com o Plantio, ele é lido aqui no celular e não fica guardado: das suas correções, o app guarda só onde fica cada campo. '
                'O leitor é do Google (ML Kit), que recebe só dados técnicos de uso, como o modelo do aparelho e o tempo de leitura, nunca a imagem nem o texto. '
                'O app trava com a senha do celular depois de 5 minutos parado, e os avisos na tela bloqueada não mostram valores.',
                style: TextStyle(fontSize: 16, color: P.texto),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Box(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Column(children: [
              ListTile(
                minTileHeight: 64,
                title: const Text('Procurar atualização'),
                subtitle: Text(Updater.version.isEmpty ? 'Plantio' : 'Versão ${Updater.version}', style: const TextStyle(fontSize: 16)),
                trailing: _checking ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)) : const Icon(Icons.system_update_outlined),
                onTap: _checking || !Native.available ? null : _update,
              ),
              if (!s.store.aprendido.vazio) ...[
                const Divider(),
                ListTile(
                  minTileHeight: 64,
                  title: const Text('Esquecer o que aprendi dos comprovantes'),
                  subtitle: const Text('Se o app estiver lendo um campo errado por causa de uma correção antiga.', style: TextStyle(fontSize: 15)),
                  trailing: const Icon(Icons.cleaning_services_outlined),
                  onTap: _esquecer,
                ),
              ],
              const Divider(),
              ListTile(
                minTileHeight: 64,
                title: const Text('Apagar tudo deste celular', style: TextStyle(color: P.vermelho)),
                trailing: const Icon(Icons.delete_forever_outlined, color: P.vermelho),
                onTap: _apagar,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
