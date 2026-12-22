// O plano: total ou renda por mês, com a alta dos preços na conta; o que fica gravado; as telas.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/calc.dart';
import 'package:plantio/dates.dart';
import 'package:plantio/format.dart' show discreet;
import 'package:plantio/screens/boas_vindas.dart';
import 'package:plantio/screens/inicio.dart';
import 'package:plantio/screens/metas_page.dart';
import 'package:plantio/screens/plano.dart';
import 'package:plantio/screens/renda_page.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/store.dart';
import 'package:plantio/theme.dart';

const hoje = '2026-12-22';

Future<AppState> abre({int reais = 200000, String objetivo = 'ambos', bool perfil = true}) async {
  final s = AppState(storage: MemoryStorage(), today: () => hoje);
  await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
  if (!perfil) return s;
  await s.create('Helena', objetivo: objetivo);
  if (reais > 0) {
    expect(await s.run(() => s.store.createTitulo({'nome': 'CDB', 'produto': 'cdb', 'indexador': 'cdi', 'taxa': 100, 'vencimento': '2030-01-10', 'instituicao': 'A'}, date: '2026-11-10', cents: reais * 100)), null);
  }
  return s;
}

/// O valor em reais sai com um espaço que não quebra a linha.
Finder tx(String x) => find.textContaining(RegExp(RegExp.escape(x).replaceAll(' ', r'\s')));

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    for (final familia in ['Roboto', 'serif']) {
      final f = FontLoader(familia);
      for (final x in ['Regular', 'Bold', 'Medium']) {
        f.addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$x.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await f.load();
    }
  });

  Future<void> tela(WidgetTester t, AppState s, Widget Function() w, {double largura = 400, double letra = 1, double altura = 780}) async {
    t.view.physicalSize = Size(largura, altura);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      key: UniqueKey(),
      theme: buildTheme(),
      builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: x!),
      home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => w())),
    ));
    await t.pumpAndSettle();
  }

  Future<void> toca(WidgetTester t, String x) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    if (find.text(x).evaluate().isEmpty) await t.scrollUntilVisible(find.text(x), 150, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text(x).last);
    await t.pumpAndSettle();
    await t.tap(find.text(x).last);
    await t.pumpAndSettle();
  }

  group('contas', () {
    test('estimativa em número redondo', () {
      String e(double v, [bool b = false]) => estimado(v, paraBaixo: b).replaceAll(RegExp(r'\s'), ' ');
      expect([e(548736), e(9112), e(5164, true), e(847), e(42)], ['R\$ 549.000', 'R\$ 9.100', 'R\$ 5.100', 'R\$ 850', 'R\$ 42']);
    });

    test('o total e a renda são a mesma conta, dos dois lados', () async {
      final c = (await abre()).carteira!;
      expect(c.rendaDe(c.totalPara(5000)!), closeTo(5000, 1e-6));
      expect(c.gastoSemPerder(1000000), lessThan(c.rendaDe(1000000)));
      expect(c.gastoSemPerder(1000000), greaterThan(0));
    });

    test('guardar o que o app diz chega na data, já com a alta dos preços', () async {
      final c = (await abre()).carteira!;
      final r = c.avgNetMonthlyRate(), i = math.pow(1 + ipca12m(c.d.ipca), 1 / 12) - 1;
      expect(i, greaterThan(0));
      const n = 120, alvo = 1000000.0;
      final ym = addMonths('2026-12', n), v = c.porMesAte(alvo, ym);
      double fim(double porMes) {
        var x = c.total().gross;
        for (var k = 0; k < n; k++) {
          x = x * (1 + r) + porMes;
        }
        return x;
      }

      final precisa = alvo * math.pow(1 + i, n);
      expect(fim(v), greaterThanOrEqualTo(precisa));
      expect(fim(v - 10), lessThan(precisa));
      expect(c.mesQueChega(alvo, v), ym); // as duas contas concordam
      expect(c.porMesAte(100000, ym), 0); // só rendendo já chega
      expect(c.mesQueChega(100000, 0), '2026-12');
      // sem a alta dos preços, chegaria antes: é o que a conta antiga dizia
      var semInflacao = c.total().gross, meses = 0;
      while (semInflacao < alvo) {
        semInflacao = semInflacao * (1 + r) + 1000;
        meses++;
      }
      expect(c.mesQueChega(alvo, 1000)!.compareTo(addMonths('2026-12', meses)), greaterThan(0));
    });

    test('sem nenhum título também responde', () async {
      final c = (await abre(reais: 0)).carteira!;
      expect(c.plano().feito, 0);
      expect(c.mesQueChega(300000, 1000), isNotNull);
      expect(c.porMesAte(300000, '2036-12'), greaterThan(0));
    });
  });

  test('grava, reabre, troca de lado e recusa o que não vale', () async {
    final m = MemoryStorage();
    final st = Store(m, today: () => hoje);
    await st.create('Helena', objetivo: 'metas');
    ler(Store x) => x.toAppData(selic: const [], ipca: const {}).pessoa;
    expect(ler(st).porTotal, isFalse);
    await st.setPlano(totalCents: 1000000_00, prazo: '2036-12');
    var outro = Store(m, today: () => hoje);
    expect(await outro.open(), StoreStatus.ok);
    expect((ler(outro).totalAlvoCents, ler(outro).planoPrazo, ler(outro).objetivo), (1000000_00, '2036-12', 'ambos'));
    await outro.setPlano(rendaCents: 8000_00, outrasCents: 3000_00);
    outro = Store(m, today: () => hoje);
    await outro.open();
    expect((ler(outro).porTotal, ler(outro).rendaAlvoCents, ler(outro).outrasRendasCents, ler(outro).planoPrazo), (false, 5000_00, 3000_00, null));
    for (final f in [
      () => outro.setPlano(),
      () => outro.setPlano(totalCents: 1, rendaCents: 1),
      () => outro.setPlano(totalCents: 500_00),
      () => outro.setPlano(rendaCents: 3000_00, outrasCents: 3000_00),
      () => outro.setPlano(totalCents: 1000000_00, prazo: '2026-12'),
    ]) {
      await expectLater(f(), throwsA(isA<StoreError>()));
    }
    // o plano estragado sai sozinho; o resto abre
    await m.write(Store.file, (await m.read(Store.file))!.replaceFirst('"outras_rendas_centavos":300000', '"total_alvo_centavos":"x","plano_prazo":"2036-77"'));
    outro = Store(m, today: () => hoje);
    expect(await outro.open(), StoreStatus.ok);
    expect((ler(outro).porTotal, ler(outro).planoPrazo, ler(outro).rendaAlvoCents), (false, null, 5000_00));
  });

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('sei o total: escolhe, vê a resposta na hora, salva e aparece nas telas (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre(objetivo: 'metas')))!;
      await tela(t, s, () => RendaPage(s), largura: largura, letra: letra);
      await toca(t, 'Fazer meu plano');
      expect(t.takeException(), isNull);
      await toca(t, 'R\$ 1 milhão');
      await t.scrollUntilVisible(tx('R\$ 1.000.000 rendem uns'), 100, scrollable: find.byType(Scrollable).first);
      await toca(t, '10 anos');
      final v = s.carteira!.porMesAte(1000000, '2036-12');
      expect(v, greaterThan(100));
      await t.scrollUntilVisible(find.text('Assim você chega em dezembro de 2036.'), 100, scrollable: find.byType(Scrollable).first);
      expect(t.takeException(), isNull);
      await toca(t, 'Salvar meu plano');
      expect((s.data!.pessoa.totalAlvoCents, s.data!.pessoa.planoPrazo, s.data!.pessoa.objetivo), (1000000_00, '2036-12', 'ambos'));
      await tela(t, s, () => RendaPage(s), largura: largura, letra: letra, altura: 6000);
      expect(tx('Meu plano: juntar R\$ 1.000.000'), findsOneWidget);
      expect(find.text('dezembro de 2036'), findsOneWidget);
      expect(find.textContaining('Você já juntou 20% disso.'), findsOneWidget);
      expect(t.takeException(), isNull);
      await tela(t, s, () => InicioPage(s, goTo: (_) {}), largura: largura, letra: letra, altura: 6000);
      expect(find.text('Quanto quer juntar'), findsOneWidget);
      expect(tx('R\$ 1.000.000'), findsOneWidget);
      expect(t.takeException(), isNull);
      await tela(t, s, () => MetasPage(s), largura: largura, letra: letra, altura: 6000);
      expect(find.text('Quanto quero juntar'), findsOneWidget);
      expect(find.text('20%'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('sei a renda, com INSS: desconta e mostra o total (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre()))!;
      await tela(t, s, () => PlanoPage(s), largura: largura, letra: letra);
      expect(find.text('Quanto quer por mês?'), findsOneWidget); // já tinha uma meta de renda: abre nela
      await toca(t, 'R\$ 8.000');
      await toca(t, 'Já tenho INSS ou outra renda');
      await t.enterText(find.widgetWithText(TextField, 'INSS e outras rendas'), '9.000');
      await toca(t, 'Salvar meu plano');
      expect(find.text('Suas outras rendas já cobrem esse valor. Escolha uma renda maior.'), findsOneWidget);
      await t.ensureVisible(find.widgetWithText(TextField, 'INSS e outras rendas'));
      await t.enterText(find.widgetWithText(TextField, 'INSS e outras rendas'), '3.000');
      await t.pumpAndSettle();
      expect(tx('Seus investimentos precisam render R\$ 5.000 por mês.'), findsOneWidget);
      expect(t.takeException(), isNull);
      await toca(t, 'Salvar meu plano');
      expect((s.data!.pessoa.rendaAlvoCents, s.data!.pessoa.outrasRendasCents), (5000_00, 3000_00));
      await tela(t, s, () => RendaPage(s), largura: largura, letra: letra, altura: 6000);
      expect(tx('Com o INSS e outras rendas, são R\$ 8.000 por mês.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('primeira abertura: diz só o total e começa (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre(perfil: false)))!;
      await tela(t, s, () => s.hasProfile ? const Text('dentro') : WelcomeScreen(s), largura: largura, letra: letra);
      await toca(t, 'Começar');
      await t.enterText(find.byType(TextField), 'Helena');
      await toca(t, 'Continuar');
      await toca(t, 'Uma renda todo mês');
      await toca(t, 'Continuar');
      await toca(t, 'Pronto, começar');
      expect(find.textContaining('Diga quanto você quer juntar'), findsOneWidget);
      await toca(t, 'R\$ 500 mil');
      expect(t.takeException(), isNull);
      await toca(t, 'Pronto, começar');
      expect(find.text('dentro'), findsOneWidget);
      expect(s.data!.pessoa.totalAlvoCents, 500000_00);
    });
  }

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('escolhe qualquer mês e ano; um mês que já passou não vale (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre()))!;
      await t.runAsync(() => s.run(() => s.store.setPlano(totalCents: 1000000_00)));
      Future<void> escolhe(String campo, String valor) async {
        await t.tap(find.byKey(ValueKey(campo)));
        await t.pumpAndSettle();
        await t.scrollUntilVisible(find.text(valor).last, 60, scrollable: find.byType(Scrollable).last);
        await t.tap(find.text(valor).last);
        await t.pumpAndSettle();
      }

      await tela(t, s, () => PlanoPage(s), largura: largura, letra: letra);
      await toca(t, 'Escolher a data');
      expect(t.takeException(), isNull);
      await escolhe('ano', '2026');
      expect(find.text('Escolha um mês daqui para a frente.'), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Usar esta data')).onPressed, isNull);
      await escolhe('ano', '2034');
      await escolhe('mes', 'março');
      expect(t.takeException(), isNull);
      await t.tap(find.text('Usar esta data'));
      await t.pumpAndSettle();
      expect(find.text('Até março de 2034'), findsOneWidget);
      expect(t.takeException(), isNull);
      await toca(t, 'Salvar meu plano');
      expect(s.data!.pessoa.planoPrazo, '2034-03');
      // reabre com a data dela; o atalho troca e a data escolhida continua à mão
      await tela(t, s, () => PlanoPage(s), largura: largura, letra: letra);
      await toca(t, '2 anos');
      await toca(t, 'Até março de 2034');
      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();
      await toca(t, 'Salvar meu plano');
      expect(s.data!.pessoa.planoPrazo, '2028-12');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('quem já chegou, quem perdeu a data e quem sai sem salvar', (t) async {
    final s = (await t.runAsync(() => abre()))!;
    await t.runAsync(() => s.run(() => s.store.setPlano(totalCents: 100000_00)));
    await tela(t, s, () => RendaPage(s), altura: 6000);
    expect(find.text('Você chegou: já juntou o que queria.'), findsOneWidget);
    expect(find.text('Quando eu chego lá?'), findsNothing);
    await toca(t, 'Mudar meu plano');
    expect(find.text('Você já chegou lá!'), findsOneWidget);
    await toca(t, 'R\$ 2 milhões');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Sair sem salvar?'), findsOneWidget);
    await toca(t, 'Sair');
    expect(s.data!.pessoa.totalAlvoCents, 100000_00);
  });

  group('correção de uma vez por ano', () {
    /// Um plano dito em [quando], visto em [depois].
    Future<AppState> ha(String quando, {String depois = hoje, int? total, int? renda, int outras = 0, String objetivo = 'ambos'}) async {
      var agora = quando;
      final s = AppState(storage: MemoryStorage(), today: () => agora);
      await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
      await s.create('Helena', objetivo: objetivo);
      if (total != null || renda != null) expect(await s.run(() => s.store.setPlano(totalCents: total, rendaCents: renda, outrasCents: outras)), null);
      agora = depois;
      await s.run(() => s.store.updateMe(name: 'Helena'));
      return s;
    }

    double alta(AppState s, String de, String ate) {
      var f = 1.0;
      for (var m = de; m != ate; m = addMonths(m, 1)) {
        f *= 1 + s.data!.ipca[m]! / 100;
      }
      return f;
    }

    test('só depois de 12 meses de inflação publicada, e sem contar um mês duas vezes', () async {
      expect((await ha('2026-01-10', total: 1000000_00)).carteira!.correcaoDoPlano(), null);
      expect((await ha('2025-12-10', objetivo: 'metas')).carteira!.correcaoDoPlano(), null);
      final s = await ha('2025-12-10', total: 1000000_00);
      final c = s.carteira!.correcaoDoPlano()!;
      expect((c.desde, c.ate), ('2025-12', '2026-12'));
      expect(c.alta, closeTo(alta(s, '2025-12', '2026-12') - 1, 1e-9));
      expect(c.total! / 100, closeTo(1000000 * (1 + c.alta), 500));
      expect(c.total! % 1000_00, 0);
      await s.run(() => s.store.corrigePlano(totalCents: c.total, desde: c.ate));
      expect((s.data!.pessoa.totalAlvoCents, s.data!.pessoa.planoDesde), (c.total, '2026-12'));
      expect(s.carteira!.correcaoDoPlano(), null);
    });

    test('mudar só a data não recomeça o ano; mudar o valor, sim; dados antigos começam agora', () async {
      final s = await ha('2025-12-10', total: 1000000_00);
      await s.run(() => s.store.setPlano(totalCents: 1000000_00, prazo: '2036-12'));
      expect(s.data!.pessoa.planoDesde, '2025-12');
      await s.run(() => s.store.setPlano(totalCents: 900000_00));
      expect(s.data!.pessoa.planoDesde, '2026-12');
      final m = MemoryStorage();
      final st = Store(m, today: () => hoje);
      await st.create('Helena');
      for (final velho in ['"x":1', '"plano_desde":"2031-01"', '"plano_desde":7']) {
        await m.write(Store.file, (await m.read(Store.file))!.replaceFirst(RegExp('"plano_desde":"[^"]*"'), velho));
        final outro = Store(m, today: () => hoje);
        expect(await outro.open(), StoreStatus.ok);
        expect(outro.toAppData(selic: const [], ipca: const {}).pessoa.planoDesde, '2026-12');
        await outro.updateMe(name: 'Helena'); // grava de novo para a próxima volta
      }
    });

    for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
      testWidgets('renda com INSS: um toque corrige tudo, dá para desfazer ou deixar como está (tela $largura, letra $letra)', (t) async {
        final s = (await t.runAsync(() => ha('2025-11-10', renda: 8000_00, outras: 3000_00)))!;
        final c = s.carteira!.correcaoDoPlano()!;
        await tela(t, s, () => InicioPage(s, goTo: (_) {}), largura: largura, letra: letra, altura: 5000);
        expect(find.text('Hora de corrigir seu plano'), findsOneWidget);
        expect(tx('O que custava R\$ 8.000 por mês hoje custa R\$ 8.'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(tx('Mudar para R\$ 8.'));
        await t.pumpAndSettle();
        expect((s.data!.pessoa.rendaAlvoCents, s.data!.pessoa.outrasRendasCents), (c.renda, c.outras));
        expect(c.renda! > 5000_00 && c.outras! > 3000_00, isTrue);
        expect(find.text('Hora de corrigir seu plano'), findsNothing);
        await t.tap(find.text('Desfazer'));
        await t.pumpAndSettle();
        expect(s.data!.pessoa.rendaAlvoCents, 5000_00);
        await tela(t, s, () => RendaPage(s), largura: largura, letra: letra, altura: 5000);
        await t.tap(find.text('Deixar como está'));
        await t.pumpAndSettle();
        expect((s.data!.pessoa.rendaAlvoCents, s.data!.pessoa.planoDesde), (5000_00, '2026-12'));
        expect(find.text('Hora de corrigir seu plano'), findsNothing);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('aviso de ritmo', () {
    /// Plano de R$ 1 milhão até 2036, feito em maio de 2026, com estes aportes (data: reais), visto em [depois].
    Future<AppState> ha({Map<String, int> aportes = const {}, String depois = hoje, String? prazo = '2036-12', int total = 1000000}) async {
      var agora = '2026-05-10';
      final s = AppState(storage: MemoryStorage(), today: () => agora);
      await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
      await s.create('Helena');
      expect(await s.run(() => s.store.createTitulo({'nome': 'CDB', 'produto': 'cdb', 'indexador': 'cdi', 'taxa': 100, 'vencimento': '2040-01-10', 'instituicao': 'A'}, date: '2024-05-10', cents: 100000_00)), null);
      expect(await s.run(() => s.store.setPlano(totalCents: total * 100, prazo: prazo)), null);
      agora = depois;
      for (final MapEntry(key: dia, value: reais) in aportes.entries) {
        expect(await s.run(() => s.store.addMov(s.data!.titulos.single.id, type: 'aplicacao', date: dia, cents: reais * 100)), null);
      }
      await s.run(() => s.store.updateMe(name: 'Helena'));
      return s;
    }

    test('só fala com quem tem data, já teve três meses e guarda bem menos do que precisa', () async {
      final pouco = {for (final m in ['09', '10', '11']) '2026-$m-10': 500};
      final c = (await ha(aportes: pouco)).carteira!, r = c.ritmoAtrasado()!;
      expect(r.media, 500);
      final precisa = c.porMesAte(1000000, '2036-12');
      expect(r.falta, precisa - 500);
      expect(r.chega!.compareTo('2036-12'), greaterThan(0));
      expect((await ha(aportes: pouco, prazo: null)).carteira!.ritmoAtrasado(), null);
      expect((await ha(total: 100000)).carteira!.ritmoAtrasado(), null); // já chegou
      expect((await ha(depois: '2026-08-31')).carteira!.ritmoAtrasado(), null); // ainda pegando o ritmo
      expect((await ha(depois: '2026-09-01')).carteira!.ritmoAtrasado(), isNotNull);
      final v = (precisa * 0.95).ceil(); // quase lá não é atraso
      expect((await ha(aportes: {for (final m in ['09', '10', '11']) '2026-$m-10': v})).carteira!.ritmoAtrasado(), null);
      // tudo de uma vez, em janeiro: a média do ano dá conta
      expect((await ha(aportes: {'2026-01-10': v * 12})).carteira!.ritmoAtrasado(), null);
      expect((await ha(depois: '2036-12-01')).carteira!.ritmoAtrasado(), null); // a data chegou
    });

    test('"Agora não" vale três meses; valor estragado não cala o aviso nem impede de abrir', () async {
      final m = MemoryStorage();
      var agora = '2026-05-10';
      final st = Store(m, today: () => agora);
      await st.create('Helena');
      await st.setPlano(totalCents: 1000000_00, prazo: '2036-12');
      ler(Store x) => x.toAppData(selic: const [], ipca: const {}).pessoa.ritmoQuietoAte;
      expect(ler(st), '2026-09');
      agora = hoje;
      await st.adiaRitmo();
      expect(ler(st), '2027-03');
      for (final x in ['"2099-01"', '7']) {
        await m.write(Store.file, (await m.read(Store.file))!.replaceFirst(RegExp('"ritmo_quieto_ate":"[^"]*"'), '"ritmo_quieto_ate":$x'));
        final outro = Store(m, today: () => hoje);
        expect(await outro.open(), StoreStatus.ok);
        expect(ler(outro), null);
        await outro.adiaRitmo();
      }
    });

    for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
      testWidgets('no Início: mostra quanto falta, abre o plano e aceita "Agora não" (tela $largura, letra $letra)', (t) async {
        final s = (await t.runAsync(() => ha()))!;
        await tela(t, s, () => InicioPage(s, goTo: (_) {}), largura: largura, letra: letra, altura: 5000);
        expect(find.text('Seu plano precisa de um ajuste'), findsOneWidget);
        expect(find.textContaining('seus aportes não passaram dos resgates'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.text('Ver meu plano'));
        await t.pumpAndSettle();
        expect(find.byType(PlanoPage), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        await t.tap(find.text('Agora não').last);
        await t.pumpAndSettle();
        expect(find.text('Seu plano precisa de um ajuste'), findsNothing);
        expect(s.data!.pessoa.ritmoQuietoAte, '2027-03');
        expect(t.takeException(), isNull);
      });
    }
  });

  group('lembrete com o valor do mês', () {
    String limpo(String x) => x.replaceAll(RegExp(r'\s'), ' ');

    test('diz o mesmo valor da tela e, nos meses seguintes, conta que nada foi guardado', () async {
      final s = await abre();
      expect(s.valoresDoLembrete(), isEmpty); // plano sem data
      await s.run(() => s.store.setPlano(totalCents: 1000000_00, prazo: '2036-12'));
      final c = s.carteira!, v = c.planoPorMes();
      expect((v.length, v.keys.first, v.keys.last), (12, '2026-12', '2027-11'));
      expect(v['2026-12'], c.porMesAte(1000000, '2036-12'));
      expect(limpo(s.valoresDoLembrete()['2026-12']!), startsWith('R\$ '));
      // guardando o valor de abril só a partir de abril, chega na data
      final r = c.avgNetMonthlyRate(), i = math.pow(1 + ipca12m(c.d.ipca), 1 / 12) - 1;
      double fim(double porMes) {
        var x = c.total().gross;
        for (var k = 0; k < 120; k++) {
          x = x * (1 + r) + (k >= 4 ? porMes : 0);
        }
        return x;
      }

      final precisa = 1000000 * math.pow(1 + i, 120);
      expect(fim(v['2027-04']!), greaterThanOrEqualTo(precisa));
      expect(fim(v['2027-04']! - 10), lessThan(precisa));
      // perto do fim, só os meses que faltam
      await s.run(() => s.store.setPlano(totalCents: 1000000_00, prazo: '2027-03'));
      expect(s.valoresDoLembrete().keys, ['2026-12', '2027-01', '2027-02']);
    });

    test('sem valor quando está escondido, quando já chegou e depois de apagar tudo', () async {
      final chamadas = <MethodCall>[];
      final canal = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
      canal.setMockMethodCallHandler(const MethodChannel('plantio/native'), (c) async {
        chamadas.add(c);
        return null;
      });
      addTearDown(() => canal.setMockMethodCallHandler(const MethodChannel('plantio/native'), null));
      Map ultimo() => chamadas.where((c) => c.method == 'setReminder').last.arguments as Map;
      final s = await abre();
      await s.run(() => s.store.setPlano(totalCents: 1000000_00, prazo: '2036-12'));
      expect(ultimo()['valores'], hasLength(12));
      discreet.value = true;
      addTearDown(() => discreet.value = false);
      s.avisaValores();
      expect(ultimo()['valores'], isEmpty);
      expect(ultimo()['day'], 5);
      discreet.value = false;
      await s.run(() => s.store.setPlano(totalCents: 100000_00, prazo: '2036-12'));
      expect(ultimo()['valores'], isEmpty);
      await s.run(() => s.store.setPlano(totalCents: 1000000_00, prazo: '2036-12'));
      await s.eraseAll();
      expect(ultimo()['on'], false);
      expect(ultimo()['valores'], isEmpty);
      s.avisaValores(); // sem dados, não faz nada
      expect(ultimo()['on'], false);
    });
  });
}
