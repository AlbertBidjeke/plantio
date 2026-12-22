// Atalhos dos bancos: quais apps são de banco, o que fica gravado, a fileira do Início e a tela de escolher.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/bancos.dart';
import 'package:plantio/main.dart' show Home;
import 'package:plantio/model.dart';
import 'package:plantio/screens/aporte.dart';
import 'package:plantio/screens/bancos.dart';
import 'package:plantio/screens/resgate.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/store.dart';
import 'package:plantio/theme.dart';

const hoje = '2026-12-22';
const canal = MethodChannel('plantio/native');

Future<AppState> abre({String? banco}) async {
  final s = AppState(storage: MemoryStorage(), today: () => hoje);
  await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
  await s.create('Helena');
  if (banco != null) {
    await s.run(() => s.store.createTitulo({'nome': 'CDB', 'produto': 'cdb', 'indexador': 'pre', 'taxa': 12, 'vencimento': '2030-01-10', 'instituicao': banco}, date: '2025-01-10', cents: 100000));
  }
  return s;
}

void main() {
  final abertos = <String>[];
  var apps = <Map<String, String>>[];
  late Uint8List png;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    png = File('assets/logo.png').readAsBytesSync();
    for (final familia in ['Roboto', 'serif']) {
      final f = FontLoader(familia);
      for (final x in ['Regular', 'Bold']) {
        f.addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$x.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await f.load();
    }
  });
  setUp(() {
    abertos.clear();
    apps = [
      {'pacote': 'com.fotos', 'nome': 'Fotos'},
      {'pacote': 'com.itau', 'nome': 'Itaú'},
      {'pacote': 'br.com.intermedium', 'nome': 'Inter'},
      {'pacote': 'com.nu.production', 'nome': 'Nubank'},
      {'pacote': 'com.cofre', 'nome': 'Meu Cofre'},
    ];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(canal, (c) async {
      final p = (c.arguments as Map?)?['pacote'];
      switch (c.method) {
        case 'apps':
          return apps;
        case 'iconeApp':
          return p == 'com.itau' ? png : null;
        case 'abreApp':
          abertos.add(p as String);
          return apps.any((a) => a['pacote'] == p);
      }
      return null;
    });
  });

  Future<void> tela(WidgetTester t, AppState s, {double largura = 400, double letra = 1}) async {
    t.view.physicalSize = Size(largura, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: x!),
      home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => ListView(padding: const EdgeInsets.all(20), children: [MeusBancos(s)]))),
    ));
    await t.pumpAndSettle();
  }

  Future<void> toca(WidgetTester t, String x) async {
    if (find.text(x).evaluate().isEmpty) await t.scrollUntilVisible(find.text(x), 150, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text(x).last);
    await t.pumpAndSettle();
    await t.tap(find.text(x).last);
    await t.pumpAndSettle();
  }

  test('separa os bancos da carteira, os outros bancos e o resto', () {
    final r = separaApps(const [
      AppBanco('com.jogo', 'Jogo da Velha'),
      AppBanco('br.com.bb.android', 'Banco do Brasil'),
      AppBanco('br.com.gabba.Caixa', 'CAIXA'),
      AppBanco('com.nu.production', 'Nubank'),
      AppBanco('com.policia', 'Polícia Federal'),
      AppBanco('com.mercadolibre', 'Mercado Livre'),
      AppBanco('com.itau', 'Itaú'),
      AppBanco('com.internet', 'Internet'),
    ], ['Caixa Econômica Federal', 'BB', 'Nu Financeira S.A.', 'Mercado Pago']);
    expect([for (final a in r.carteira) a.nome], ['Banco do Brasil', 'CAIXA', 'Nubank']);
    expect([for (final a in r.bancos) a.nome], ['Itaú']);
    expect([for (final a in r.outros) a.nome], ['Internet', 'Jogo da Velha', 'Mercado Livre', 'Polícia Federal']);
  });

  test('grava, reabre, limpa o que está estragado e aceita dados antigos sem atalhos', () async {
    final m = MemoryStorage();
    final st = Store(m, today: () => hoje);
    await st.create('Helena');
    List<AppBanco>? ler(Store x) => x.toAppData(selic: const [], ipca: const {}).bancos;
    expect(ler(st), null);
    await st.setBancos(const [AppBanco('com.itau', 'Itaú'), AppBanco('com.itau', 'Itaú de novo'), AppBanco('com.nu.production', 'Nubank')]);
    final outro = Store(m, today: () => hoje);
    expect(await outro.open(), StoreStatus.ok);
    expect([for (final b in ler(outro)!) b.nome], ['Itaú', 'Nubank']);
    await outro.setBancos(const []);
    final terceiro = Store(m, today: () => hoje);
    await terceiro.open();
    expect(ler(terceiro), isEmpty); // "Agora não" continua valendo
    // uma cópia com atalhos estragados ainda abre, sem eles
    await m.write(Store.file, (await m.read(Store.file))!.replaceFirst('"bancos":[]', '"bancos":[7,{"pacote":"x y","nome":"A"},{"pacote":"com.a","nome":" "},{"pacote":"com.b","nome":"${'B' * 90}"}]'));
    final quarto = Store(m, today: () => hoje);
    expect(await quarto.open(), StoreStatus.ok);
    expect([for (final b in ler(quarto)!) (b.pacote, b.nome.length)], [('com.b', 40)]);
  });

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('convite, escolha, fileira de ícones e abrir (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre(banco: 'Banco Inter')))!;
      await tela(t, s, largura: largura, letra: letra);
      expect(t.takeException(), isNull);
      await toca(t, 'Escolher meus bancos');
      double y(String x) => t.getTopLeft(find.text(x)).dy;
      expect(y('Inter') < y('Itaú'), isTrue); // o da carteira vem primeiro
      expect(find.text('Você tem título deste banco'), findsOneWidget);
      expect(find.text('Fotos'), findsNothing);
      await toca(t, 'Itaú');
      await toca(t, 'Inter');
      await toca(t, 'Meu banco não está na lista');
      await t.scrollUntilVisible(find.byType(TextField), 150, scrollable: find.byType(Scrollable).first);
      await t.enterText(find.byType(TextField), 'cofre');
      await t.pumpAndSettle();
      await toca(t, 'Meu Cofre');
      expect(find.text('Fotos'), findsNothing);
      expect(t.takeException(), isNull);
      await toca(t, 'Salvar atalhos');
      expect([for (final b in s.data!.bancos!) b.nome], ['Itaú', 'Inter', 'Meu Cofre']);
      expect(find.text('Meus bancos'), findsOneWidget);
      expect(t.takeException(), isNull);
      await toca(t, 'Itaú');
      expect(abertos, ['com.itau']);
      // o app saiu do celular
      apps.removeWhere((a) => a['pacote'] == 'com.cofre');
      await toca(t, 'Meu Cofre');
      expect(find.textContaining('Não consegui abrir Meu Cofre'), findsOneWidget);
      await toca(t, 'Editar');
      expect(find.text('Não está mais neste celular'), findsOneWidget);
      await toca(t, 'Meu Cofre');
      await toca(t, 'Salvar atalhos');
      expect([for (final b in s.data!.bancos!) b.nome], ['Itaú', 'Inter']);
    });
  }

  testWidgets('"Agora não" guarda a escolha; sem títulos, nem convida; no máximo 8', (t) async {
    final s = (await t.runAsync(() => abre(banco: 'Banco Inter')))!;
    await tela(t, s);
    await toca(t, 'Agora não');
    expect(s.data!.bancos, isEmpty);
    expect(find.text('Escolher meus bancos'), findsNothing);
    final novo = (await t.runAsync(() => abre()))!;
    await tela(t, novo);
    expect(find.text('Escolher meus bancos'), findsNothing);
    apps = [for (var i = 1; i <= 9; i++) {'pacote': 'com.banco$i', 'nome': 'Banco $i'}];
    openBancos(t.element(find.byType(ListView)), s);
    await t.pumpAndSettle();
    for (var i = 1; i <= 9; i++) {
      await toca(t, 'Banco $i');
    }
    expect(find.textContaining('Cabem até 8 bancos'), findsOneWidget);
    await toca(t, 'Salvar atalhos');
    expect(s.data!.bancos!.length, 8);
  });

  test('emissor do app: banco conhecido, sim; corretora, não', () {
    String? e(String n) => emissorDoApp(AppBanco('com.x', n));
    expect([e('Inter'), e('CAIXA'), e('Itaú'), e('Nubank')], ['Banco Inter', 'Caixa', 'Itaú', 'Nubank']);
    expect([e('XP Investimentos'), e('BTG Pactual'), e('Rico Corretora'), e('Meu Cofre'), e('Tesouro Direto')], everyElement(null));
  });

  test('a volta vale uma vez, entre 20 segundos e 30 minutos', () {
    final t0 = DateTime(2026, 12, 22, 10);
    AppBanco? depois(Duration d) {
      IdaAoBanco.saiu(const AppBanco('com.itau', 'Itaú'), agora: t0);
      return IdaAoBanco.voltou(agora: t0.add(d));
    }

    expect(depois(const Duration(seconds: 5)), null);
    expect(depois(const Duration(hours: 2)), null);
    expect(depois(const Duration(minutes: 3))?.nome, 'Itaú');
    expect(IdaAoBanco.voltou(agora: t0.add(const Duration(minutes: 3))), null);
  });

  group('na volta do banco', () {
    Future<AppState> casa(WidgetTester t, {double largura = 400, double letra = 1, bool bloqueado = false}) async {
      final s = (await t.runAsync(() async {
        final s = await abre(banco: 'Banco Inter');
        await s.run(() => s.store.createTitulo({'nome': 'Selic 2029', 'produto': 'tesouro_selic', 'indexador': 'selic', 'taxa': 0, 'vencimento': '2029-03-01'}, date: '2026-12-01', cents: 100000));
        return s;
      }))!;
      t.view.physicalSize = Size(largura, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        key: UniqueKey(),
        theme: buildTheme(),
        builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: x!),
        home: Home(s, bloqueado: () => bloqueado),
      ));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
      return s;
    }

    Future<void> volta(WidgetTester t, String app, {int minutos = 3}) async {
      IdaAoBanco.saiu(AppBanco('com.x', app), agora: DateTime.now().subtract(Duration(minutes: minutos)));
      for (final st in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(st);
      }
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    }

    String escolhido(WidgetTester t) {
      final g = t.widget<RadioGroup<int?>>(find.byType(RadioGroup<int?>)).groupValue;
      return [for (final r in t.widgetList<RadioListTile<int?>>(find.byType(RadioListTile<int?>))) if (r.value == g) (r.title! as Text).data!].single;
    }

    for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
      testWidgets('Apliquei abre o título daquele banco, não o último usado (tela $largura, letra $letra)', (t) async {
        await casa(t, largura: largura, letra: letra);
        await volta(t, 'Inter');
        expect(find.text('Aplicou agora?'), findsOneWidget);
        expect(t.takeException(), isNull);
        await toca(t, 'Apliquei');
        t.view.physicalSize = const Size(400, 3000);
        await t.pumpAndSettle();
        expect(escolhido(t), 'CDB');
        expect(find.byType(AportePage), findsOneWidget);
      });
    }

    testWidgets('app do Tesouro escolhe o Tesouro; banco novo abre um título novo com o nome dele', (t) async {
      await casa(t);
      await volta(t, 'Tesouro Direto');
      await toca(t, 'Apliquei');
      t.view.physicalSize = const Size(400, 3000);
      await t.pumpAndSettle();
      expect(escolhido(t), 'Selic 2029');
      await casa(t);
      await volta(t, 'Itaú');
      await toca(t, 'Apliquei');
      t.view.physicalSize = const Size(400, 3000);
      await t.pumpAndSettle();
      expect(escolhido(t), 'Um título novo');
      expect(find.widgetWithText(TextField, 'Itaú'), findsOneWidget);
    });

    testWidgets('Resgatei abre o resgate do título; Só olhei fecha; não pergunta se bloqueado ou se já passou da hora', (t) async {
      final s = await casa(t);
      await volta(t, 'Inter');
      await toca(t, 'Só olhei');
      expect(find.text('Aplicou agora?'), findsNothing);
      await volta(t, 'Inter', minutos: 45);
      expect(find.text('Aplicou agora?'), findsNothing);
      await volta(t, 'Inter');
      await toca(t, 'Resgatei');
      expect(t.widget<ResgatePage>(find.byType(ResgatePage)).t.nome, 'CDB');
      expect(s.data!.movs.length, 2);
      await casa(t, bloqueado: true);
      await volta(t, 'Inter');
      expect(find.text('Aplicou agora?'), findsNothing);
      IdaAoBanco.esquece();
    });
  });
}
