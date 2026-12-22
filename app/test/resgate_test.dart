// Resgate: a conta do bruto ao líquido e de volta, "resgatei tudo", a tela, Desfazer, Replantar e "Preciso de dinheiro".

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/comprovante.dart';
import 'package:plantio/format.dart';
import 'package:plantio/imposto.dart';
import 'package:plantio/model.dart';
import 'package:plantio/screens/aporte.dart';
import 'package:plantio/screens/carteira_page.dart';
import 'package:plantio/screens/titulo_page.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/theme.dart';

const hoje = '2026-12-22';

Future<AppState> abre(Future<void> Function(AppState s) monta) async {
  final s = AppState(storage: MemoryStorage(), today: () => hoje);
  await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
  await s.create('Helena');
  expect(await s.run(() => monta(s)), null);
  return s;
}

Future<int> titulo(AppState s, String nome, String data, int reais, {String produto = 'cdb', double taxa = 12, String? venc = '2030-01-10', int? meta, String? saque}) => s.store.createTitulo(
      {'nome': nome, 'produto': produto, 'indexador': produto == 'tesouro_selic' ? 'selic' : 'pre', 'taxa': produto == 'tesouro_selic' ? 0 : taxa, 'instituicao': 'Banco Azul', 'vencimento': venc, 'meta_id': meta, 'saque': saque},
      date: data,
      cents: reais * 100,
    );

