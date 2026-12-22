// Peças repetidas nas telas: caixas, barras, o mascote e os campos de valor e data.

import 'package:material_ui/material_ui.dart';

import 'campo_valor.dart';
import 'dates.dart';
import 'format.dart';
import 'model.dart';
import 'state.dart';
import 'theme.dart';

/// Caixa branca com borda creme (o cartão padrão do Plantio).
class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color color, border;
  const Box({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.onTap, this.color = Colors.white, this.border = P.borda});

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

/// Aviso dourado (vencimento, FGC, faixa do IR).
class Notice extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const Notice({super.key, required this.icon, required this.title, required this.text, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Box(
        color: P.avisoFundo,
        border: P.avisoBorda,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 30, color: P.douradoTexto),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta)),
              const SizedBox(height: 6),
              Text(text, style: const TextStyle(fontSize: 17, color: P.texto)),
              if (action != null) ...[
                const SizedBox(height: 4),
                LinkText(action!, onTap: onAction),
              ],
            ]),
          ),
        ]),
      );
}

/// Um campo de texto numa janela: o controlador vive enquanto a janela está na tela, inclusive enquanto ela fecha.
class ComTexto extends StatefulWidget {
  final String inicial;
  final Widget Function(BuildContext context, TextEditingController ctrl) builder;
  const ComTexto(this.inicial, {super.key, required this.builder});
  @override
  State<ComTexto> createState() => _ComTextoState();
}

class _ComTextoState extends State<ComTexto> {
  late final _ctrl = TextEditingController(text: widget.inicial);
  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _ctrl);
}

/// Link dourado sublinhado, com área de toque de 48.
class LinkText extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  const LinkText(this.text, {super.key, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: Text(text,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: P.douradoTexto, decoration: TextDecoration.underline, decorationColor: P.douradoTexto)),
          ),
        ),
      );
}

/// Barra de progresso arredondada.
class Bar extends StatelessWidget {
  final double value; // 0 a 1
  final Color color;
  final double height;
  const Bar(this.value, {super.key, this.color = P.marinho, this.height = 12});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: Stack(children: [
            const Positioned.fill(child: ColoredBox(color: P.trilho)),
            FractionallySizedBox(widthFactor: value.clamp(0.0, 1.0), child: ColoredBox(color: color, child: const SizedBox.expand())),
          ]),
        ),
      );
}

/// O joão-de-barro, redondo.
/// O que o joão-de-barro está fazendo. Cada cena é um arquivo em assets/cenas.
enum Cena {
  ola('assets/mascote.png'),
  plantando('assets/cenas/plantando.png'),
  regando('assets/cenas/regando.png'),
  construindo('assets/cenas/construindo.png'),
  guardando('assets/cenas/guardando.png'),
  comemorando('assets/cenas/comemorando.png'),
  descansando('assets/cenas/descansando.png');

  final String arquivo;
  const Cena(this.arquivo);
}

class Mascot extends StatelessWidget {
  final double size;
  final Cena cena;
  const Mascot({super.key, this.size = 52, this.cena = Cena.ola});
  @override
  Widget build(BuildContext context) => ClipOval(
        child: Container(
          width: size,
          height: size,
          color: P.marinho,
          child: Image.asset(
            cena.arquivo,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            semanticLabel: cena == Cena.ola ? 'Mascote do Plantio, um joão-de-barro' : 'João-de-barro ${cena.name}',
          ),
        ),
      );
}

/// Em que etapa está a casinha da meta: 0 (só o começo) a 5 (pronta, só com 100%).
int etapaCasinha(double progresso) => progresso >= 1 ? 5 : (progresso.clamp(0.0, 1.0) * 5).floor();

/// A casinha de barro que o joão-de-barro constrói: cresce com a meta e fica pronta nos 100%.
class Casinha extends StatelessWidget {
  final double progresso, size;
  const Casinha(this.progresso, {super.key, this.size = 72});
  @override
  Widget build(BuildContext context) {
    final etapa = etapaCasinha(progresso);
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: P.marinho,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: Image.asset(
            'assets/casinha/etapa$etapa.png',
            key: ValueKey(etapa),
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            semanticLabel: etapa == 5 ? 'Casinha pronta' : 'Casinha em construção, etapa ${etapa + 1} de 6',
          ),
        ),
      ),
    );
  }
}

