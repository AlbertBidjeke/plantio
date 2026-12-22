// Meus bancos: a fileira de ícones no Início e a tela para escolher quais apps ficam nela.

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../bancos.dart';
import '../comprovante.dart';
import '../exemplo.dart';
import '../model.dart';
import '../native.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Só no celular dá para abrir outro app (no computador, os dados de exemplo mostram como fica).
bool get temAtalhos => Native.available || exampleMode;

Future<void> openBancos(BuildContext context, AppState s) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar(); // um aviso do Início ficaria por cima do botão Salvar
  return Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => BancosPage(s)));
}

/// A fileira do Início. Sem escolha feita, um convite, que a pessoa pode dispensar.
class MeusBancos extends StatelessWidget {
  final AppState s;
  const MeusBancos(this.s, {super.key});

  Future<void> _abrir(BuildContext context, AppBanco b) async {
    IdaAoBanco.saiu(b); // na volta, o Início pergunta se houve aporte
    if (await Native.abreApp(b.pacote)) return;
    IdaAoBanco.esquece();
    if (context.mounted) showMsg(context, 'Não consegui abrir ${b.nome}. Se ele saiu do celular, toque em "Editar" para trocar.');
  }

  @override
  Widget build(BuildContext context) {
    final d = s.data!, bancos = d.bancos;
    if (!temAtalhos || (bancos == null ? d.titulos.isEmpty : bancos.isEmpty)) return const SizedBox.shrink();
    if (bancos == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Box(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.account_balance_outlined, size: 30, color: P.douradoTexto),
              SizedBox(width: 14),
              Expanded(child: Text('Abra seus bancos por aqui', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta))),
            ]),
            const SizedBox(height: 6),
            const Text('Escolha os apps dos bancos onde você aplica. Eles ficam aqui, a um toque.', style: TextStyle(fontSize: 17, color: P.texto)),
            Wrap(spacing: 24, children: [
              LinkText('Escolher meus bancos', onTap: () => openBancos(context, s)),
              LinkText('Agora não', onTap: () async {
                final err = await s.run(() => s.store.setBancos(const []));
                if (context.mounted) showMsg(context, err ?? 'Tudo bem. Se quiser depois, está em Ajustes.');
              }),
            ]),
          ]),
        ),
      );
    }
    final largura = MediaQuery.textScalerOf(context).scale(76).clamp(76.0, 124.0);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionTitle('Meus bancos', action: 'Editar', onAction: () => openBancos(context, s)),
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 8, children: [
          for (final b in bancos)
            Semantics(
              button: true,
              label: 'Abrir ${b.nome}',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _abrir(context, b),
                child: SizedBox(
                  width: largura,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [
                      IconeBanco(b),
                      const SizedBox(height: 6),
                      Text(b.nome, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.2, color: P.tinta)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

/// O ícone verdadeiro do app, num círculo. Enquanto carrega, ou se o app saiu do celular, a primeira letra.
class IconeBanco extends StatefulWidget {
  final AppBanco banco;
  final double size;
  const IconeBanco(this.banco, {super.key, this.size = 60});
  static final _guardados = <String, Uint8List>{};
  @override
  State<IconeBanco> createState() => _IconeBancoState();
}

class _IconeBancoState extends State<IconeBanco> {
  @override
  void initState() {
    super.initState();
    _busca();
  }

  @override
  void didUpdateWidget(IconeBanco old) {
    super.didUpdateWidget(old);
    if (old.banco.pacote != widget.banco.pacote) _busca();
  }

  Future<void> _busca() async {
    final p = widget.banco.pacote;
    if (IconeBanco._guardados.containsKey(p)) return;
    final png = await Native.iconeApp(p);
    if (png == null) return;
    IconeBanco._guardados[p] = png;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final png = IconeBanco._guardados[widget.banco.pacote];
    final letra = Center(
      child: Text(
        widget.banco.nome.characters.first.toUpperCase(),
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontFamily: serif, fontSize: widget.size * 0.42, fontWeight: FontWeight.w700, color: P.marinho),
      ),
    );
    return Container(
      width: widget.size,
      height: widget.size,
      foregroundDecoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFD9D2BF))),
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
      clipBehavior: Clip.antiAlias,
      child: png == null ? letra : Image.memory(png, fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => letra),
    );
  }
}

class BancosPage extends StatefulWidget {
  final AppState s;
  const BancosPage(this.s, {super.key});
  @override
  State<BancosPage> createState() => _BancosPageState();
}

