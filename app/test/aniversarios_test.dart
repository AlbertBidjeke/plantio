// Aniversários: a próxima data, a meta do presente que se renova, e dados estragados que não atrapalham os investimentos.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/format.dart';
import 'package:plantio/model.dart';
import 'package:plantio/screens/aniversarios.dart';
import 'package:plantio/screens/inicio.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/store.dart';
import 'package:plantio/theme.dart';

AppData ler(Store s) => s.toAppData(selic: const [], ipca: const {});

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('próximo aniversário: hoje conta, passou vai para o ano que vem, 29 de fevereiro', () {
    expect(proximoAniversario('12-22', '2026-12-22'), '2026-12-22');
    expect(proximoAniversario('12-21', '2026-12-22'), '2027-12-21');
    expect(proximoAniversario('03-14', '2026-12-22'), '2027-03-14');
    expect(proximoAniversario('02-29', '2026-12-22'), '2027-02-28');
    expect(proximoAniversario('02-29', '2027-03-01'), '2028-02-29');
    expect(proximoAniversario('02-29', '2027-02-28'), '2027-02-28');
    expect((diaMesBr('03-14'), diaMesBr('05-01')), ('14 de março', '1º de maio'));
    expect((quandoE('2026-12-22', '2026-12-22'), quandoE('2026-12-23', '2026-12-22'), quandoE('2027-01-01', '2026-12-22')), ('é hoje', 'é amanhã', 'faltam 10 dias'));
  });

  test('o presente vira meta, muda junto, se renova depois do dia e sai quando a pessoa tira', () async {
    var hoje = '2026-12-22';
    final mem = MemoryStorage();
    final s = Store(mem, today: () => hoje);
    await s.open();
    await s.create('Helena');
    final id = await s.saveAniversario(nome: ' Ana ', dia: '03-14', presenteCents: 300_00);
    Meta meta() => ler(s).metas.single;
    expect((meta().nome, meta().alvoCents, meta().prazo, meta().conferido), ('Presente: Ana', 300_00, '2027-03', true));
    final t = await s.createTitulo({'nome': 'Reserva', 'produto': 'tesouro_reserva', 'indexador': 'selic', 'meta_id': meta().id}, date: '2026-12-01', cents: 50_00);

    // mudar o aniversário muda a meta; mudar o valor na meta muda o presente
    await s.saveAniversario(id: id, nome: 'Ana', dia: '04-02', presenteCents: 400_00);
    expect((meta().alvoCents, meta().prazo), (400_00, '2027-04'));
    await s.saveMeta(id: meta().id, name: meta().nome, targetCents: 450_00, deadline: '2027-04');
    expect(ler(s).aniversarios.single.presenteCents, 450_00);

    // no dia ainda é este ano; no dia seguinte vai para o próximo, uma vez só
    hoje = '2027-04-02';
    await s.renovaPresentes();
    expect(meta().prazo, '2027-04');
    hoje = '2027-04-03';
    await s.renovaPresentes();
    expect(meta().prazo, '2028-04');
    final v = s.versao;
    await s.renovaPresentes();
    expect(identical(v, s.versao), isTrue); // nada mudou: não regrava

    // tirar o presente: a meta sai, o título e o aniversário ficam
    await s.saveAniversario(id: id, nome: 'Ana', dia: '04-02');
    expect(ler(s).metas, isEmpty);
    expect(ler(s).titulo(t)!.metaId, isNull);
    expect(ler(s).aniversarios.single.metaId, isNull);

    // apagar a meta por fora também solta o aniversário; apagar o aniversário leva a meta, e dá para desfazer
    await s.saveAniversario(id: id, nome: 'Ana', dia: '04-02', presenteCents: 100_00);
    await s.deleteMeta(meta().id);
    expect((ler(s).aniversarios.single.metaId, ler(s).aniversarios.single.presenteCents), (null, null));
    await s.saveAniversario(id: id, nome: 'Ana', dia: '04-02', presenteCents: 100_00);
    await s.deleteAniversario(id);
    expect((ler(s).metas.length, ler(s).aniversarios.length), (0, 0));
    await s.desfazer(s.versao);
    expect((ler(s).metas.length, ler(s).aniversarios.length), (1, 1));
    final reaberto = Store(mem, today: () => hoje);
    await reaberto.open();
    expect(ler(reaberto).aniversarios.single.nome, 'Ana');
  });

  test('recusa data que não existe, nome vazio e valor zero, sem gravar nada', () async {
    final s = Store(MemoryStorage(), today: () => '2026-12-22');
    await s.open();
    await s.create('Helena');
    final antes = s.exportJson();
    for (final f in [
      () => s.saveAniversario(nome: 'Ana', dia: '02-30'),
      () => s.saveAniversario(nome: 'Ana', dia: '13-01'),
      () => s.saveAniversario(nome: 'Ana', dia: '3-1'),
      () => s.saveAniversario(nome: '  ', dia: '03-01'),
      () => s.saveAniversario(nome: 'Ana', dia: '03-01', presenteCents: 0),
      () => s.saveAniversario(id: 99, nome: 'Ana', dia: '03-01'),
    ]) {
      await expectLater(f(), throwsA(isA<StoreError>()));
    }
    expect(s.exportJson(), antes);
  });

  test('cópia: vai e volta; cópia antiga sem aniversários abre; aniversário estragado sai sozinho', () async {
    final s = Store(MemoryStorage(), today: () => '2026-12-22');
    await s.open();
    await s.create('Helena');
    await s.saveAniversario(nome: 'Ana', dia: '03-14', presenteCents: 300_00);
    await s.saveAniversario(nome: 'Beto', dia: '12-25', lembrar: false);
    final outro = Store(MemoryStorage(), today: () => '2026-12-22');
    await outro.replaceAll(s.exportJson());
    expect([for (final a in ler(outro).aniversarios) (a.nome, a.dia, a.lembrar, a.presenteCents)], [('Beto', '12-25', false, null), ('Ana', '03-14', true, 300_00)]);
    final j = jsonDecode(s.exportJson()) as Map<String, dynamic>;
    (j['aniversarios'] as List).addAll([{'id': 50, 'nome': 'X', 'dia': '99-99'}, 7, null]);
    await outro.replaceAll(jsonEncode(j));
    expect(ler(outro).aniversarios.length, 2);
    j.remove('aniversarios');
    await outro.replaceAll(jsonEncode(j));
    expect((ler(outro).aniversarios.length, ler(outro).metas.length), (0, 1));
    // o próximo id não repete um que já existe
    final novo = await outro.saveAniversario(nome: 'Caio', dia: '01-01');
    expect(ler(outro).metas.single.id, isNot(novo));
  });

  test('mensagem usa só o nome', () {
    for (final (nome, chama) in [('Ana, minha neta', 'Ana'), ('Beto (vizinho)', 'Beto'), ('Maria Clara', 'Maria Clara')]) {
      expect(mensagemDeParabens(nome), startsWith('Feliz aniversário, $chama!'));
    }
  });

  testWidgets('no dia: "Dar parabéns" no Início e na lista; fora dele, não', (t) async {
    final s = (await t.runAsync(() async {
      final s = AppState(storage: MemoryStorage(), today: () => '2026-12-22');
      await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
      await s.create('Helena');
      await s.run(() => s.store.saveAniversario(nome: 'Ana, minha neta', dia: '12-22'));
      await s.run(() => s.store.saveAniversario(nome: 'Beto', dia: '12-24'));
      return s;
    }))!;
    String? copiado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    const canal = MethodChannel('plantio/native');
    var temWhats = true;
    String? enviado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (c) async {
      if (c.method != 'enviaTexto') return null;
      enviado = (c.arguments as Map)['texto'] as String;
      return temWhats;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    t.view.physicalSize = const Size(400, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: InicioPage(s, goTo: (_) {}))));
    await t.pump();
    expect(find.text('Dar parabéns'), findsOneWidget);
    expect(find.text('Ver aniversários e presentes'), findsOneWidget); // o do Beto
    await t.tap(find.text('Dar parabéns'));
    await t.pumpAndSettle();
    expect(enviado, startsWith('Feliz aniversário, Ana!'));
    expect(copiado, isNull); // abriu: não mexe no que a pessoa tinha copiado
    // se não abrir, a mensagem fica copiada
    temWhats = false;
    await t.tap(find.text('Dar parabéns'));
    await t.pumpAndSettle();
    expect(copiado, startsWith('Feliz aniversário, Ana!'));
    expect(find.textContaining('Mensagem copiada'), findsOneWidget);
    await t.tap(find.byIcon(Icons.card_giftcard));
    await t.pumpAndSettle();
    expect(find.text('Dar parabéns'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  for (final (largura, letra) in [(360.0, 1.0), (320.0, 1.6)]) {
    testWidgets('tela: cria com lembrete e presente (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() async {
        final s = AppState(storage: MemoryStorage(), today: () => '2026-12-22');
        await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
        await s.create('Helena');
        return s;
      }))!;
      t.view.physicalSize = Size(largura, 2600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: w!),
        home: ListenableBuilder(listenable: s, builder: (_, _) => Scaffold(body: InicioPage(s, goTo: (_) {}))),
      ));
      await t.pump();
      await t.tap(find.byIcon(Icons.card_giftcard));
      await t.pumpAndSettle();
      await t.tap(find.text('Adicionar aniversário'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'Ana');
      await t.tap(find.byType(DropdownButtonFormField<int>).last);
      await t.pumpAndSettle();
      await t.tap(find.text('março').last);
      await t.pumpAndSettle();
      await t.tap(find.byType(DropdownButtonFormField<int>).first);
      await t.pumpAndSettle();
      await t.tap(find.text('5').last);
      await t.pumpAndSettle();
      await t.tap(find.byType(Switch).last);
      await t.pumpAndSettle();
      await t.tap(find.text('R\$ 300'));
      await t.pumpAndSettle();
      expect(find.textContaining('por mês até lá'), findsOneWidget); // 300 em 3 meses
      await t.tap(find.text('Salvar'));
      await t.pumpAndSettle();
      expect(find.textContaining('5 de março'), findsOneWidget);
      expect(find.textContaining('Presente: R\$'), findsOneWidget);
      final a = s.data!.aniversarios.single;
      expect((a.dia, a.lembrar, a.presenteCents), ('03-05', true, 300_00));
      expect(s.data!.metas.single.nome, 'Presente: Ana');
      expect(t.takeException(), isNull);
      await t.pumpAndSettle(const Duration(seconds: 5));
    });
  }
}
