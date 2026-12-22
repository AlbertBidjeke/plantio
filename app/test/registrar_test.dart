// Botão Registrar, lista de títulos no aporte, cadastro curto, sair sem salvar, desfazer o aporte e a frase do imposto.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/calc.dart' show fraseFaixaIr;
import 'package:plantio/comprovante.dart';
import 'package:plantio/model.dart';
import 'package:plantio/screens/aporte.dart';
import 'package:plantio/screens/registrar.dart';
import 'package:plantio/screens/resgate.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/theme.dart';

const hoje = '2026-12-22';

Future<int> cdb(AppState s, String nome, String data, {String vence = '2030-01-10', String? saque}) async {
  late int id;
  expect(
      await s.run(() async => id = await s.store.createTitulo(
          {'nome': nome, 'produto': 'cdb', 'indexador': 'pre', 'taxa': 12, 'vencimento': vence, 'instituicao': nome, 'saque': saque}, date: data, cents: 1000_00)),
      null);
  return id;
}

Future<AppState> abre(Future<void> Function(AppState s) monta) async {
  final s = AppState(storage: MemoryStorage(), today: () => hoje);
  await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
  await s.create('Helena');
  await monta(s);
  return s;
}

/// Uma tela com o botão, como a do app, para poder fechar e voltar.
Future<void> tela(WidgetTester t, AppState s, {double largura = 400, double letra = 1, double altura = 3000, Widget? pagina}) async {
  t.view.physicalSize = Size(largura, altura);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    key: UniqueKey(),
    theme: buildTheme(),
    builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: x!),
    home: Builder(
      builder: (c) => Scaffold(
        body: const Text('inicio'),
        floatingActionButton: TextButton(
          onPressed: () => pagina == null ? openRegistrar(c, s) : Navigator.push(c, MaterialPageRoute(builder: (_) => pagina)),
          child: const Text('Registrar'),
        ),
      ),
    ),
  ));
  await toca(t, 'Registrar');
}