/// Título de seção com um link opcional à direita.
class SectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
        if (action != null) LinkText(action!, onTap: onAction),
      ]);
}

void showMsg(BuildContext context, String msg, {Cena? cena}) => _aviso(ScaffoldMessenger.of(context), msg, cena: cena);

void _aviso(ScaffoldMessengerState m, String msg, {Cena? cena, VoidCallback? desfazer}) => m
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    content: cena == null ? Text(msg) : Row(children: [Mascot(size: 64, cena: cena), const SizedBox(width: 14), Expanded(child: Text(msg))]),
    action: desfazer == null ? null : SnackBarAction(label: 'Desfazer', textColor: P.douradoClaro, onPressed: desfazer),
    duration: Duration(seconds: desfazer == null ? 4 : 8),
    persist: false, // com botão, o padrão seria ficar na tela até tocar
  ));

/// Avisa o que foi feito e oferece desfazer por alguns segundos. Chame logo depois de [AppState.run] dar certo.
void showDesfazer(BuildContext context, AppState s, String msg, {Cena? cena}) {
  final m = ScaffoldMessenger.of(context); // a tela que chamou pode já ter fechado quando a pessoa tocar
  final versao = s.store.versao;
  _aviso(m, msg, cena: cena, desfazer: () async {
    final err = await s.run(() => s.store.desfazer(versao));
    if (m.mounted) _aviso(m, err ?? 'Desfeito. Voltou como estava.');
  });
}

/// Pergunta sim/não. Devolve true se a pessoa confirmou.
Future<bool> confirm(BuildContext context, String title, String text, {String yes = 'Sim', String no = 'Cancelar', bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text, style: const TextStyle(fontSize: 18)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: P.vermelho, minimumSize: const Size(64, 48)) : FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// Tela com campos: ao fechar sem salvar, pergunta antes, se a pessoa já preencheu alguma coisa.
class SairSemSalvar extends StatelessWidget {
  final bool Function() mudou;
  final bool ocupado; // gravando: espera terminar
  final Widget child;
  const SairSemSalvar({super.key, required this.mudou, this.ocupado = false, required this.child});
  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (saiu, _) async {
          if (saiu || ocupado) return;
          final nav = Navigator.of(context);
          if (mudou() && !await confirm(context, 'Sair sem salvar?', 'O que você preencheu aqui vai se perder.', yes: 'Sair', no: 'Continuar aqui')) return;
          if (nav.mounted) nav.pop();
        },
        child: child,
      );
}

/// Atalhos de valor embaixo de um campo: um toque preenche. O que está escrito no campo fica marcado.
class QuickValues extends StatelessWidget {
  final TextEditingController controller;
  /// (rótulo, texto que vai para o campo)
  final List<(String, String)> options;
  final VoidCallback? onPicked;
  const QuickValues({super.key, required this.controller, required this.options, this.onPicked});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, v, _) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (label, value) in options)
              ChoiceChip(
                label: Text(label, style: TextStyle(fontSize: 17, color: v.text.trim() == value ? Colors.white : P.tinta, fontWeight: FontWeight.w600)),
                selected: v.text.trim() == value,
                selectedColor: P.marinho,
                showCheckmark: false,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                onSelected: (_) {
                  controller.text = value;
                  controller.selection = TextSelection.collapsed(offset: value.length);
                  onPicked?.call();
                },
              ),
          ]),
        ),
      );
}

/// "1.000" / "6,5" (sem centavos quando inteiro), para os atalhos.
String plainNumber(double v) {
  final inteiro = v == v.roundToDouble();
  if (inteiro) return comMilhar(v.round().toString());
  final [reais, centavos] = v.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '').split('.');
  return '${comMilhar(reais)},$centavos';
}

