import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import '../exemplo.dart';
import '../format.dart';
import '../state.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'copia.dart';

/// Logo, nome e frase do Plantio (entrada e bloqueio).
class _Brand extends StatelessWidget {
  /// Bloqueado: o joão-de-barro descansa na casinha, no lugar do logo.
  final bool bloqueado;
  const _Brand({this.bloqueado = false});
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        if (bloqueado)
          const Mascot(size: 160, cena: Cena.descansando)
        else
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

/// Primeira abertura, em etapas: nome, objetivo, renda e metas (ou restaurar a cópia de outro celular).
/// Nada é gravado até o fim: os dados entram todos de uma vez. Também aparece se os dados estiverem estragados.
class WelcomeScreen extends StatefulWidget {
  final AppState s;
  const WelcomeScreen(this.s, {super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _nome = TextEditingController();
  final _renda = TextEditingController(text: '5.000');
  final _metaNome = TextEditingController();
  final _metaValor = TextEditingController();
  int? _metaAnos = 2;
  final _metas = <NovaMeta>[];
  String _objetivo = 'ambos';
  int _passo = 0; // 0 = entrada; depois as etapas de [_etapas]
  bool _busy = false;
  String? _error;

  bool get _broken => widget.s.status == StoreStatus.broken;

  /// As etapas que valem para o objetivo escolhido.
  List<String> get _etapas => ['nome', 'objetivo', if (_objetivo != 'metas') 'renda', if (_objetivo != 'renda') 'metas'];
  String get _etapa => _etapas[_passo - 1];
  bool get _ultima => _passo == _etapas.length;

  @override
  void dispose() {
    for (final c in [_nome, _renda, _metaNome, _metaValor]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _comecar() async {
    if (_broken &&
        !await confirm(context, 'Começar do zero?', 'Os dados estragados ficam guardados num arquivo à parte, mas o app começa vazio.', yes: 'Começar do zero')) {
      return;
    }
    setState(() => _passo = 1);
  }

  /// Confere a etapa; devolve o problema, ou null.
  String? _confere() => switch (_etapa) {
        'nome' => _nome.text.trim().isEmpty ? 'Escreva seu nome.' : null,
        'renda' => (parseCents(_renda.text) ?? 0) < 10000 ? 'Diga quanto quer receber por mês (a partir de R\$ 100).' : null,
        _ => null,
      };

  void _avancar() {
    final err = _confere();
    if (err != null) return setState(() => _error = err);
    if (_etapa == 'metas' && _metaNome.text.trim().isNotEmpty && !_addMeta()) return;
    setState(() => _error = null);
    if (_ultima) {
      _criar();
    } else {
      setState(() => _passo++);
    }
  }

  void _voltar() => setState(() {
        _error = null;
        _passo--;
      });

  /// Põe na lista a meta que está sendo escrita. Devolve false se faltou algo.
  bool _addMeta() {
    final nome = _metaNome.text.trim();
    final cents = parseCents(_metaValor.text);
    if (nome.isEmpty) {
      setState(() => _error = 'Dê um nome à meta.');
      return false;
    }
    if (cents == null || cents < 100) {
      setState(() => _error = 'Diga quanto você quer juntar para "$nome".');
      return false;
    }
    if (_metas.length >= 10) {
      setState(() => _error = 'Por agora, até 10 metas. Dá para criar mais depois.');
      return false;
    }
    final mes = todayBr().substring(0, 7);
    setState(() {
      _metas.add((nome: nome, cents: cents, prazo: _metaAnos == null ? null : addMonths(mes, 12 * _metaAnos!)));
      _metaNome.clear();
      _metaValor.clear();
      _error = null;
    });
    return true;
  }

  Future<void> _criar() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await widget.s.create(
      _nome.text.trim(),
      targetCents: _objetivo == 'metas' ? 500000 : parseCents(_renda.text)!,
      objetivo: _objetivo,
      metas: _objetivo == 'renda' ? const [] : _metas,
    );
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
  Widget build(BuildContext context) => PopScope(
        canPop: _passo == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_busy) _voltar();
        },
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: _passo == 0 ? _entrada() : _passos(context),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _entrada() => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
        FilledButton(onPressed: _busy ? null : _comecar, child: Text(_broken ? 'Começar do zero' : 'Começar')),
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
      ]);

  Widget _passos(BuildContext context) {
    final titulo = Theme.of(context).textTheme.headlineSmall;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Mascot(
          size: 72,
          cena: switch (_etapas[_passo - 1]) { 'objetivo' => Cena.plantando, 'renda' => Cena.regando, 'metas' => Cena.construindo, _ => Cena.ola },
        ),
        const SizedBox(width: 12),
        Expanded(child: Text('Passo $_passo de ${_etapas.length}', style: const TextStyle(fontSize: 17, color: P.apagado))),
      ]),
      const SizedBox(height: 12),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(value: _passo / _etapas.length, minHeight: 8, color: P.dourado, backgroundColor: const Color(0xFFE6E0CF)),
      ),
      const SizedBox(height: 28),
      ...switch (_etapa) {
        'nome' => [
            Text('Como você se chama?', style: titulo),
            const SizedBox(height: 16),
            TextField(
              controller: _nome,
              autofocus: true,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 22),
              decoration: const InputDecoration(labelText: 'Seu nome'),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _avancar(),
            ),
          ],
        'objetivo' => [
            Text('${_nome.text.trim().split(' ').first}, o que você quer do seu dinheiro?', style: titulo),
            const SizedBox(height: 16),
            for (final o in const [
              ('renda', Icons.spa_outlined, 'Uma renda todo mês', 'Completar a aposentadoria ou viver do que o dinheiro rende.'),
              ('metas', Icons.flag_outlined, 'Juntar para planos', 'Uma viagem, uma reforma, um presente para os netos.'),
              ('ambos', Icons.all_inclusive, 'Os dois', 'Uma renda para o futuro e planos pelo caminho.'),
            ]) ...[
              _Escolha(icon: o.$2, title: o.$3, text: o.$4, selected: _objetivo == o.$1, onTap: () => setState(() => _objetivo = o.$1)),
              const SizedBox(height: 12),
            ],
          ],
        'renda' => [
            Text('Quanto você quer receber por mês?', style: titulo),
            const SizedBox(height: 8),
            const Text('O app mostra quanto do caminho seu dinheiro já percorreu. Dá para mudar depois.', style: TextStyle(fontSize: 17, color: P.texto)),
            const SizedBox(height: 16),
            MoneyField(controller: _renda, label: 'Renda por mês', big: true, onChanged: (_) => setState(() => _error = null)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final v in const ['2.000', '3.000', '5.000', '8.000', '10.000'])
                ActionChip(label: Text('R\$ $v', style: const TextStyle(fontSize: 17)), onPressed: () => setState(() => _renda.text = v)),
            ]),
          ],
        _ => [
            Text('Tem algum plano para juntar dinheiro?', style: titulo),
            const SizedBox(height: 8),
            const Text('Crie quantos quiser, ou pule: dá para criar metas depois.', style: TextStyle(fontSize: 17, color: P.texto)),
            const SizedBox(height: 16),
            for (final (i, m) in _metas.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Box(
                  padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                  child: Row(children: [
                    Expanded(
                      child: Text('${m.nome}\n${money0(m.cents / 100, always: true)}${m.prazo == null ? ' · sem prazo' : ' até ${monthLong(m.prazo!)}'}',
                          style: const TextStyle(fontSize: 17)),
                    ),
                    IconButton(tooltip: 'Tirar', icon: const Icon(Icons.close), onPressed: () => setState(() => _metas.removeAt(i))),
                  ]),
                ),
              ),
            TextField(
              controller: _metaNome,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(labelText: 'Nome da meta', hintText: 'Viagem a Portugal'),
              onChanged: (_) => setState(() => _error = null),
            ),
            MoneyField(controller: _metaValor, label: 'Quanto quer juntar?', onChanged: (_) => setState(() => _error = null)),
            const SizedBox(height: 14),
            const Text('Para quando?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in const [1, 2, 3, 5, 10, null])
                ChoiceChip(
                  label: Text(a == null ? 'Sem prazo' : (a == 1 ? '1 ano' : '$a anos'), style: const TextStyle(fontSize: 17)),
                  selected: _metaAnos == a,
                  onSelected: (_) => setState(() => _metaAnos = a),
                ),
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: _addMeta, icon: const Icon(Icons.add), label: Text(_metas.isEmpty ? 'Adicionar esta meta' : 'Adicionar outra')),
          ],
      },
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, color: P.vermelho)),
        ),
      const SizedBox(height: 28),
      if (_busy) const Padding(padding: EdgeInsets.only(bottom: 16), child: LinearProgressIndicator()),
      FilledButton(
        onPressed: _busy ? null : _avancar,
        child: Text(_ultima ? (_etapa == 'metas' && _metas.isEmpty && _metaNome.text.trim().isEmpty ? 'Pular e começar' : 'Pronto, começar') : 'Continuar'),
      ),
      const SizedBox(height: 8),
      TextButton(onPressed: _busy ? null : _voltar, child: const Text('Voltar')),
    ]);
  }
}

/// Cartão grande de escolha (o objetivo).
class _Escolha extends StatelessWidget {
  final IconData icon;
  final String title, text;
  final bool selected;
  final VoidCallback onTap;
  const _Escolha({required this.icon, required this.title, required this.text, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? P.marinho : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: selected ? P.marinho : const Color(0xFFD9D2BF), width: 1.5)),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                Icon(icon, size: 32, color: selected ? P.douradoClaro : P.marinho),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: selected ? Colors.white : P.tinta)),
                    const SizedBox(height: 4),
                    Text(text, style: TextStyle(fontSize: 16, color: selected ? P.azulClaro : P.texto)),
                  ]),
                ),
                if (selected) const Icon(Icons.check_circle, color: P.douradoClaro),
              ]),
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
                  const _Brand(bloqueado: true),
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
