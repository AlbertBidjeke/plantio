// O valor em reais enquanto é digitado: os pontos de milhar aparecem sozinhos.

import 'package:flutter/services.dart';

import 'format.dart';

/// Formata a cada tecla. Vírgula é decimal. O ponto digitado espera: com até dois números depois, são centavos ("12.50");
/// com três, é milhar ("2.000" são dois mil), como se escreve no Brasil. Não deixa passar um valor que o app leria de outro jeito.
class ValorEmReais extends TextInputFormatter {
  const ValorEmReais();
  static const maxInteiros = 10;

  static final _digito = RegExp(r'\d'), _separador = RegExp('[.,]');

  /// Onde está o separador dos centavos num texto já formatado. null: não tem (os pontos são de milhar).
  static int? _decimal(String t) {
    final v = t.indexOf(',');
    if (v >= 0) return v;
    final p = t.lastIndexOf('.');
    return p >= 0 && (t.length - p - 1 < 3 || t.substring(0, p) == '0') ? p : null;
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final velho = oldValue.text, novo = newValue.text.replaceAll(RegExp(r'[^\d.,]'), '');
    if (novo == velho) return newValue.text == velho ? newValue : oldValue;
    if (novo.isEmpty) return const TextEditingValue(selection: TextSelection.collapsed(offset: 0));

    // o que ficou à esquerda e à direita do que mudou, sem os pontos de milhar
    var p = 0, q = 0;
    final menor = velho.length < novo.length ? velho.length : novo.length;
    while (p < menor && velho[p] == novo[p]) {
      p++;
    }
    while (q < menor - p && velho[velho.length - 1 - q] == novo[novo.length - 1 - q]) {
      q++;
    }
    final dec = _decimal(velho);
    String semMilhar(int de, int ate) => [for (var i = de; i < ate; i++) if (velho[i] != '.' || i == dec) velho[i]].join();
    var esquerda = semMilhar(0, p);
    final direita = semMilhar(velho.length - q, velho.length), meio = novo.substring(p, novo.length - q);
    // apagou só um ponto de milhar: apaga o número antes dele, senão a tecla parece não funcionar
    if (meio.isEmpty && velho.length - p - q == 1 && velho[p] == '.' && p != dec && esquerda.isNotEmpty) esquerda = esquerda.substring(0, esquerda.length - 1);

    final String inteiros, centavos, sep;
    if (meio.length > 1 && meio.contains(_separador)) {
      // colado de outro lugar: vale a leitura completa, inclusive "1,234.56"
      final v = separaValor(esquerda + meio + direita);
      if (v == null) return oldValue;
      inteiros = v.$1;
      centavos = v.$2;
      sep = centavos.isEmpty ? '' : ',';
      if (centavos.length > 2) return oldValue;
    } else {
      // trocou de ideia entre ponto e vírgula: fica o último
      if (_separador.hasMatch(meio) && esquerda.isNotEmpty && _separador.hasMatch(esquerda[esquerda.length - 1])) esquerda = esquerda.substring(0, esquerda.length - 1);
      final t = esquerda + meio + direita;
      final i = t.indexOf(_separador);
      if (i != t.lastIndexOf(_separador)) return oldValue; // um separador só
      final antes = i < 0 ? t : t.substring(0, i), depois = i < 0 ? '' : t.substring(i + 1);
      final zero = antes.replaceAll('0', '').isEmpty;
      if (depois.length > 2 && (t[i] == ',' || zero)) return oldValue; // não existe um terceiro centavo
      final milhar = depois.length > 2;
      inteiros = milhar ? antes + depois : antes;
      centavos = milhar ? '' : depois;
      sep = i < 0 || milhar ? '' : t[i];
    }
    if (inteiros.isEmpty && centavos.isEmpty && sep.isEmpty) return const TextEditingValue(selection: TextSelection.collapsed(offset: 0));
    final limpo = inteiros.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (limpo.length > maxInteiros) return oldValue;
    final texto = '${comMilhar(limpo.isEmpty ? '0' : limpo)}$sep$centavos';

    // o cursor fica com os mesmos números à direita
    final fim = sep.isEmpty ? null : texto.length - centavos.length - 1;
    var faltam = [for (final c in direita.split('')) if (_digito.hasMatch(c) || (sep.isNotEmpty && _separador.hasMatch(c))) c].length;
    var pos = texto.length;
    while (faltam > 0 && pos > 0) {
      pos--;
      if (texto[pos] != '.' || pos == fim) faltam--;
    }
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: pos));
  }

  /// Ao sair do campo: "12.5" vira "12,5" e um separador sobrando some. O valor é o mesmo.
  static String arruma(String t) {
    final i = _decimal(t);
    if (i == null) return t;
    return i == t.length - 1 ? t.substring(0, i) : '${t.substring(0, i)},${t.substring(i + 1)}';
  }
}
