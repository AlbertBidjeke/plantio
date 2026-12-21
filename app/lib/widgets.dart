// Peças repetidas nas telas: caixas, barras, o mascote e os campos de valor e data.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'dates.dart';
import 'format.dart';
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
class Mascot extends StatelessWidget {
  final double size;
  const Mascot({super.key, this.size = 52});
  @override
  Widget build(BuildContext context) => ClipOval(
        child: Container(
          width: size,
          height: size,
          color: P.marinho,
          child: Image.asset('assets/mascote.png', fit: BoxFit.cover, semanticLabel: 'Mascote do Plantio, um joão-de-barro'),
        ),
      );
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

void showMsg(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Pergunta sim/não. Devolve true se a pessoa confirmou.
Future<bool> confirm(BuildContext context, String title, String text, {String yes = 'Sim', bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text, style: const TextStyle(fontSize: 18)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: P.vermelho, minimumSize: const Size(64, 48)) : FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// Campo de valor em reais: só números e vírgula, teclado numérico.
class MoneyField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? helper;
  final bool big;
  final ValueChanged<String>? onChanged;
  const MoneyField({super.key, required this.controller, required this.label, this.helper, this.big = false, this.onChanged});
  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(14)],
        style: big ? const TextStyle(fontFamily: serif, fontSize: 30, fontWeight: FontWeight.w700, color: P.marinho) : const TextStyle(fontSize: 20),
        decoration: InputDecoration(labelText: label, prefixText: 'R\$ ', helperText: helper, helperMaxLines: 3),
        onChanged: onChanged,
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
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(child: Text(k, style: const TextStyle(fontSize: 17, color: P.texto))),
          Text(v, style: TextStyle(fontSize: 18, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: color ?? P.tinta, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      );
}

/// Recarrega quando os valores são escondidos ou mostrados (o olho do topo).
class Discreet extends StatelessWidget {
  final WidgetBuilder builder;
  const Discreet({super.key, required this.builder});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(valueListenable: discreet, builder: (c, _, _) => builder(c));
}