Future<void> toca(WidgetTester t, String x) async {
  FocusManager.instance.primaryFocus?.unfocus(); // com o teclado aberto, a lista volta sozinha para o campo
  await t.pumpAndSettle();
  if (find.text(x).evaluate().isEmpty) await t.scrollUntilVisible(find.text(x), 200, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(find.text(x).last);
  await t.pump();
  await t.tap(find.text(x).last);
  await t.pumpAndSettle();
}

Finder campo(String rotulo) => find.widgetWithText(TextField, rotulo);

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

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('Registrar: resgate pela lista, volta ao começo; aporte abre no último título (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre((s) async {
            await cdb(s, 'Preso', '2025-01-10', saque: 'vencimento');
            await cdb(s, 'Livre', '2025-01-10', saque: 'sempre');
            await cdb(s, 'Vencido', '2025-01-10', vence: '2026-12-10');
          })))!;
      await tela(t, s, largura: largura, letra: letra, altura: 700);
      expect(t.takeException(), isNull);
      await toca(t, 'Resgatei');
      double y(String x) => t.getTopLeft(find.text(x)).dy;
      expect(y('Vencido') < y('Livre') && y('Livre') < y('Preso'), isTrue);
      expect(find.text('Venceu em 10/12/2026'), findsOneWidget);
      await toca(t, 'Livre');
      expect(find.byType(ResgatePage), findsOneWidget);
      await t.enterText(find.byType(TextField), '300');
      await toca(t, 'Salvar resgate');
      await toca(t, 'Agora não');
      expect(find.text('inicio'), findsOneWidget); // não volta para a lista
      expect(s.data!.movs.where((m) => m.tipo == 'resgate').length, 1);
      await toca(t, 'Registrar');
      await toca(t, 'Apliquei');
      expect(find.byType(AportePage), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('sem títulos, vai direto ao aporte; com um só, direto ao resgate dele', (t) async {
    final s = (await t.runAsync(() => abre((_) async {})))!;
    await tela(t, s);
    expect(find.byType(AportePage), findsOneWidget);
    await t.runAsync(() => cdb(s, 'Único', '2025-01-10'));
    await tela(t, s);
    await toca(t, 'Resgatei');
    expect(find.byType(ResgatePage), findsOneWidget);
  });

  testWidgets('o último título usado vem primeiro e escolhido; os outros, em "Ver meus outros"', (t) async {
    late int alvo;
    final s = (await t.runAsync(() => abre((s) async {
          await cdb(s, 'A', '2025-01-10');
          await cdb(s, 'B', '2025-03-10');
          await cdb(s, 'C', '2025-02-10');
          await cdb(s, 'Venceu', '2025-01-10', vence: '2026-12-10');
          await cdb(s, 'D', '2025-01-05');
          alvo = await cdb(s, 'E', '2025-01-02');
          await s.run(() => s.store.addMov(alvo, type: 'aplicacao', date: '2026-12-01', cents: 100_00));
        })))!;
    List<String> nomes() => [for (final r in t.widgetList<RadioListTile<int?>>(find.byType(RadioListTile<int?>))) (r.title! as Text).data!];
    await tela(t, s, pagina: AportePage(s));
    expect(nomes(), ['E', 'B', 'C', 'Um título novo']);
    expect(find.textContaining('Último aporte que você fez'), findsOneWidget);
    await toca(t, 'Ver meus outros 3 títulos');
    expect(nomes(), ['E', 'B', 'C', 'A', 'D', 'Venceu', 'Um título novo']);
    // salvar vai para o título à vista, a mensagem diz qual, e dá para desfazer
    await t.enterText(campo('Quanto você aplicou?'), '1.000');
    await toca(t, 'Salvar aporte');
    expect(s.data!.movs.last.tituloId, alvo);
    expect(find.textContaining('Aporte salvo em E'), findsOneWidget);
    final n = s.data!.movs.length;
    await toca(t, 'Desfazer');
    expect(s.data!.movs.length, n - 1);
    // aberto por um título, é ele que vem primeiro
    await tela(t, s, pagina: AportePage(s, tituloId: s.data!.titulos.firstWhere((x) => x.nome == 'D').id));
    expect(nomes().first, 'D');
  });

  test('onde a pessoa costuma aplicar cada valor', () {
    int? onde(List<(int, String, int)> l, int cents, {Set<int> entre = const {1, 2, 3}, String tipo = 'aplicacao'}) =>
        tituloDoValor([for (final (i, (t, d, c)) in l.indexed) Mov(i + 1, t, d, tipo, c)], cents, entre);
    const fim = (3, '2026-12-01', 999);
    expect(onde([], 300), null);
    expect(onde([(1, '2026-01-10', 300), fim], 300), null); // uma vez só não é costume
    expect(onde([(1, '2026-01-10', 300), (1, '2026-02-10', 300), fim], 300), 1);
    expect(onde([(1, '2026-01-10', 300), (1, '2026-02-10', 300), fim], 300, tipo: 'resgate'), null);
    expect(onde([(1, '2026-01-10', 300), (1, '2026-02-10', 300), fim], 301), null);
    expect(onde([(1, '2026-01-10', 300), (1, '2026-02-10', 300), fim], 300, entre: {2, 3}), null); // vencido ou de outro banco
    expect(onde([(1, '2026-01-10', 300), (2, '2026-02-10', 300), (1, '2026-03-10', 300), (2, '2026-04-10', 300), fim], 300), 2); // empate: o mais recente
    expect(onde([(1, '2026-01-10', 300), (1, '2026-02-10', 300), (2, '2026-04-10', 300)], 300), null); // valor do último: fica o título dele
    // mudou de costume: só as seis últimas vezes contam
    expect(onde([for (var i = 10; i < 30; i++) (1, '2024-01-$i', 300), for (var i = 1; i < 5; i++) (2, '2026-0$i-10', 300), fim], 300), 2);
    expect(onde([(1, '2026-01-10', 0), (1, '2026-02-10', 0), fim], 0), null);
  });

  testWidgets('o valor aponta o título de costume, sem passar por cima da escolha da pessoa', (t) async {
    late int a, f;
    final s = (await t.runAsync(() => abre((s) async {
          a = await cdb(s, 'A', '2025-01-10');
          for (final (n, d) in [('B', '2025-05-10'), ('C', '2025-06-10'), ('D', '2025-07-10'), ('E', '2025-08-10')]) {
            await cdb(s, n, d);
          }
          f = await cdb(s, 'F', '2026-12-05');
          for (final d in ['2025-02-10', '2025-03-10']) {
            await s.run(() => s.store.addMov(a, type: 'aplicacao', date: d, cents: 300_00));
          }
        })))!;
    List<String> nomes() => [for (final r in t.widgetList<RadioListTile<int?>>(find.byType(RadioListTile<int?>))) (r.title! as Text).data!];
    int? escolhido() => t.widget<RadioGroup<int?>>(find.byType(RadioGroup<int?>)).groupValue;
    final valor = campo('Quanto você aplicou?');
    final costume = find.textContaining('Onde você costuma aplicar este valor');
    await tela(t, s, pagina: AportePage(s));
    expect((escolhido(), costume.evaluate().length), (f, 0));
    await toca(t, 'R\$ 300');
    expect(escolhido(), a);
    expect(nomes(), ['F', 'E', 'A', 'Um título novo']); // à vista, mesmo sendo antigo
    expect(costume, findsOneWidget);
    await t.enterText(valor, '301'); // outro valor: volta ao de sempre
    await t.pumpAndSettle();
    expect((escolhido(), costume.evaluate().length), (f, 0));
    await t.enterText(valor, '300');
    await t.pumpAndSettle();
    await toca(t, 'Salvar aporte');
    expect(s.data!.movs.last.tituloId, a);
    expect(find.textContaining('Aporte salvo em A'), findsOneWidget);
    await toca(t, 'Desfazer');

    await tela(t, s, pagina: AportePage(s)); // quem escolheu manda
    await toca(t, 'E');
    final e = escolhido();
    await toca(t, 'R\$ 300');
    expect(escolhido(), e);
    await toca(t, 'Um título novo');
    await toca(t, 'R\$ 500');
    await toca(t, 'R\$ 300');
    expect(escolhido(), null);

    final b = s.data!.titulos.firstWhere((x) => x.nome == 'B').id; // aberto por um título: é nele
    await tela(t, s, pagina: AportePage(s, tituloId: b));
    await toca(t, 'R\$ 300');
    expect((escolhido(), costume.evaluate().length), (b, 0));
  });

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('aporte igual no mesmo dia: pergunta antes de salvar (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre((s) async {
            await cdb(s, 'Verde', '2025-01-10');
            await cdb(s, 'Azul', hoje); // R$ 1.000 hoje
          })))!;
      final n = s.data!.movs.length;
      Future<void> tenta(String valor, {String? titulo}) async {
        await tela(t, s, largura: largura, letra: letra, pagina: AportePage(s));
        await t.enterText(campo('Quanto você aplicou?'), valor);
        await t.pumpAndSettle();
        if (titulo != null) await toca(t, titulo);
        await toca(t, 'Salvar aporte');
        expect(t.takeException(), isNull);
      }

      final pergunta = find.text('Será o mesmo aporte?');
      await tenta('1.000');
      expect(pergunta, findsOneWidget);
      expect(find.textContaining('em Azul no dia 22/12/2026'), findsOneWidget);
      await t.tapAt(const Offset(5, 5)); // fechou sem responder: continua na tela, nada salvo
      await t.pumpAndSettle();
      expect((s.data!.movs.length, find.byType(AportePage).evaluate().length), (n, 1));
      await toca(t, 'Salvar aporte');
      await toca(t, 'É o mesmo');
      expect((s.data!.movs.length, find.text('inicio').evaluate().length), (n, 1));
      expect(find.textContaining('já estava salvo'), findsOneWidget);

      await tenta('1.000');
      await toca(t, 'Fiz outro, salvar');
      expect(s.data!.movs.length, n + 1);
      await tenta('1.000');
      expect(find.textContaining('2 aportes de'), findsOneWidget);
      await toca(t, 'É o mesmo');
      expect(s.data!.movs.length, n + 1);

      await tenta('900'); // outro valor
      expect((pergunta.evaluate().length, s.data!.movs.length), (0, n + 2));
      await tenta('1.000', titulo: 'Verde'); // outro título
      expect((pergunta.evaluate().length, s.data!.movs.length), (0, n + 3));
    });
  }

  testWidgets('o mesmo título novo cadastrado duas vezes no dia também pergunta', (t) async {
    final s = (await t.runAsync(() => abre((_) async {})))!;
    Future<void> novo() async {
      await tela(t, s, pagina: AportePage(s));
      if (s.data!.titulos.isNotEmpty) await toca(t, 'Um título novo');
      await toca(t, 'Tesouro Reserva');
      await t.enterText(campo('Quanto você aplicou?'), '500');
      await toca(t, 'Salvar aporte');
    }

    await novo();
    expect(s.data!.titulos.length, 1);
    await novo();
    expect(find.text('Será o mesmo aporte?'), findsOneWidget);
    await toca(t, 'É o mesmo');
    expect((s.data!.titulos.length, s.data!.movs.length), (1, 1));
  });

  testWidgets('título novo: só o essencial, taxa vazia, detalhes no resumo; desfazer apaga o título', (t) async {
    final s = (await t.runAsync(() => abre((_) async {})))!;
    await tela(t, s);
    expect(find.text('Quando ele paga os juros?'), findsNothing);
    expect(find.text('Para qual objetivo?'), findsNothing);
    expect(find.text('CDB · juros só no fim · resgate: não sei quando · para: renda mensal'), findsOneWidget);
    await t.enterText(campo('Quanto você aplicou?'), '1.000');
    await t.enterText(campo('Banco'), 'Banco Azul');
    await toca(t, 'Salvar aporte');
    expect(find.text('Preencha a taxa do título.'), findsOneWidget);
    await toca(t, 'Tesouro Reserva');
    expect(campo('Corretora (opcional)'), findsNothing);
    await toca(t, 'Mais detalhes');
    expect(campo('Corretora (opcional)'), findsOneWidget);
    expect(find.text('Para qual objetivo?'), findsOneWidget);
    await toca(t, 'Salvar aporte');
    expect(s.data!.titulos.length, 1);
    await toca(t, 'Desfazer');
    expect(s.data!.titulos, isEmpty);
    expect(s.data!.movs, isEmpty);
  });

  testWidgets('título novo de cada tipo: com o valor digitado, a tela abre e mostra a renda', (t) async {
    final s = (await t.runAsync(() => abre((_) async {})))!;
    for (final tipo in ['Tesouro Selic', 'Tesouro Reserva', 'Tesouro IPCA+', 'Tesouro Prefixado', 'CDB', 'LCI / LCA']) {
      await tela(t, s);
      await t.enterText(campo('Quanto você aplicou?'), '1.000');
      await toca(t, tipo);
      expect(t.takeException(), isNull, reason: tipo);
      final selic = tipo == 'Tesouro Selic' || tipo == 'Tesouro Reserva';
      if (!selic) {
        final rotulo = switch (tipo) { 'Tesouro IPCA+' => 'IPCA + quantos % ao ano?', 'Tesouro Prefixado' => 'Taxa fixa (% ao ano)', _ => 'Quantos % do CDI?' };
        await t.enterText(campo(rotulo), tipo == 'Tesouro IPCA+' ? '6' : (tipo == 'Tesouro Prefixado' ? '13' : '100'));
        await t.pumpAndSettle();
      }
      expect(find.text('Com este aporte, sua renda por mês sobe para'), findsOneWidget, reason: tipo);
      expect(t.takeException(), isNull, reason: tipo);
    }
  });

  testWidgets('sair sem salvar: pergunta só se algo foi preenchido', (t) async {
    final s = (await t.runAsync(() => abre((s) => cdb(s, 'A', '2025-01-10'))))!;
    final id = s.data!.titulos.single.id;
    for (final (pagina, rotulo) in [(AportePage(s), 'Quanto você aplicou?'), (ResgatePage(s, s.data!.titulo(id)!), 'Quanto caiu na conta?')]) {
      await tela(t, s, pagina: pagina);
      await t.binding.handlePopRoute(); // o botão voltar do celular
      await t.pumpAndSettle();
      expect(find.text('inicio'), findsOneWidget);
      await toca(t, 'Registrar');
      await t.enterText(campo(rotulo), '500');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Sair sem salvar?'), findsOneWidget);
      await toca(t, 'Continuar aqui');
      expect(find.text('500'), findsOneWidget);
      await t.tap(find.byType(BackButton).hitTestable().first, warnIfMissed: false);
      await t.pumpAndSettle();
      await toca(t, 'Sair');
      expect(find.text('inicio'), findsOneWidget);
    }
    expect(s.data!.movs.length, 1);
  });

  testWidgets('desfazer um aporte lido do comprovante desfaz também o que foi aprendido', (t) async {
    final s = (await t.runAsync(() => abre((s) => cdb(s, 'A', '2025-01-10'))))!;
    final lido = lerComprovante('CDB\nMontante plantado: R\$ 700,00\nTotal com bônus: R\$ 9.999,00\n12% ao ano\nVencimento 10/01/2030\nEmissor Banco Lua\nData 21/12/2026', hoje: hoje);
    await tela(t, s, pagina: AportePage(s, lido: lido));
    await toca(t, 'A');
    await t.enterText(campo('Quanto você aplicou?'), '700,00');
    await toca(t, 'Salvar aporte');
    expect(s.store.aprendido.vazio, isFalse);
    expect(find.textContaining('Aprendi onde fica o valor'), findsOneWidget);
    await toca(t, 'Desfazer');
    expect((s.data!.movs.length, s.store.aprendido.vazio), (1, true));
  });

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('lembrete do mês: o último aporte pronto, salvo com um toque (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre((s) async {
            await cdb(s, 'Reserva da casa', '2025-01-10');
            final id = await cdb(s, 'Outro', '2025-02-10');
            await s.run(() => s.store.addMov(id, type: 'aplicacao', date: '2026-11-05', cents: 1800_50));
          })))!;
      await tela(t, s, largura: largura, letra: letra, altura: 750, pagina: AportePage(s, lembrete: true));
      expect(find.text('Seu aporte de dezembro'), findsOneWidget);
      expect(find.textContaining('1.800,50 em Outro'), findsOneWidget);
      expect(t.takeException(), isNull);
      // sair sem mexer em nada não pergunta nem grava
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('inicio'), findsOneWidget);
      expect(s.data!.movs.length, 3);
      await toca(t, 'Registrar');
      await toca(t, 'Foi isso, salvar');
      final m = s.data!.movs.last;
      expect((m.cents, m.data, s.data!.titulo(m.tituloId)!.nome), (1800_50, hoje, 'Outro'));
      expect(find.textContaining('Aporte salvo em Outro'), findsOneWidget);
      // já aplicou neste mês: não oferece de novo
      await tela(t, s, largura: largura, letra: letra, pagina: AportePage(s, lembrete: true));
      expect(find.text('Foi isso, salvar'), findsNothing);
      expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('lembrete sem aporte anterior abre a tela normal', (t) async {
    final s = (await t.runAsync(() => abre((_) async {})))!;
    await tela(t, s, pagina: AportePage(s, lembrete: true));
    expect(find.text('Foi isso, salvar'), findsNothing);
    expect(find.text('Que tipo de título?'), findsOneWidget);
  });

  test('frase do imposto: nunca fala em cair de 15%', () {
    expect(fraseFaixaIr(['2020-01-01'], hoje), contains('já está na menor faixa'));
    expect(fraseFaixaIr(['2026-12-01'], hoje), startsWith('O imposto cai de 22,5% para 20% em 160 dias.'));
    expect(fraseFaixaIr(['2025-01-10'], hoje), startsWith('O imposto cai de 17,5% para 15% em '));
    final varios = fraseFaixaIr(['2020-01-01', '2026-07-01', '2026-12-01'], hoje);
    expect(varios, startsWith('Uma parte do que você aplicou passa a pagar menos imposto em 7 dias: 20% em vez de 22,5%.'));
    expect(varios, isNot(contains('de 15% para')));
  });
}