/// Campo de valor em reais: teclado numérico, e os pontos de milhar aparecem sozinhos.
class MoneyField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? helper;
  final bool big;
  final ValueChanged<String>? onChanged;
  const MoneyField({super.key, required this.controller, required this.label, this.helper, this.big = false, this.onChanged});
  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: (dentro) {
          if (dentro) return;
          final t = ValorEmReais.arruma(controller.text);
          if (t != controller.text) controller.text = t;
        },
        child: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: const [ValorEmReais()],
          style: big ? const TextStyle(fontFamily: serif, fontSize: 30, fontWeight: FontWeight.w700, color: P.marinho) : const TextStyle(fontSize: 20),
          decoration: InputDecoration(labelText: label, prefixText: 'R\$ ', helperText: helper, helperMaxLines: 3),
          onChanged: onChanged,
        ),
      );
}

/// Campo de data: toca e abre o calendário (em português). Mostra dd/mm/aaaa.
/// [typed]: abre já com o campo para digitar a data (melhor para vencimentos, anos à frente).
class DateField extends StatelessWidget {
  final String label;
  final String? value; // AAAA-MM-DD
  final String first, last;
  final ValueChanged<String?> onChanged;
  final bool clearable, typed;
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.first,
    required this.last,
    required this.onChanged,
    this.clearable = false,
    this.typed = false,
  });

  /// AAAA-MM-DD -> data local à meia-noite (sem passar por UTC, que voltaria um dia no Brasil).
  static DateTime _local(String iso) => DateTime(int.parse(iso.substring(0, 4)), int.parse(iso.substring(5, 7)), int.parse(iso.substring(8, 10)));

  Future<void> _pick(BuildContext context) async {
    final today = isoDate(DateTime.now());
    var init = value ?? (today.compareTo(last) > 0 ? last : today);
    if (init.compareTo(first) < 0) init = first;
    if (init.compareTo(last) > 0) init = last;
    final d = await showDatePicker(
      context: context,
      initialDate: _local(init),
      firstDate: _local(first),
      lastDate: _local(last),
      helpText: label,
      initialEntryMode: typed ? DatePickerEntryMode.input : DatePickerEntryMode.calendar,
      fieldHintText: 'dd/mm/aaaa',
      fieldLabelText: label,
      errorFormatText: 'Use dd/mm/aaaa',
      errorInvalidText: 'Data fora do período aceito',
    );
    if (d != null) onChanged(isoDate(d));
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => _pick(context),
        borderRadius: BorderRadius.circular(14),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: clearable && value != null
                ? IconButton(tooltip: 'Tirar a data', icon: const Icon(Icons.close), onPressed: () => onChanged(null))
                : const Icon(Icons.calendar_month_outlined),
          ),
          child: Text(value == null ? 'Escolher' : dateBr(value!), style: const TextStyle(fontSize: 20)),
        ),
      );
}

/// Linha "rótulo ........ valor".
class KV extends StatelessWidget {
  final String k, v;
  final Color? color;
  final bool bold;
  const KV(this.k, this.v, {super.key, this.color, this.bold = false});
  @override
  Widget build(BuildContext context) {
    final nome = Text(k, style: const TextStyle(fontSize: 17, color: P.texto));
    final valor = Text(v, style: TextStyle(fontSize: 18, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: color ?? P.tinta, fontFeatures: const [FontFeature.tabularFigures()]));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      // com letra grande, o valor desce para a linha de baixo quando não cabe ao lado
      child: MediaQuery.textScalerOf(context).scale(10) > 12.5
          ? SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [nome, valor]))
          : Row(children: [Expanded(child: nome), const SizedBox(width: 8), valor]),
    );
  }
}

/// "Resgate a qualquer dia", "Resgate só no vencimento"... null: não se sabe.
String? saqueTexto(Titulo t) => !t.podePrender
    ? null
    : switch (t.saque) {
        null => null,
        saqueSempre => 'Resgate a qualquer dia',
        saqueNoVencimento => 'Resgate só no vencimento',
        final data => 'Resgate a partir de ${dateBr(data)}',
      };

/// null: só paga no resgate ou no vencimento.
String? jurosTexto(Titulo t) => switch (t.juros) { 'mensal' => 'Paga juros todo mês, na sua conta', 'semestral' => 'Paga juros a cada seis meses, na sua conta', _ => null };

/// Recarrega quando os valores são escondidos ou mostrados (o olho do topo).
class Discreet extends StatelessWidget {
  final WidgetBuilder builder;
  const Discreet({super.key, required this.builder});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(valueListenable: discreet, builder: (c, _, _) => builder(c));
}
