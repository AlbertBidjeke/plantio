import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/dates.dart';
import 'package:plantio/dicas.dart';
import 'package:plantio/screens/dicas_page.dart';
import 'package:plantio/theme.dart';

Future<void> abre(WidgetTester t, {double largura = 360, double letra = 1}) async {
  t.view.physicalSize = Size(largura, 780);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: w!),
    home: const Scaffold(body: DicasPage(hoje: '2026-12-22')),
  ));
  await t.pump();
}

void main() {
  test('conteúdo: títulos únicos, frases curtas, sem telefones nem pedidos para ligar', () {
    final todas = [...golpes, ...investir];
    expect({for (final d in todas) d.titulo}.length, todas.length);
    expect(golpes.first.titulo, contains('juros altos'));
    for (final d in todas) {
      expect(d.resumo.length, lessThan(110), reason: d.titulo);
      expect(d.pontos.length, inInclusiveRange(3, 4), reason: d.titulo);
    }
    final tudo = [for (final d in todas) ...[d.resumo, ...d.pontos]];
    for (final x in tudo) {
      expect(RegExp(r'0800|\b145\b|\b190\b|\blig(ue|ar)\b|telefone', caseSensitive: false).hasMatch(x), isFalse, reason: x);
    }
  });

  test('dica do dia: muda todo dia, alterna os assuntos e passa por todas', () {
    final vistas = <String>{};
    var d = '2026-12-22';
    Dica? ontem;
    for (var i = 0; i < 2 * (golpes.length > investir.length ? golpes.length : investir.length); i++) {
      final x = dicaDoDia(d);
      if (ontem != null) expect(golpes.contains(x), !golpes.contains(ontem));
      vistas.add(x.titulo);
      ontem = x;
      d = addDays(d, 1);
    }
    expect(vistas.length, golpes.length + investir.length);
  });

  for (final (largura, letra) in [(360.0, 1.0), (320.0, 1.6)]) {
    testWidgets('abre, expande e troca de assunto (tela $largura, letra $letra)', (t) async {
      await abre(t, largura: largura, letra: letra);
      final lista = find.byType(Scrollable).first;
      await t.scrollUntilVisible(find.byKey(ValueKey(golpes.first.titulo)), 200, scrollable: lista);
      await t.ensureVisible(find.byKey(ValueKey(golpes.first.titulo)));
      await t.pumpAndSettle();
      expect(find.text(golpes.first.pontos.first), findsNothing);
      await t.tap(find.byKey(ValueKey(golpes.first.titulo)));
      await t.pumpAndSettle();
      expect(find.text(golpes.first.pontos.first), findsOneWidget);
      await t.scrollUntilVisible(find.text('Investir melhor'), -200, scrollable: lista);
      await t.ensureVisible(find.text('Investir melhor'));
      await t.pumpAndSettle();
      await t.tap(find.text('Investir melhor'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byKey(ValueKey(investir.first.titulo)), 200, scrollable: lista);
      expect(t.takeException(), isNull);
    });
  }
}