String campo(double v) => money(v, always: true).replaceAll(RegExp(r'[^\d.,]'), '');

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    // a letra padrão dos testes é bem mais larga que a do celular: com a do Android, a tela é medida como ela é
    for (final familia in ['Roboto', 'serif']) {
      final f = FontLoader(familia);
      for (final x in ['Regular', 'Bold']) {
        f.addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$x.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await f.load();
    }
  });

  test('a conta bate com a do título inteiro, com o que fica depois de salvar e com o caminho inverso', () async {
    late int id;
    final s = await abre((s) async {
      id = await titulo(s, 'CDB', '2024-01-10', 10000);
      await s.store.addMov(id, type: 'aplicacao', date: '2026-12-10', cents: 5000_00); // ainda paga IOF
    });
    final k = s.carteira!.calcs[id]!, x = k.at(hoje);
    final tudo = k.contaResgate(hoje, x.gross);
    expect(tudo.imposto, closeTo(x.tax, 0.001));
    expect(tudo.custo, closeTo(x.invested, 0.001));
    for (final liquido in [100.0, 9000.0, x.net - 50]) {
      final c = k.paraReceber(hoje, liquido);
      expect(c.liquido, closeTo(liquido, 0.001));
      expect(k.contaResgate(hoje, c.bruto).imposto, closeTo(c.imposto, 0.001));
    }
    final c = k.paraReceber(hoje, 9000);
    await s.run(() => s.store.addMov(id, type: 'resgate', date: hoje, cents: (c.bruto * 100).round()));
    expect(s.carteira!.calcs[id]!.at(hoje).gross, closeTo(c.sobra, 0.01));
    // acima do saldo: diz quanto passou
    expect(k.contaResgate(hoje, x.gross + 100).alem, closeTo(100, 0.001));
    // sem nada aplicado na data, não inventa
    expect(k.contaResgate('2020-01-01', 100).vale, 0);
  });

  test('"tudo" zera o título mesmo se o banco pagou outro valor, e o imposto de renda usa o valor do banco', () async {
    late int id;
    final s = await abre((s) async => id = await titulo(s, 'CDB', '2024-01-10', 10000));
    final vale = s.carteira!.calcs[id]!.at(hoje).gross;
    for (final dif in [-7.0, 7.0]) {
      final cents = ((vale + dif) * 100).round();
      await s.run(() => s.store.addMov(id, type: 'resgate', date: hoje, cents: cents, tudo: true));
      expect(s.carteira!.abertos, isEmpty);
      final (saques, alem) = s.carteira!.calcs[id]!.saquesDoAno(2026);
      expect((alem, saques.length), (0, 1));
      expect(saques.single.liquido, closeTo((cents / 100 - 10000) * 0.85, 0.01));
      expect(resumoIr(s.carteira!, 2026).secoes.any((x) => x.titulo == 'Para conferir'), isFalse);
      // a marca passa pela cópia e sai se a pessoa corrigir para um resgate parcial
      final m = s.data!.movs.last;
      expect(m.tudo, isTrue);
      await s.store.replaceAll(s.store.exportJson());
      await s.run(() async {});
      expect(s.data!.movs.last.tudo, isTrue);
      final novo = s.data!.movs.last.id;
      await s.run(() => s.store.editMov(novo, type: 'resgate', date: hoje, cents: 1000_00));
      expect(s.data!.movs.last.tudo, isFalse);
      expect(s.carteira!.abertos.length, 1);
      await s.run(() => s.store.deleteMov(novo));
    }
  });

  test('conferir o saldo e resgatar no mesmo dia: o resgate sai do saldo conferido', () async {
    late int id;
    final s = await abre((s) async {
      id = await titulo(s, 'CDB', '2025-01-10', 10000);
      await s.store.addMov(id, type: 'saldo', date: hoje, cents: 12000_00);
      await s.store.addMov(id, type: 'resgate', date: hoje, cents: 2000_00);
    });
    expect(s.carteira!.calcs[id]!.at(hoje).gross, closeTo(10000, 0.01));
  });

  test('onde tirar: vencido primeiro, depois menos imposto; junta quando nenhum basta', () async {
    final s = await abre((s) async {
      await titulo(s, 'CDB novo', '2026-12-10', 20000);
      await titulo(s, 'CDB velho', '2023-01-10', 5000);
      await titulo(s, 'LCI', '2025-01-10', 5000, produto: 'lci_lca', taxa: 10);
      await titulo(s, 'CDB vencido', '2024-01-10', 3000, venc: '2026-06-01');
    });
    final c = s.carteira!;
    final o = c.ondeTirar(2000);
    expect(o.first.t.nome, 'CDB vencido');
    expect(o[1].t.nome, 'LCI');
    expect(o.length, 4);
    for (final x in o) {
      expect(x.conta.liquido, closeTo(2000, 0.01));
    }
    expect(o.firstWhere((x) => x.t.nome == 'CDB novo').diasIof, 18);
    expect(o.first.rendaPerdida, 0);
    expect(c.juntar(2000).single.t.nome, 'CDB vencido');
    // 28 mil: ninguém tem sozinho
    expect(c.ondeTirar(28000), isEmpty);
    final j = c.juntar(28000);
    expect(j.fold(0.0, (a, x) => a + x.conta.liquido), closeTo(28000, 0.02));
    expect((j.first.t.nome, j[1].t.nome), ('CDB vencido', 'LCI'));
    expect(j.first.conta.tudo, isTrue);
    expect([...c.ondeTirar(1e6), ...c.juntar(1e6), ...c.ondeTirar(0)], isEmpty);
    // o total exato fecha sem deixar centavos
    expect(c.juntar(c.total().net).length, 4);
  });

  Future<void> monta(WidgetTester t, Widget home, {double largura = 400, double letra = 1}) async {
    t.view.physicalSize = Size(largura, 4200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      key: UniqueKey(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildTheme(),
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: w!),
      home: home,
    ));
    await t.pump();
  }

  String texto(WidgetTester t) => t.widget<TextField>(find.byType(TextField).first).controller!.text;
  Future<void> toca(WidgetTester t, String x) async {
    await t.tap(find.text(x).last);
    await t.pumpAndSettle();
  }

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('tela: pelo que caiu na conta, vê o imposto, salva, desfaz e replanta (tela $largura, letra $letra)', (t) async {
      late int id;
      final s = (await t.runAsync(() => abre((s) async => id = await titulo(s, 'CDB', '2024-01-10', 10000))))!;
      final k = s.carteira!.calcs[id]!;
      await monta(t, TituloPage(s, id), largura: largura, letra: letra);
      await toca(t, 'Resgatar');
      await t.enterText(find.byType(TextField), '1.000');
      await t.pumpAndSettle();
      final c = k.paraReceber(hoje, 1000);
      expect(find.text(money(c.bruto)), findsOneWidget);
      expect(find.text(money(c.sobra)), findsOneWidget);
      await toca(t, 'Salvar resgate');
      expect(find.text('Resgate registrado'), findsOneWidget);
      expect(find.text(money(1000)), findsOneWidget);
      expect(s.data!.movs.last.cents, (c.bruto * 100).round());
      await toca(t, 'Desfazer o resgate');
      expect(s.data!.movs.length, 1);
      expect(find.text('Resgatar'), findsOneWidget);
      // de novo, agora replantando
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      await toca(t, 'Resgatar');
      await toca(t, 'Resgatei tudo');
      expect(texto(t), campo(k.at(hoje).net));
      await toca(t, 'Salvar resgate');
      expect(find.textContaining('Título encerrado'), findsOneWidget);
      expect(s.carteira!.abertos, isEmpty);
      await toca(t, 'Replantar');
      expect(find.byType(AportePage), findsOneWidget);
      expect(find.textContaining('saiu de CDB'), findsOneWidget);
      expect(parseCents(texto(t)), (k.at(hoje).net * 100).round());
      expect(t.takeException(), isNull);
    });

    testWidgets('Preciso de dinheiro: compara, junta e avisa quando não dá (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre((s) async {
            final meta = await s.store.saveMeta(name: 'Viagem', targetCents: 30000_00);
            await titulo(s, 'CDB', '2026-12-10', 10000, meta: meta);
            await titulo(s, 'LCI', '2025-01-10', 5000, produto: 'lci_lca', taxa: 10);
          })))!;
      await monta(t, Scaffold(body: CarteiraPage(s)), largura: largura, letra: letra);
      await toca(t, 'Preciso de dinheiro');
      await toca(t, 'R\$ 1.000');
      expect(find.text('Do menor imposto para o maior.'), findsOneWidget);
      expect(find.text('Nenhum'), findsOneWidget);
      expect(find.text('Está guardado para: Viagem.'), findsOneWidget);
      expect(find.textContaining('Ainda paga IOF, que acaba em 18 dias'), findsOneWidget);
      expect(find.text('Quando dá para resgatar?'), findsNWidgets(2));
      await t.enterText(find.byType(TextField), '12.000');
      await t.pumpAndSettle();
      expect(find.text('Juntando 2 títulos'), findsOneWidget);
      await t.enterText(find.byType(TextField), '90.000');
      await t.pumpAndSettle();
      expect(find.text('É mais do que você tem'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  test('livre, preso ou não se sabe: por título, por dia', () {
    Titulo t(String produto, String? saque, {String? venc = '2030-01-10'}) => Titulo(id: 1, nome: 'T', produto: produto, indexador: 'cdi', vencimento: venc, saque: saque);
    expect(t('cdb', null).livre(hoje), isNull);
    expect(t('cdb', null, venc: hoje).livre(hoje), isTrue); // vence hoje
    expect(t('tesouro_ipca', null).livre(hoje), isTrue);
    expect(t('cdb', saqueSempre).livre(hoje), isTrue);
    expect((t('lci_lca', saqueNoVencimento).livre(hoje), t('lci_lca', saqueNoVencimento).livreEm), (false, '2030-01-10'));
    expect((t('cdb', '2027-03-01').livre(hoje), t('cdb', '2027-03-01').livre('2027-03-01'), t('cdb', '2027-03-01').livreEm), (false, true, '2027-03-01'));
    expect(t('cdb', '2035-01-01').livreEm, '2030-01-10');
  });

  test('os livres vêm antes mesmo com mais imposto; o preso não entra na conta nem na soma', () async {
    final s = await abre((s) async {
      await titulo(s, 'LCI presa', '2025-01-10', 9000, produto: 'lci_lca', taxa: 10, saque: 'vencimento');
      await titulo(s, 'LCI dúvida', '2025-01-10', 5000, produto: 'lci_lca', taxa: 10);
      await titulo(s, 'CDB livre', '2026-12-10', 5000, saque: 'sempre');
    });
    final c = s.carteira!;
    expect([for (final o in c.ondeTirar(1000)) o.t.nome], ['CDB livre', 'LCI dúvida']);
    expect([for (final t in c.presos) t.nome], ['LCI presa']);
    final (livre, duvida) = c.livreHoje();
    expect(livre + duvida, closeTo(c.total().net - c.snapOf(c.presos.single).net, 0.001));
    expect([for (final o in c.juntar(8000)) o.t.nome], ['CDB livre', 'LCI dúvida']);
    expect([...c.ondeTirar(15000), ...c.juntar(15000)], isEmpty); // teria, se não fosse o preso
    // gravação: passa pela cópia, sai ao trocar o tipo, e um valor estragado vira "não se sabe"
    final id = c.presos.single.id;
    await s.store.replaceAll(s.store.exportJson());
    await s.run(() async {});
    expect([for (final t in s.data!.titulos) t.saque], ['vencimento', null, 'sempre']);
    expect(await s.run(() => s.store.marcaSaque(id, 'xx')), isNotNull);
    expect(await s.run(() => s.store.marcaSaque(s.data!.titulos.first.id, '2027-02-30')), isNotNull);
    await s.store.replaceAll(s.store.exportJson().replaceAll('"saque":"vencimento"', '"saque":"xx"'));
    await s.run(() async {});
    expect(s.data!.titulos.first.saque, isNull);
  });

  test('o comprovante diz quando dá para resgatar', () {
    String? saque(String t) => lerComprovante(t, hoje: hoje).saque;
    expect(saque('CDB Sofisa\nLiquidez diária'), 'sempre');
    expect(saque('CDB Sofisa\nLiquidez\nDiária\nVencimento 22/12/2028'), 'sempre');
    expect(saque('CDB\nResgate a qualquer momento'), 'sempre');
    expect(saque('LCI\nLiquidez: no vencimento'), 'vencimento');
    expect(saque('LCA\nResgate somente no vencimento'), 'vencimento');
    expect(saque('LCI\nLiquidez diária\nCarência até 22/06/2027\nVencimento 22/12/2028'), '2027-06-22');
    expect(saque('CDB\nLiquidez diária\nResgate no vencimento'), isNull); // as duas coisas
    expect(saque('CDB 110% do CDI\nVencimento 22/12/2028'), isNull);
    expect(saque('Tesouro Selic 2031\nLiquidez diária'), isNull); // o Tesouro não precisa
  });

  testWidgets('responder na hora muda o título de lugar; dá para desfazer e para marcar no cadastro', (t) async {
    late int id;
    final s = (await t.runAsync(() => abre((s) async {
          id = await titulo(s, 'CDB', '2025-01-10', 5000);
          await titulo(s, 'LCI', '2025-01-10', 5000, produto: 'lci_lca', taxa: 10, saque: '2027-06-22');
        })))!;
    await monta(t, Scaffold(body: CarteiraPage(s)));
    await toca(t, 'Preciso de dinheiro');
    expect(find.text('Falta confirmar no banco'), findsOneWidget);
    expect(find.text('Livre em 22/06/2027'), findsOneWidget);
    await toca(t, 'R\$ 1.000');
    expect(find.text('Falta confirmar'), findsOneWidget);
    await toca(t, 'Só no vencimento');
    expect(s.data!.titulo(id)!.saque, 'vencimento');
    expect(find.text('Livre em 10/01/2030'), findsOneWidget);
    expect(find.text('Uma parte ainda está presa'), findsOneWidget);
    await toca(t, 'Desfazer');
    expect(s.data!.titulo(id)!.saque, isNull);
    await toca(t, 'Qualquer dia');
    expect(find.text('Livres para resgatar hoje'), findsOneWidget);
    expect(find.text('Quando dá para resgatar?'), findsNothing);

    await monta(t, TituloPage(s, id));
    expect(find.text('Resgate a qualquer dia'), findsOneWidget);
    await t.tap(find.byTooltip('Editar título'));
    await t.pumpAndSettle();
    await toca(t, 'Depois de uma data');
    await toca(t, 'Salvar');
    expect(find.textContaining('Escolha a partir de quando'), findsOneWidget);
    await toca(t, 'Não sei');
    await toca(t, 'Salvar');
    expect(s.data!.titulo(id)!.saque, isNull);
    expect(find.text('Dizer quando dá para resgatar'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('acima do saldo: não salva calado; pode corrigir ou encerrar', (t) async {
    late int id;
    final s = (await t.runAsync(() => abre((s) async => id = await titulo(s, 'CDB', '2024-01-10', 1000))))!;
    await monta(t, TituloPage(s, id));
    await toca(t, 'Resgatar');
    await t.tap(find.text('Valor bruto').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '9.000');
    await t.pumpAndSettle();
    expect(find.text('É mais do que o título tem'), findsOneWidget);
    await toca(t, 'Salvar resgate');
    await toca(t, 'Corrigir');
    expect(s.data!.movs.length, 1);
    await toca(t, 'Salvar resgate');
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Resgatei tudo')));
    await t.pumpAndSettle();
    expect((s.data!.movs.last.cents, s.data!.movs.last.tudo), (9000_00, true));
    expect(s.carteira!.abertos, isEmpty);
  });

  testWidgets('"Resgatei tudo" segue a data; título vencido já abre pronto; corrigir abre com o valor bruto', (t) async {
    late int id, vencido;
    final s = (await t.runAsync(() => abre((s) async {
          id = await titulo(s, 'CDB', '2025-01-06', 1000);
          vencido = await titulo(s, 'CDB B', '2024-01-06', 1000, venc: '2026-06-01');
        })))!;
    await monta(t, TituloPage(s, id));
    await toca(t, 'Resgatar');
    await toca(t, 'Resgatei tudo');
    await toca(t, '22/12/2026');
    await toca(t, '1');
    await toca(t, 'OK');
    expect(texto(t), campo(s.carteira!.calcs[id]!.at('2026-12-01').net));
    expect(find.textContaining('Em 01/12/2026 o título valia'), findsOneWidget);
    await t.tap(find.text('Valor bruto').first);
    await t.pumpAndSettle();
    expect(texto(t), campo(s.carteira!.calcs[id]!.at('2026-12-01').gross));

    await monta(t, TituloPage(s, vencido));
    await toca(t, 'Resgatar');
    expect(find.text('01/06/2026'), findsOneWidget);
    await toca(t, 'Salvar resgate');
    await toca(t, 'Agora não');
    final m = s.data!.movs.where((m) => m.tituloId == vencido && m.tipo == 'resgate').single;
    expect((m.data, m.tudo), ('2026-06-01', true));
    await toca(t, 'Resgate de tudo');
    expect(find.text('Corrigir resgate'), findsOneWidget);
    expect(texto(t), campo(m.valor));
    expect(t.takeException(), isNull);
  });
}
