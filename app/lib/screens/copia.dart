// Cópia de segurança: salvar (com senha) e restaurar. Usado em Ajustes e na primeira abertura.

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../backup.dart';
import '../format.dart';
import '../native.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Mostra uma espera que não fecha sozinha enquanto [work] roda.
Future<T> _waiting<T>(BuildContext context, String text, Future<T> Function() work) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 20),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 18))),
        ]),
      ),
    ),
  );
  try {
    return await work();
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

/// Salva uma cópia protegida por senha e abre o "Compartilhar" (Drive, WhatsApp, e-mail...).
Future<void> saveCopy(BuildContext context, AppState s) async {
  if (!Native.available) {
    showMsg(context, 'A cópia só pode ser salva no celular.');
    return;
  }
  final password = await showDialog<String>(context: context, builder: (_) => const _NewPassword());
  if (password == null || !context.mounted) return;
  try {
    final bytes = await _waiting(context, 'Protegendo a cópia com a sua senha…', () => s.exportCopy(password));
    await Native.shareFile(Backup.fileName(s.store.today()), bytes);
  } catch (_) {
    if (context.mounted) showMsg(context, 'Não consegui salvar a cópia. Tente de novo.');
  }
}

/// Liga a cópia automática: a senha, uma vez; o lugar, uma vez. Depois o app grava sozinho.
/// [mesmaSenha]: já estava ligada e só muda de lugar.
Future<void> ligaCopiaAuto(BuildContext context, AppState s, {bool mesmaSenha = false}) async {
  if (!Native.available) return showMsg(context, 'A cópia automática só funciona no celular.');
  String? password;
  if (!mesmaSenha) {
    password = await showDialog<String>(context: context, builder: (_) => const _NewPassword(ok: 'Continuar'));
    if (password == null || !context.mounted) return;
  }
  try {
    final escolhe = await _waiting(context, 'Protegendo a cópia com a sua senha…', () => s.preparaCopia(password: password));
    if (!context.mounted) return;
    final segue = await confirm(
      context,
      'Agora, escolha o lugar',
      'Na próxima tela, toque nos três risquinhos no alto, escolha o Drive e depois toque em Salvar. No Drive, a cópia continua a salvo se você perder o celular.',
      yes: 'Escolher o lugar',
    );
    if (!segue || !await escolhe()) return;
    if (!context.mounted) return;
    showMsg(context, 'Pronto! A cópia fica ${s.copiaAuto!.onde} e se atualiza sozinha.');
  } catch (_) {
    if (context.mounted) showMsg(context, 'Não consegui guardar nesse lugar. Tente outro.');
  }
}

/// A cópia automática em Ajustes: ligar, desligar, de quando é a última e a senha.
class CopiaAutomatica extends StatelessWidget {
  final AppState s;
  const CopiaAutomatica(this.s, {super.key});

  static const _texto = TextStyle(fontSize: 16, color: P.texto);

  Future<void> _desliga(BuildContext context) async {
    if (!await confirm(context, 'Desligar a cópia automática?', 'A cópia que está ${s.copiaAuto!.onde} continua lá, mas para de se atualizar.', yes: 'Desligar')) return;
    try {
      await s.desligaCopia();
    } catch (_) {
      if (context.mounted) showMsg(context, 'Não consegui desligar. Tente de novo.');
    }
  }

  Future<void> _confere(BuildContext context) async {
    String? erro;
    while (true) {
      if (!context.mounted) return;
      final senha = await showDialog<String>(context: context, builder: (_) => _AskPassword(error: erro, texto: 'Digite a senha da cópia automática, para ter certeza de que você lembra dela.', ok: 'Conferir'));
      if (senha == null || !context.mounted) return;
      try {
        if (await _waiting(context, 'Conferindo…', () => s.confereSenhaDaCopia(senha))) {
          if (context.mounted) showMsg(context, 'Senha certa! É ela que abre a sua cópia.');
          return;
        }
        erro = 'Não é essa senha. Se não lembrar, toque em "Trocar a senha".';
      } catch (_) {
        if (context.mounted) showMsg(context, 'Não consegui conferir. Toque em "Trocar a senha".');
        return;
      }
    }
  }

  Future<void> _troca(BuildContext context) async {
    final senha = await showDialog<String>(context: context, builder: (_) => const _NewPassword(ok: 'Trocar'));
    if (senha == null || !context.mounted) return;
    try {
      await _waiting(context, 'Trocando a senha…', () => s.trocaSenhaDaCopia(senha));
      if (context.mounted) showMsg(context, 'Senha trocada. A cópia já usa a nova.');
    } catch (_) {
      if (context.mounted) showMsg(context, 'Não consegui trocar agora. A senha antiga continua valendo.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final c = s.copiaAuto;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cópia automática', style: TextStyle(fontSize: 18)),
              subtitle: Text(
                c == null
                    ? 'Escolha o lugar uma vez, como o Drive, e o app atualiza a cópia sozinho sempre que algo mudar.'
                    : 'Fica ${c.onde}${c.ultima == null ? '' : ', atualizada em ${dateBr(c.ultima!)}'}.',
                style: const TextStyle(fontSize: 15),
              ),
              value: c != null,
              onChanged: (v) => v ? ligaCopiaAuto(context, s) : _desliga(context),
            ),
            if (c != null) ...[
              if (c.perdida)
                const Text('O arquivo da cópia sumiu ou o app perdeu o acesso a ele. Toque em "Mudar o lugar".', style: TextStyle(fontSize: 16, color: P.vermelho))
              else if (c.falhaDesde != null)
                const Text('A última tentativa não deu certo. O app tenta de novo sozinho.', style: TextStyle(fontSize: 16, color: P.vermelho))
              else if (c.local)
                const Text('Se você perder o celular, esta cópia vai junto. O Drive é mais seguro: toque em "Mudar o lugar".', style: _texto),
              Wrap(spacing: 20, children: [
                LinkText('Conferir a senha', onTap: () => _confere(context)),
                LinkText('Trocar a senha', onTap: () => _troca(context)),
                LinkText('Mudar o lugar', onTap: () => ligaCopiaAuto(context, s, mesmaSenha: true)),
              ]),
              const SizedBox(height: 8),
            ],
          ]);
        },
      );
}

