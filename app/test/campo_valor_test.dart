// O valor em reais: como é lido e como aparece enquanto a pessoa digita.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/campo_valor.dart';
import 'package:plantio/format.dart';
import 'package:plantio/model.dart';
import 'package:plantio/screens/aporte.dart';
import 'package:plantio/theme.dart';
import 'package:plantio/widgets.dart';

const f = ValorEmReais();
TextEditingValue v(String t, [int? cursor]) => TextEditingValue(text: t, selection: TextSelection.collapsed(offset: cursor ?? t.length));

/// Uma tecla no cursor. '<' apaga.
TextEditingValue tecla(TextEditingValue a, String k) {
  final c = a.selection.baseOffset, t = a.text;
  if (k == '<') return c == 0 ? a : f.formatEditUpdate(a, v(t.substring(0, c - 1) + t.substring(c), c - 1));
  return f.formatEditUpdate(a, v(t.substring(0, c) + k + t.substring(c), c + 1));
}

List<String> digita(String teclas, [String inicial = '']) {
  var a = v(inicial);
  return [for (final k in teclas.split('')) (a = tecla(a, k)).text];
}

void main() {
  test('lê o que a pessoa escreve', () {
    for (final (t, cents) in [
      ('1234,56', 123456), ('1234.56', 123456), ('1.234,56', 123456), ('12.5', 1250), ('2.000', 200000), ('1.250.000', 125000000),
      ('1,234.56', 123456), ('1,234,567.89', 123456789), ('1,234', 123400), ('1.234.56', 123456), // formato americano e o ponto dos centavos
      ('0.500', 50), ('0,50', 50), (',5', 50), ('1.234,', 123400), ('12.', 1200), ('R\$ 1.234,56', 123456), ('R\$\u00A0700,00', 70000), ('0', 0),
    ]) {
      expect(parseCents(t), cents, reason: t);
    }
    for (final t in ['', '.', ',', 'abc', '1.2.3', '12.34,5', '-5', '1,2,3', '99.999.999.999']) {
      expect(parseCents(t), null, reason: t);
    }
  });

  test('os pontos aparecem sozinhos', () {
    expect(digita('1234567'), ['1', '12', '123', '1.234', '12.345', '123.456', '1.234.567']);
    expect(digita('1234,567'), ['1', '12', '123', '1.234', '1.234,', '1.234,5', '1.234,56', '1.234,56']);
    expect(digita('<<<<', '12.345'), ['1.234', '123', '12', '1']);
  });

  test('quem digita o ponto: milhar com três números, centavos com até dois', () {
    expect(digita('2.0000'), ['2', '2.', '2.0', '2.00', '2.000', '20.000']);
    expect(digita('12.50'), ['1', '12', '12.', '12.5', '12.50']);
    expect(digita('1234.56'), ['1', '12', '123', '1.234', '1.234.', '1.234.5', '1.234.56']);
    expect(digita('<<', '12.50'), ['12.5', '12.']);
    expect(digita('.,', '12'), ['12.', '12,']); // trocou de ideia
    expect(digita('.500').last, '0.50');
    expect(digita(',5').last, '0,5');
    expect(digita('0050').last, '50');
    expect(digita('5,,.5').last, '5.5');
    expect(digita('12345678901').last, '1.234.567.890'); // até dez números
    expect([ValorEmReais.arruma('12.5'), ValorEmReais.arruma('1.234.56'), ValorEmReais.arruma('2.000'), ValorEmReais.arruma('1.234,'), ValorEmReais.arruma('7,5')],
        ['12,5', '1.234,56', '2.000', '1.234', '7,5']);
  });

  test('o que aparece no campo é sempre o que o app lê, em qualquer sequência de teclas', () {
    // confere com uma conta à parte: os números na tela, com os centavos depois do separador
    var semente = 7;
    int sorteia(int n) => (semente = (semente * 1103515245 + 12345) & 0x7fffffff) % n;
    for (var rodada = 0; rodada < 3000; rodada++) {
      var a = v('');
      for (var i = 0; i < 14; i++) {
        final k = '0123456789.,<<'[sorteia(14)];
        if (sorteia(5) == 0) a = v(a.text, sorteia(a.text.length + 1));
        a = tecla(a, k);
        expect(a.selection.baseOffset, inInclusiveRange(0, a.text.length));
        if (a.text.isEmpty) continue;
        final cents = parseCents(a.text);
        expect(cents, isNotNull, reason: a.text);
        expect(parseCents(ValorEmReais.arruma(a.text)), cents, reason: a.text);
        final m = RegExp(r'^(\d{1,3}(?:\.\d{3})*)(?:[.,](\d{0,2}))?$').firstMatch(a.text);
        expect(m, isNotNull, reason: a.text);
        expect(cents, int.parse(m![1]!.replaceAll('.', '')) * 100 + int.parse((m[2] ?? '').padRight(2, '0')), reason: a.text);
      }
    }
  });

  test('mexer no meio mantém o cursor no lugar', () {
    var a = tecla(v('1.234.567', 5), '9'); // 1.234|.567
    expect((a.text, a.selection.baseOffset), ('12.349.567', 7));
    a = tecla(v('1.234', 2), '<'); // apagar o ponto apaga o número antes dele
    expect((a.text, a.selection.baseOffset), ('234', 0));
    a = tecla(v('1.234,56', 5), '<');
    expect((a.text, a.selection.baseOffset), ('123,56', 3));
    expect(tecla(v('123.456', 1), ',').text, '123.456'); // sobrariam cinco centavos: não muda
  });

  test('colar', () {
    String cola(String t, [String em = '']) => f.formatEditUpdate(v(em), v(em + t)).text;
    expect([cola('1,234.56'), cola('R\$ 1.234,56'), cola('1234567'), cola('2.000'), cola('1234.5'), cola('700,00')], ['1.234,56', '1.234,56', '1.234.567', '2.000', '1.234,5', '700,00']);
    expect(cola('1.2.3.4'), '');
    expect(cola('oi', '50'), '50');
  });

  test('atalhos do aporte: o último, os que mais se repetem e valores redondos', () {
    List<String> atalhos(List<(String, double)> l, {String tipo = 'aplicacao'}) =>
        [for (final (r, t) in atalhosDeAporte([for (final (i, (d, x)) in l.indexed) Mov(i + 1, 1, d, tipo, (x * 100).round())])) r.startsWith('Último') ? '*$t' : t];
    const todos = ['100', '300', '500', '1.000', '2.000', '5.000', '10.000'];
    expect(atalhos([]), todos);
    expect(atalhos([('2026-01-10', 700)], tipo: 'resgate'), todos); // só aportes contam
    expect(atalhos([('2026-01-10', 700)]), ['*700', '100', '300', '500', '1.000', '2.000']);
    expect(atalhos([('2026-01-10', 300)]), ['*300', '100', '500', '1.000', '2.000', '5.000']); // sem repetir
    expect(
      atalhos([
        ('2026-01-10', 750), ('2026-02-10', 750), ('2026-03-10', 750), // três vezes
        ('2026-01-11', 1234.5), ('2026-04-10', 1234.5), // duas, a mais recente
        ('2026-01-12', 80), ('2026-02-12', 80), ('2026-01-13', 60), ('2026-01-14', 60), // o quarto não cabe
        ('2026-05-10', 9000), // uma vez só não é hábito
        ('2026-06-10', 100), // o último
      ]),
      ['*100', '750', '1.234,50', '80', '300', '500'],
    );
    for (final (_, t) in atalhosDeAporte([const Mov(1, 1, '2026-01-10', 'aplicacao', 123450)])) {
      expect(parseCents(t), isNotNull);
    }
    expect(atalhosDeAporte([const Mov(1, 1, '2026-01-10', 'aplicacao', 123450)]).first, ('Último: R\$ 1.234,50', '1.234,50'));
  });

  testWidgets('no campo: digita, sai e o ponto dos centavos vira vírgula', (t) async {
    final c = TextEditingController();
    addTearDown(c.dispose);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: Column(children: [MoneyField(controller: c, label: 'Valor'), QuickValues(controller: c, options: const [('R\$ 300', '300')])])),
    ));
    await t.enterText(find.byType(TextField), '1234567');
    expect(c.text, '1.234.567');
    await t.enterText(find.byType(TextField), '');
    for (final x in ['1', '12', '12.', '12.5']) {
      t.testTextInput.updateEditingValue(v(x));
      await t.pump();
    }
    expect(c.text, '12.5');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    expect(c.text, '12,5');
    await t.tap(find.text('R\$ 300'));
    await t.pump();
    expect((c.text, parseCents(c.text)), ('300', 30000));
  });
}
