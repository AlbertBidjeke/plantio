// Aba Renda: uma pergunta por cartão, sem meta para quem não escolheu uma, e o valor de cada mês ao toque.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/format.dart';
import 'package:plantio/screens/metas_page.dart';
import 'package:plantio/screens/renda_page.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/theme.dart';

Future<AppState> abre(String objetivo, {bool titulo = true}) async {
  final s = AppState(storage: MemoryStorage(), today: () => '2026-12-22');
  await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
  await s.create('Helena');
  expect(await s.run(() => s.store.updateMe(objetivo: objetivo, targetCents: 500000)), null);
  if (titulo) {
    expect(
        await s.run(() => s.store.createTitulo({'nome': 'CDB', 'produto': 'cdb', 'indexador': 'pre', 'taxa': 12, 'instituicao': 'Banco Azul', 'vencimento': '2030-01-10'}, date: '2026-01-10', cents: 100000_00)),
        null);
  }
  return s;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    for (final familia in ['Roboto', 'serif']) {
      final f = FontLoader(familia);
      for (final x in ['Regular', 'Bold']) {
        f.addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$x.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await f.load();
    }
  });

  Future<void> monta(WidgetTester t, Widget w, {double largura = 400, double letra = 1}) async {
    t.view.physicalSize = Size(largura, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      key: UniqueKey(),
      theme: buildTheme(),
      builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: x!),
      home: Scaffold(body: w),
    ));
    await t.pump();
  }

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('com meta: responde uma pergunta por cartão e mostra o mês tocado (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre('renda')))!;
      final c = s.carteira!;
      await monta(t, RendaPage(s), largura: largura, letra: letra);
      expect(find.text(money0(c.rendaMensal())), findsOneWidget);
      expect(find.textContaining('não cai na sua conta'), findsOneWidget);
      expect(find.text('Gastar até ${money0(c.rendaReal())} por mês'), findsOneWidget);
      expect(find.text('Próximos juros na conta'), findsNothing);
      expect(find.textContaining('Meu plano:'), findsOneWidget);
      expect(find.text('Quando eu chego lá?'), findsOneWidget);
      expect(find.text('Dezembro de 2026, até hoje'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('2026-06')));
      await t.pump();
      final junho = c.monthlyEarnings().firstWhere((m) => m.month == '2026-06');
      expect(find.text('Junho de 2026'), findsOneWidget);
      expect(find.text(money0(junho.earned)), findsWidgets);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('quem só quer juntar para planos não vê uma meta que não escolheu, e pode escolher', (t) async {
    final s = (await t.runAsync(() => abre('metas')))!;
    await monta(t, MetasPage(s));
    expect(find.text('Meta de renda'), findsNothing);
    await monta(t, RendaPage(s));
    expect(find.textContaining('Meu plano:'), findsNothing);
    await t.tap(find.text('Fazer meu plano'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sei quanto quero por mês'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '3.000');
    await t.tap(find.text('Salvar meu plano'));
    await t.pumpAndSettle();
    expect((s.data!.pessoa.objetivo, s.data!.pessoa.rendaAlvoCents), ('ambos', 300000));
    await monta(t, MetasPage(s));
    expect(find.text('Meta de renda'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sem nenhum título, convida em vez de mostrar zeros', (t) async {
    final s = (await t.runAsync(() => abre('renda', titulo: false)))!;
    await monta(t, RendaPage(s));
    expect(find.textContaining('Registre o primeiro aporte'), findsOneWidget);
    expect(find.text('E se eu gastar o que rende?'), findsNothing);
    expect(find.text('Quanto rendeu em cada mês?'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
