import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);
final _brl0 = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 0);

/// Modo discreto (o olho no topo): esconde todos os valores em reais.
final discreet = ValueNotifier<bool>(false);

String money(double v, {bool always = false}) => discreet.value && !always ? 'R\$ ••••' : _brl.format(v);

/// Sem centavos, para números grandes (R$ 412.380).
String money0(double v, {bool always = false}) => discreet.value && !always ? 'R\$ ••••' : _brl0.format(v);

String moneyShort(double v) {
  if (discreet.value) return '••••';
  if (v.abs() >= 1000) {
    final k = (v / 1000).toStringAsFixed(v.abs() >= 10000 ? 0 : 1).replaceAll('.', ',').replaceAll(RegExp(r',0$'), '');
    return 'R\$ $k mil';
  }
  return 'R\$ ${v.round()}';
}

/// 0,0105 -> "1,05%"
String pct(double v, {int decimals = 2, bool sign = false}) {
  final s = (v * 100).toStringAsFixed(decimals).replaceAll('.', ',');
  return '${sign && v > 0 ? '+' : ''}$s%';
}

const _months = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const _monthsFull = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

/// 2026-12-09 -> 09/12/2026
String dateBr(String iso) => '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';

/// 2026-12-09 ou 2026-12 -> dez/26
String monthShort(String iso) => '${_months[int.parse(iso.substring(5, 7)) - 1]}/${iso.substring(2, 4)}';

/// 2027-07 -> julho de 2027
String monthLong(String ym) => '${_monthsFull[int.parse(ym.substring(5, 7)) - 1]} de ${ym.substring(0, 4)}';

/// "03-14" -> "14 de março"
String diaMesBr(String md) => '${int.parse(md.substring(3, 5))}${md.endsWith('-01') ? 'º' : ''} de ${_monthsFull[int.parse(md.substring(0, 2)) - 1]}';

/// 2026-12-09 -> dezembro
String monthName(String iso) => _monthsFull[int.parse(iso.substring(5, 7)) - 1];

/// "1234567" -> "1.234.567" (só números)
String comMilhar(String n) => n.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');

/// 1234.5 -> "1.234,50", para um campo já preenchido
String valorNoCampo(double v) {
  final [reais, centavos] = v.toStringAsFixed(2).split('.');
  return '${comMilhar(reais)},$centavos';
}

/// Os reais e os centavos de um valor escrito por uma pessoa, só com os números. null: não dá para saber.
/// O último separador é o dos centavos: "1.234,56", "1234.56" e, colado de fora, "1,234.56".
/// Seguido de três números, é de milhar, como se escreve no Brasil: "2.000" são dois mil. Mas "0,500" são centavos.
(String, String)? separaValor(String s) {
  var t = s.replaceAll('R\$', '').replaceAll(RegExp(r'\s'), '');
  if (t.endsWith(',') || t.endsWith('.')) t = t.substring(0, t.length - 1); // ainda digitando
  if (!RegExp(r'^[\d.,]*\d$').hasMatch(t)) return null;
  final i = t.lastIndexOf(RegExp('[.,]'));
  if (i < 0) return (t, '');
  final sep = t[i], antes = t.substring(0, i), depois = t.substring(i + 1);
  final outro = sep == ',' ? '.' : ',';
  bool emGrupos(String x, String ponto) => RegExp('^\\d{1,3}(\\$ponto\\d{3})*\$').hasMatch(x);
  if (antes.contains(outro)) {
    // dois separadores diferentes: o último é o dos centavos
    return emGrupos(antes, outro) ? (antes.replaceAll(outro, ''), depois) : null;
  }
  if (depois.length == 3 && emGrupos(antes, sep) && !antes.startsWith('0')) return (antes.replaceAll(sep, '') + depois, '');
  if (!antes.contains(sep)) return (antes.isEmpty ? '0' : antes, depois);
  return depois.length < 3 && emGrupos(antes, sep) ? (antes.replaceAll(sep, ''), depois) : null; // "1.234.56"
}

/// O valor escrito, em centavos. null: vazio ou não é um valor.
int? parseCents(String s) {
  final p = separaValor(s);
  if (p == null) return null;
  final v = double.tryParse('${p.$1}.${p.$2.isEmpty ? '0' : p.$2}');
  if (v == null || v > 1e10) return null;
  return (v * 100).round();
}

/// "12,5" ou "12.5" -> 12.5
double? parseRate(String s) {
  final t = s.replaceAll('%', '').replaceAll(' ', '').replaceAll(',', '.').trim();
  return t.isEmpty ? null : double.tryParse(t);
}

/// "15/01/2030" -> "2030-01-15" (null se não for uma data de verdade)
String? parseDateBr(String s) {
  final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(s.trim());
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
  final dt = DateTime.utc(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return '${y.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}