/// Escolhe o arquivo da cópia, pede a senha e troca os dados. Devolve true se restaurou.
Future<bool> restoreCopy(BuildContext context, AppState s) async {
  if (!Native.available) {
    showMsg(context, 'A cópia só pode ser restaurada no celular.');
    return false;
  }
  Uint8List? bytes;
  try {
    bytes = await Native.pickFile();
  } catch (_) {
    if (context.mounted) showMsg(context, 'Não consegui ler esse arquivo.');
    return false;
  }
  if (bytes == null) return false;
  String? erro;
  while (true) {
    if (!context.mounted) return false;
    final password = await showDialog<String>(context: context, builder: (_) => _AskPassword(error: erro));
    if (password == null) return false;
    if (!context.mounted) return false;
    erro = await _waiting(context, 'Abrindo a cópia…', () => s.restore(bytes!, password));
    if (erro == null) {
      if (context.mounted) showMsg(context, 'Cópia restaurada.');
      return true;
    }
  }
}

/// Senha nova, digitada duas vezes.
class _NewPassword extends StatefulWidget {
  final String ok;
  const _NewPassword({this.ok = 'Salvar cópia'});
  @override
  State<_NewPassword> createState() => _NewPasswordState();
}

class _NewPasswordState extends State<_NewPassword> {
  final _a = TextEditingController(), _b = TextEditingController();
  bool _show = false;
  String? _erro;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _ok() {
    if (_a.text.length < Backup.minPassword) {
      setState(() => _erro = 'Use pelo menos ${Backup.minPassword} letras ou números.');
    } else if (_a.text != _b.text) {
      setState(() => _erro = 'As duas senhas não são iguais.');
    } else {
      Navigator.pop(context, _a.text);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Senha da cópia'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text(
              'A cópia só abre com esta senha. Anote num lugar seguro: sem ela, nem você nem ninguém consegue abrir.',
              style: TextStyle(fontSize: 17, color: P.texto),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _a,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 20),
              decoration: InputDecoration(
                labelText: 'Senha',
                suffixIcon: IconButton(
                  tooltip: _show ? 'Esconder' : 'Mostrar',
                  icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _b,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(labelText: 'Repita a senha'),
              onSubmitted: (_) => _ok(),
            ),
            if (_erro != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_erro!, style: const TextStyle(fontSize: 16, color: P.vermelho))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(64, 48)), onPressed: _ok, child: Text(widget.ok)),
        ],
      );
}

/// Senha de uma cópia que já existe.
class _AskPassword extends StatefulWidget {
  final String? error;
  final String texto, ok;
  const _AskPassword({this.error, this.texto = 'A senha que você escolheu quando salvou esta cópia.', this.ok = 'Abrir'});
  @override
  State<_AskPassword> createState() => _AskPasswordState();
}

class _AskPasswordState extends State<_AskPassword> {
  final _c = TextEditingController();
  bool _show = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Senha da cópia'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.texto, style: const TextStyle(fontSize: 17, color: P.texto)),
          const SizedBox(height: 16),
          TextField(
            controller: _c,
            autofocus: true,
            obscureText: !_show,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(fontSize: 20),
            decoration: InputDecoration(
              labelText: 'Senha',
              suffixIcon: IconButton(
                tooltip: _show ? 'Esconder' : 'Mostrar',
                icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _show = !_show),
              ),
            ),
            onSubmitted: (v) => v.isEmpty ? null : Navigator.pop(context, v),
          ),
          if (widget.error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(widget.error!, style: const TextStyle(fontSize: 16, color: P.vermelho))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => _c.text.isEmpty ? null : Navigator.pop(context, _c.text),
            child: Text(widget.ok),
          ),
        ],
      );
}
