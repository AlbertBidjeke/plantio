// Resumo para o Imposto de Renda, aberto na aba Renda: escolhe o ano, confere na tela e, se quiser, guarda em PDF.

import 'package:material_ui/material_ui.dart';

import '../imposto.dart';
import '../native.dart';
import '../relatorio_pdf.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'consultor.dart' show SecaoNaTela;

Future<void> openImposto(BuildContext context, AppState s) => Navigator.push(context, MaterialPageRoute(builder: (_) => ImpostoPage(s)));

class ImpostoPage extends StatefulWidget {
  final AppState s;
  const ImpostoPage(this.s, {super.key});
  @override
  State<ImpostoPage> createState() => _ImpostoPageState();
}

class _ImpostoPageState extends State<ImpostoPage> {
  late int _ano = anoSugerido(widget.s.data!);
  bool _busy = false;

  Future<void> _pdf() async {
    if (!Native.available) return showMsg(context, 'O PDF só pode ser feito no celular.');
    setState(() => _busy = true);
    try {
      final bytes = await relatorioPdf(resumoIr(widget.s.carteira!, _ano));
      await Native.shareFile('Plantio-imposto-de-renda-$_ano.pdf', bytes, tipo: 'application/pdf', assunto: 'Resumo para o Imposto de Renda', titulo: 'Guardar ou enviar o resumo');
    } catch (_) {
      if (mounted) showMsg(context, 'Não consegui preparar o PDF. Tente de novo.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Imposto de Renda')),
        body: SafeArea(
          child: Discreet(builder: (context) {
            final r = resumoIr(widget.s.carteira!, _ano, tela: true);
            return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
              DropdownButtonFormField<int>(
                initialValue: _ano,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ano'),
                items: [for (final a in anosDoIr(widget.s.data!)) DropdownMenuItem(value: a, child: Text('$a (declaração de ${a + 1})', style: const TextStyle(fontSize: 18)))],
                onChanged: (v) => setState(() => _ano = v ?? _ano),
              ),
              const SizedBox(height: 16),
              Text(r.subtitulo, style: const TextStyle(fontSize: 17, color: P.apagado)),
              for (final x in r.secoes) SecaoNaTela(x),
              const SizedBox(height: 20),
              const Text('O PDF vai com valores em reais e sem senha.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: P.texto)),
              const SizedBox(height: 8),
              FilledButton.icon(onPressed: _busy ? null : _pdf, icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('Guardar em PDF')),
            ]);
          }),
        ),
      );
}