class _BancosPageState extends State<BancosPage> {
  late final List<AppBanco> _antes = widget.s.data!.bancos ?? const [];
  late final List<AppBanco> _escolhidos = [..._antes]; // na ordem em que foram escolhidos
  final _busca = TextEditingController();
  List<AppBanco>? _apps; // null: ainda procurando
  bool _todos = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _carrega();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Future<void> _carrega() async {
    final apps = Native.available ? await Native.apps() : appsDeExemplo;
    if (mounted) setState(() => _apps = apps);
  }

  void _toca(AppBanco a) {
    if (_escolhidos.any((x) => x.pacote == a.pacote)) {
      setState(() => _escolhidos.removeWhere((x) => x.pacote == a.pacote));
    } else if (_escolhidos.length < AppBanco.max) {
      setState(() => _escolhidos.add(a));
    }
  }

  Future<void> _salva() async {
    setState(() => _busy = true);
    final err = await widget.s.run(() => widget.s.store.setBancos(_escolhidos));
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
  }

  Widget _linha(AppBanco a, {String? nota}) => CheckboxListTile(
        key: ValueKey(a.pacote),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.trailing,
        secondary: IconeBanco(a, size: 52),
        title: Text(a.nome),
        subtitle: nota == null ? null : Text(nota, style: const TextStyle(fontSize: 16, color: P.apagado)),
        value: _escolhidos.any((x) => x.pacote == a.pacote),
        onChanged: _busy ? null : (_) => _toca(a),
      );

  @override
  Widget build(BuildContext context) {
    final apps = _apps;
    final grupos = separaApps(apps ?? const [], [for (final t in widget.s.data!.titulos) ?t.instituicao]);
    final sumidos = apps == null ? const <AppBanco>[] : [for (final a in _antes) if (!apps.any((x) => x.pacote == a.pacote)) a];
    final q = semAcento(_busca.text.trim());
    final outros = [for (final a in grupos.outros) if (semAcento(a.nome).contains(q)) a];
    // um app que não parece banco, mas já foi escolhido, continua à vista
    final marcados = [for (final a in grupos.outros) if (_antes.any((x) => x.pacote == a.pacote)) a];
    final fixos = [
      for (final a in sumidos) _linha(a, nota: 'Não está mais neste celular'),
      for (final a in grupos.carteira) _linha(a, nota: 'Você tem título deste banco'),
      for (final a in grupos.bancos) _linha(a),
      if (!_todos) for (final a in marcados) _linha(a),
    ];
    return SairSemSalvar(
      ocupado: _busy,
      mudou: () => !listEquals([for (final a in _escolhidos) a.pacote], [for (final a in _antes) a.pacote]),
      child: Scaffold(
        appBar: AppBar(title: const Text('Meus bancos')),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
                const Text('Marque os bancos que você quer no Início. Um toque no ícone abre o app do banco.', style: TextStyle(fontSize: 18, color: P.texto)),
                const SizedBox(height: 10),
                const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.lock_outline, size: 22, color: P.apagado),
                  SizedBox(width: 10),
                  Expanded(child: Text('O Plantio só abre o app: não vê sua conta nem sua senha.', style: TextStyle(fontSize: 16, color: P.apagado))),
                ]),
                const SizedBox(height: 12),
                if (apps == null)
                  const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                else ...[
                  if (fixos.isEmpty) const Text('Não achei app de banco neste celular.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)) else ...fixos,
                  if (!_todos)
                    LinkText('Meu banco não está na lista', onTap: () => setState(() => _todos = true))
                  else ...[
                    const SizedBox(height: 16),
                    Text('Outros apps do celular', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 10),
                    TextField(controller: _busca, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Procurar pelo nome', prefixIcon: Icon(Icons.search))),
                    const SizedBox(height: 8),
                    if (outros.isEmpty) const Text('Nenhum app com esse nome.', style: TextStyle(fontSize: 17, color: P.texto)),
                    for (final a in outros) _linha(a),
                  ],
                ],
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_escolhidos.length >= AppBanco.max) ...[
                  const Text('Cabem até ${AppBanco.max} bancos. Para pôr outro, desmarque um.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: P.texto)),
                  const SizedBox(height: 8),
                ],
                FilledButton(onPressed: _busy || apps == null ? null : _salva, child: const Text('Salvar atalhos')),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
