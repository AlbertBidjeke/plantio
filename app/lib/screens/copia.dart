// Cópia de segurança: salvar (com senha) e restaurar. Usado em Ajustes e na primeira abertura.

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../backup.dart';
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
  const _NewPassword();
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
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(64, 48)), onPressed: _ok, child: const Text('Salvar cópia')),
        ],
      );
}

/// Senha de uma cópia que já existe.
class _AskPassword extends StatefulWidget {
  final String? error;
  const _AskPassword({this.error});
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
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('A senha que você escolheu quando salvou esta cópia.', style: TextStyle(fontSize: 17, color: P.texto)),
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
            child: const Text('Abrir'),
          ),
        ],
      );
}
