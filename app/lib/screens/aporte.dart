// Registrar aporte: quanto, onde (um título que a pessoa já tem ou um novo) e quando.
// Mostra antes de salvar quanto a renda por mês sobe com este aporte.

import 'package:material_ui/material_ui.dart';

import '../carteira.dart';
import '../dates.dart';
import '../format.dart';
import '../model.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'titulo_form.dart';

Future<void> openAporte(BuildContext context, AppState s, {int? tituloId}) =>
    Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => AportePage(s, tituloId: tituloId)));

class AportePage extends StatefulWidget {
  final AppState s;
  final int? tituloId;
  const AportePage(this.s, {super.key, this.tituloId});
  @override
  State<AportePage> createState() => _AportePageState();
}

class _AportePageState extends State<AportePage> {
  final _valor = TextEditingController();
  final _saldo = TextEditingController();
  final _draft = TituloDraft();
  late String _data = widget.s.data!.hoje;
  int? _titulo; // null: título novo
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // padrão: o título da aplicação mais recente (quem aplica todo mês costuma repetir o mesmo)
    final abertos = {for (final t in widget.s.carteira!.abertos) t.id};
    Mov? ultima;
    for (final m in widget.s.data!.movs) {
      if (m.tipo == 'aplicacao' && abertos.contains(m.tituloId) && (ultima == null || m.data.compareTo(ultima.data) >= 0)) ultima = m;
    }
    _titulo = widget.tituloId ?? ultima?.tituloId;
  }

  @override
  void dispose() {
    _valor.dispose();
    _saldo.dispose();
    _draft.dispose();
    super.dispose();
  }

  /// Aplicação antiga: pede o saldo de hoje para a conta começar certa.
  bool get _pedeSaldo => _titulo == null && daysBetween(_data, widget.s.data!.hoje) > 31;

  /// Renda mensal depois do aporte (com a taxa do título escolhido ou do novo).
  (double, double)? _preview() {
    final cents = parseCents(_valor.text);
    if (cents == null || cents <= 0) return null;
    final c = widget.s.carteira!;
    final antes = c.rendaMensal();
    double rate;
    if (_titulo != null) {
      final t = widget.s.data!.titulo(_titulo!);
      if (t == null) return null;
      rate = c.netMonthlyRate(t);
    } else {
      final j = _draft.toJson();
      final taxa = j['taxa'] as double?;
      if (_draft.precisaTaxa && taxa == null) return null;
      final r = c.curves.monthlyRate(_draft.indexador, taxa);
      rate = (_draft.produto == 'lci_lca' || _draft.produto == 'poupanca') ? r : r * (1 - longTermIr);
    }
    return (antes + cents / 100 * rate, cents / 100 * rate);
  }

  Future<void> _save() async {
    final cents = parseCents(_valor.text);
    if (cents == null || cents <= 0) return showMsg(context, 'Digite quanto você aplicou.');
    final s = widget.s;
    String? err;
    if (_titulo == null) {
      final e = _draft.erro();
      if (e != null) return showMsg(context, e);
      int? saldo;
      if (_pedeSaldo && _saldo.text.trim().isNotEmpty) {
        saldo = parseCents(_saldo.text);
        if (saldo == null) return showMsg(context, 'Confira o saldo de hoje.');
      }
      setState(() => _busy = true);
      err = await s.run(() => s.store.createTitulo(_draft.toJson(), date: _data, cents: cents, balanceCents: saldo, balanceDate: s.data!.hoje));
    } else {
      setState(() => _busy = true);
      err = await s.run(() => s.store.addMov(_titulo!, type: 'aplicacao', date: _data, cents: cents));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return showMsg(context, err);
    Navigator.pop(context);
    showMsg(context, 'Aporte salvo. Mais uma semente plantada!');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final d = s.data!, c = s.carteira!;
    final abertos = c.abertos;
    final p = _preview();
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar aporte')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          Box(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: const Row(children: [
              Mascot(size: 44),
              SizedBox(width: 12),
              Expanded(
                child: Text('O valor, a taxa e o vencimento estão no comprovante da aplicação, no app do banco ou da corretora.',
                    style: TextStyle(fontSize: 16, color: P.texto)),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          MoneyField(controller: _valor, label: 'Quanto você aplicou?', big: true, onChanged: (_) => setState(() {})),
          const SizedBox(height: 18),
          DateField(label: 'Quando', value: _data, first: '2000-01-01', last: d.hoje, onChanged: (v) => setState(() => _data = v ?? d.hoje)),
          const SizedBox(height: 24),
          Text('Onde você aplicou?', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          RadioGroup<int?>(
            groupValue: _titulo,
            onChanged: (v) => setState(() => _titulo = v),
            child: Column(children: [
              for (final t in abertos)
                RadioListTile<int?>(
                  value: t.id,
                  title: Text(t.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  subtitle: Text('${t.rendeComo}${t.vencimento == null ? '' : ' · vence ${dateBr(t.vencimento!)}'}', style: const TextStyle(fontSize: 15)),
                ),
              const RadioListTile<int?>(value: null, title: Text('Um título novo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
            ]),
          ),
          if (_titulo == null) ...[
            const SizedBox(height: 12),
            Box(child: TituloForm(draft: _draft, metas: d.metas, hoje: d.hoje, onChanged: () => setState(() {}))),
            if (_pedeSaldo) ...[
              const SizedBox(height: 16),
              MoneyField(
                controller: _saldo,
                label: 'Saldo de hoje no extrato (opcional)',
                helper: 'Aplicação antiga: com o saldo bruto de hoje, a conta do app começa igual à do banco.',
              ),
            ],
          ],
          if (p != null) ...[
            const SizedBox(height: 20),
            Discreet(
              builder: (_) => Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: P.marinho, borderRadius: BorderRadius.circular(20)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Com este aporte, sua renda por mês sobe para', style: TextStyle(fontSize: 17, color: P.azulClaro)),
                  const SizedBox(height: 4),
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Text(money0(p.$1), style: const TextStyle(fontFamily: serif, fontSize: 30, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(width: 10),
                    Text('+ ${money(p.$2)}', style: const TextStyle(fontSize: 18, color: P.verdeClaro, fontWeight: FontWeight.w700)),
                  ]),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)) : const Text('Salvar aporte')),
        ]),
      ),
    );
  }
}

