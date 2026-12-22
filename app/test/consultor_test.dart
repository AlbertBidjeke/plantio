// Acompanhamento com consultor: datas do lembrete, o que entra no relatório (e o que nunca entra), o PDF e a tela.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/format.dart';
import 'package:plantio/model.dart';
import 'package:plantio/relatorio.dart';
import 'package:plantio/relatorio_pdf.dart';
import 'package:plantio/screens/consultor.dart';
import 'package:plantio/screens/inicio.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/store.dart';
import 'package:plantio/theme.dart';

AppData ler(Store s) => s.toAppData(selic: const [], ipca: const {});

String texto(Relatorio r) => [r.titulo, r.subtitulo, for (final s in r.secoes) ...[s.titulo, ?s.nota, ...s.colunas, for (final l in s.linhas) ...l], r.rodape].join('\n');

Future<AppState> carteira(String Function() hoje) async {
  final s = AppState(storage: MemoryStorage(), today: hoje);
  await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
  await s.create('Helena Souza');
  await s.run(() async {
    final viagem = await s.store.saveMeta(name: 'Viagem', targetCents: 30000_00, deadline: '2027-02');
    await s.store.saveAniversario(nome: 'Beatriz', dia: '03-14', presenteCents: 300_00);
    await s.store.createTitulo({'nome': 'CDB Azul', 'produto': 'cdb', 'indexador': 'cdi', 'taxa': 110, 'instituicao': 'Banco Azul', 'vencimento': '2027-01-20'}, date: '2025-01-10', cents: 260000_00);
    await s.store.createTitulo({'nome': 'Selic 2031', 'produto': 'tesouro_selic', 'indexador': 'selic', 'vencimento': '2031-03-01', 'meta_id': viagem}, date: '2026-12-01', cents: 1234_00);
  });
  return s;
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));
  tearDown(() => discreet.value = false);

  test('lembrete: conta do último relatório, cai no fim do mês curto e pode ser desligado', () {
    Consultor k(int cada, String desde, [String? ultimo, String? anterior]) => Consultor('Rui', cada: cada, desde: desde, ultimo: ultimo, anterior: anterior);
    expect(k(1, '2027-01-31').proximo, '2027-02-28');
    expect(k(3, '2026-12-22').proximo, '2027-03-22');
    expect(k(12, '2020-01-01', '2026-12-22').proximo, '2027-12-22');
    expect((k(0, '2020-01-01').proximo, k(0, '2020-01-01').naHora('2030-01-01')), (null, false));
    expect((k(3, '2026-12-22').naHora('2027-03-21'), k(3, '2026-12-22').naHora('2027-03-22')), (false, true));
    // refazer no mesmo dia mostra o mesmo período
    expect(k(3, '2026-01-01', '2026-12-22', '2026-09-20').inicioDoPeriodo('2026-12-22'), '2026-09-20');
    expect(k(3, '2026-01-01', '2026-09-20').inicioDoPeriodo('2026-12-22'), '2026-09-20');
    expect(k(3, '2026-12-22').inicioDoPeriodo('2026-12-22'), '2026-09-23');
  });

  test('guarda, marca, vai na cópia, e um consultor estragado sai sozinho', () async {
    var hoje = '2026-12-22';
    final s = Store(MemoryStorage(), today: () => hoje);
    await s.open();
    await s.create('Helena');
    expect(ler(s).consultor, isNull);
    await expectLater(s.marcaRelatorio(), throwsA(isA<StoreError>()));
    await expectLater(s.saveConsultor(nome: ' ', valores: true, metas: true, cada: 3), throwsA(isA<StoreError>()));
    await expectLater(s.saveConsultor(nome: 'Rui', valores: true, metas: true, cada: 5), throwsA(isA<StoreError>()));
    await expectLater(s.saveConsultor(nome: 'Rui', valores: true, metas: true, cada: 3, perguntas: 'x' * 601), throwsA(isA<StoreError>()));
    await s.saveConsultor(nome: ' Rui ', valores: false, metas: true, cada: 3, perguntas: 'Um?\nDois?');
    await s.marcaRelatorio();
    hoje = '2027-03-22';
    await s.marcaRelatorio();
    await s.marcaRelatorio(); // duas vezes no mesmo dia não perde o anterior
    await s.saveConsultor(nome: 'Rui Lima', valores: true, metas: false, cada: 6);
    void confere(Consultor k) => expect((k.nome, k.valores, k.metas, k.cada, k.desde, k.ultimo, k.anterior), ('Rui Lima', true, false, 6, '2026-12-22', '2027-03-22', '2026-12-22'));
    confere(ler(s).consultor!);

    final outro = Store(MemoryStorage(), today: () => hoje);
    await outro.replaceAll(s.exportJson());
    confere(ler(outro).consultor!);
    for (final ruim in [7, {'nome': 'Rui'}, {...(jsonDecode(s.exportJson()) as Map)['consultor'] as Map, 'cada': 99}, null]) {
      await outro.replaceAll(jsonEncode({...jsonDecode(s.exportJson()) as Map, 'consultor': ruim}));
      expect((ler(outro).consultor, ler(outro).pessoa.nome), (null, 'Helena'));
    }
    await s.deleteConsultor();
    expect(ler(s).consultor, isNull);
    await s.desfazer(s.versao);
    confere(ler(s).consultor!);
  });

  test('relatório com valores: carteira, atenção e perguntas; sem o sobrenome nem a meta de presente', () async {
    final s = await carteira(() => '2026-12-22');
    const k = Consultor('Rui', desde: '2026-12-22', perguntas: 'Renovo o CDB?\n\n  E a viagem? ');
    final r = montaRelatorio(s.carteira!, k), t = texto(r);
    expect(r.secoes.first.linhas, [['Renovo o CDB?'], ['E a viagem?']]);
    expect(t, contains('CDB Azul: vence em 20/01/2027.'));
    expect(t, contains('acima do limite do FGC'));
    expect(t, contains('Meta "Viagem": atrás do ritmo'));
    expect(t, contains(money0(s.carteira!.total().gross)));
    expect(t, contains('110% do CDI'));
    expect(t, isNot(anyOf(contains('Beatriz'), contains('Souza'))));
    final movs = r.secoes.last;
    expect((movs.titulo, movs.linhas.length, movs.linhas.single[1]), ('Movimentos desde 23/09/2026', 1, 'Selic 2031'));
    for (final x in r.secoes) {
      if (x.colunas.isNotEmpty) expect(x.linhas.every((l) => l.length == x.colunas.length), isTrue, reason: x.titulo);
    }
    // esconder valores vale para a tela, não para o arquivo
    discreet.value = true;
    expect(texto(montaRelatorio(s.carteira!, k)), contains(money0(s.carteira!.total().gross, always: true)));
    expect(texto(montaRelatorio(s.carteira!, k, tela: true)), isNot(contains(RegExp(r'R\$\s\d(?!50 mil)'))));
  });

  test('só percentuais: nada em reais, nem o aviso do FGC; sem metas quando a pessoa tira', () async {
    final s = await carteira(() => '2026-12-22');
    final r = montaRelatorio(s.carteira!, const Consultor('Rui', desde: '2026-12-22', valores: false)), t = texto(r);
    expect(t, isNot(anyOf(contains('R\$'), contains('FGC'), contains('1.234'))));
    expect(t, contains('Viagem'));
    expect(t, contains('%'));
    for (final x in r.secoes) {
      if (x.colunas.isNotEmpty) expect(x.linhas.every((l) => l.length == x.colunas.length), isTrue, reason: x.titulo);
    }
    expect(texto(montaRelatorio(s.carteira!, const Consultor('Rui', desde: '2026-12-22', metas: false))), isNot(contains('Viagem')));
  });

  test('PDF: sai com acentos, emojis não quebram, e uma carteira enorme cabe em várias folhas', () async {
    expect(latino('“Olá” — ação… 🎂 R\$\u00A010'), '"Olá" - ação...  R\$ 10');
    final s = await carteira(() => '2026-12-22');
    final r = montaRelatorio(s.carteira!, const Consultor('João 🎂', desde: '2026-12-22', perguntas: 'Renovo o CDB?'));
    final bytes = await relatorioPdf(r);
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    final saida = Platform.environment['PLANTIO_PDF'];
    if (saida != null) File(saida).writeAsBytesSync(bytes);
    final grande = Relatorio(r.titulo, r.subtitulo, [
      Secao('O que quero conversar', [for (var i = 0; i < 300; i++) ['?']]),
      Secao('Títulos', [for (var i = 0; i < 300; i++) ['W' * 60, 'M' * 60, 'IPCA + 6,4%', '20/01/2027', 'R\$ 9.999.999', 'R\$ 9.999.999', '100,0%']], colunas: const ['Título', 'Banco', 'Rende', 'Vence', 'Bruto', 'Líquido', 'Parte']),
    ], r.rodape);
    expect((await relatorioPdf(grande)).length, greaterThan(bytes.length));
  });

  for (final (largura, letra) in [(360.0, 1.0), (320.0, 1.6)]) {
    testWidgets('tela: preenche, confere, envia e o Início lembra depois (tela $largura, letra $letra)', (t) async {
      var hoje = '2026-12-22';
      final s = (await t.runAsync(() => carteira(() => hoje)))!;
      const canal = MethodChannel('plantio/native');
      Map? enviado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (c) async {
        if (c.method == 'shareFile') enviado = c.arguments as Map;
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      t.view.physicalSize = Size(largura, 3600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Widget app(Widget home) => MaterialApp(
            key: UniqueKey(), // começa sem as telas abertas antes
            theme: buildTheme(),
            builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: w!),
            home: home,
          );
      await t.pumpWidget(app(ConsultorPage(s)));
      await t.tap(find.text('Ver o relatório'));
      await t.pumpAndSettle();
      expect(find.text('Diga o nome do consultor.'), findsOneWidget);
      await t.pumpAndSettle(const Duration(seconds: 5));
      await t.enterText(find.byType(TextField).first, 'Rui Lima');
      await t.enterText(find.byType(TextField).last, 'Renovo o CDB?');
      await t.tap(find.text('Só percentuais'));
      await t.pump();
      await t.tap(find.text('Ver o relatório'));
      await t.pumpAndSettle();
      expect(find.text('Renovo o CDB?'), findsWidgets);
      expect(find.text('O PDF vai sem nenhum valor em reais.'), findsOneWidget);
      expect(s.data!.consultor!.ultimo, isNull); // só olhar não conta como enviado
      await t.runAsync(() async {
        await t.tap(find.text('Enviar em PDF'));
        for (var i = 0; i < 100 && s.data!.consultor!.ultimo == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await t.pumpAndSettle();
      expect((enviado!['nome'], enviado!['tipo']), ('Plantio-relatorio-2026-12-22.pdf', 'application/pdf'));
      expect(s.data!.consultor!.ultimo, '2026-12-22');
      expect(t.takeException(), isNull);

      Future<void> inicio() async {
        await t.pumpWidget(app(Scaffold(body: InicioPage(s, goTo: (_) {}))));
        await t.pumpAndSettle();
      }

      await inicio();
      expect(find.text('Hora de falar com Rui Lima'), findsNothing);
      hoje = '2027-03-22';
      await t.runAsync(() => s.run(() async {}));
      await inicio();
      expect(find.text('Hora de falar com Rui Lima'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpAndSettle(const Duration(seconds: 5));
    });
  }
}
