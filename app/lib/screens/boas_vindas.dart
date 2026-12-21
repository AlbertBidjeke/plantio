import 'package:material_ui/material_ui.dart';

import '../exemplo.dart';
import '../state.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'copia.dart';

/// Logo, nome e frase do Plantio (entrada e bloqueio).
class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: Image.asset('assets/logo.png', width: 132, height: 132, semanticLabel: 'Logo do Plantio'),
        ),
        const SizedBox(height: 20),
        const Text('Plantio', style: TextStyle(fontFamily: serif, fontSize: 40, fontWeight: FontWeight.w700, color: P.marinho)),
        const SizedBox(height: 8),
        const Text('Plante um pouco todo mês.\nO tempo faz o resto.', textAlign: TextAlign.center, style: TextStyle(fontSize: 19, color: P.texto)),
      ]);
}

/// Primeira abertura: o nome, ou a cópia de outro celular. Também aparece se os dados estiverem estragados.
class WelcomeScreen extends StatefulWidget {
  final AppState s;
  const WelcomeScreen(this.s, {super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _nome = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _broken => widget.s.status == StoreStatus.broken;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final nome = _nome.text.trim();
    if (nome.isEmpty) return;
    if (_broken &&
        !await confirm(context, 'Começar do zero?', 'Os dados estragados ficam guardados num arquivo à parte, mas o app começa vazio.', yes: 'Começar do zero')) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await widget.s.create(nome);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  Future<void> _exemplo() async {
    setState(() => _busy = true);
    await seedExample(widget.s);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const _Brand(),
                  const SizedBox(height: 36),
                  if (_broken) ...[
                    const Notice(
                      icon: Icons.warning_amber_rounded,
                      title: 'Não consegui abrir seus dados',
                      text: 'O arquivo do Plantio neste celular está estragado. Se você tem uma cópia, restaure-a. Nada foi apagado.',
                    ),
                    const SizedBox(height: 24),
                  ],
                  TextField(
                    controller: _nome,
                    enabled: !_busy,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(fontSize: 22),
                    decoration: const InputDecoration(labelText: 'Como você se chama?'),
                    onChanged: (_) => setState(() => _error = null),
                    onSubmitted: (_) => _start(),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _busy || _nome.text.trim().isEmpty ? null : _start, child: Text(_broken ? 'Começar do zero' : 'Começar')),
                  if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, color: P.vermelho)),
                    ),
                  const SizedBox(height: 24),
                  const Text('Já usou o Plantio em outro celular?', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: P.texto)),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => restoreCopy(context, widget.s),
                    icon: const Icon(Icons.restore),
                    label: const Text('Restaurar uma cópia'),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Seus dados ficam só neste celular: nenhum servidor recebe seus valores. '
                    'O app abre com a senha ou a digital do celular.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: P.apagado),
                  ),
                  if (exampleMode) ...[
                    const SizedBox(height: 32),
                    const Text('Modo de teste (só no computador)', textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _busy ? null : _exemplo, child: const Text('Carregar exemplo (Helena)')),
                  ],
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Bloqueio: o app trava depois de 5 minutos parado e abre com a senha ou a digital do celular.
class LockScreen extends StatelessWidget {
  final VoidCallback onUnlock;
  const LockScreen({super.key, required this.onUnlock});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const _Brand(),
                  const SizedBox(height: 48),
                  FilledButton.icon(onPressed: onUnlock, icon: const Icon(Icons.fingerprint, size: 28), label: const Text('Entrar com a digital ou a senha')),
                  const SizedBox(height: 20),
                  const Text('O app trava sozinho depois de 5 minutos parado.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: P.apagado)),
                ]),
              ),
            ),
          ),
        ),
      );
}
