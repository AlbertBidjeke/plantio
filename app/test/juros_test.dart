// Títulos que pagam juros durante o prazo: datas, valores, imposto, renda, gravação, comprovante e telas.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart' hide Curves;
import 'package:plantio/calc.dart';
import 'package:plantio/comprovante.dart';
import 'package:plantio/dates.dart';
import 'package:plantio/business_days.dart';
import 'package:plantio/format.dart';
import 'package:plantio/model.dart';
import 'package:plantio/screens/renda_page.dart';
import 'package:plantio/screens/titulo_page.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/theme.dart';

const hoje = '2026-12-22';

/// Calendário de dias úteis com inflação de 0,4% ao mês, sem depender das taxas reais.
Curves curvas(String de, String ate) {
  final dias = <SelicDay>[];
  for (var d = parseIso(de); isoDate(d).compareTo(ate) <= 0; d = d.add(const Duration(days: 1))) {
    if (isBusinessDay(d)) dias.add(SelicDay(isoDate(d), 0.05));
  }
  return Curves(dias, {for (var m = de.substring(0, 7); m.compareTo(ate) <= 0; m = addMonths(m, 1)) m: 0.4});
}

TituloCalc conta(Titulo t, List<Mov> movs, Curves c) => TituloCalc(t, movs, c.of(t.indexador, t.taxa), ipca: c.of('ipca', 0));
Mov aplica(String data, int reais, {int id = 1}) => Mov(id, 1, data, 'aplicacao', reais * 100);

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

  final c = curvas('2023-01-02', '2028-12-29');

  test('CDB mensal: paga tudo o que rendeu e volta ao valor aplicado; nada some nem aparece', () {
    const t = Titulo(id: 1, nome: 'CDB', produto: 'cdb', indexador: 'pre', taxa: 12, vencimento: '2026-01-31', juros: 'mensal');
    final k = conta(t, [aplica('2024-01-31', 10000)], c);
    final j = k.jurosAte('2024-06-15');
    // 29/02 (ano bissexto), 31/03 é domingo de Páscoa -> 01/04, 30/04, 31/05
    expect([for (final x in j) x.data], ['2024-02-29', '2024-04-01', '2024-04-30', '2024-05-31']);
    expect(k.at('2024-05-31').gross, closeTo(10000, 0.001));
    expect(k.at('2024-05-31').invested, 10000);
    expect(j.first.bruto, closeTo(10000 * (k.curve.factor('2024-01-31', '2024-02-29') - 1), 0.001));
    expect(j.first.imposto, closeTo(j.first.bruto * (iofRate(29) + (1 - iofRate(29)) * 0.225), 0.001));
    expect(j.last.imposto, closeTo(j.last.bruto * 0.225, 0.001)); // 121 dias desde a aplicação
    // rendimento do período = o que cresceu menos o que entrou, mais os juros que saíram
    final soma = j.fold(0.0, (a, x) => a + x.bruto);
    expect(k.at('2024-06-15').gross - k.netFlow('2024-01-30', '2024-06-15'), closeTo(k.at('2024-06-15').gross - 10000 + soma, 0.001));
    // no vencimento, o último pagamento vem com o resgate
    expect(k.jurosAte('2026-02-28').last.data, '2025-12-31');
    expect(k.at('2026-02-28').gross, greaterThan(10050));
  });

  test('sem juros marcados, a conta é a de sempre', () {
    const t = Titulo(id: 1, nome: 'CDB', produto: 'cdb', indexador: 'pre', taxa: 12, vencimento: '2026-01-31');
    final k = conta(t, [aplica('2024-01-31', 10000)], c);
    expect(k.jurosAte('2025-12-31'), isEmpty);
    expect(k.at('2025-06-30').gross, closeTo(10000 * k.curve.factor('2024-01-31', '2025-06-30'), 0.001));
    expect(k.proximoJuros('2025-06-30', 0.01), isNull);
  });

  test('CDB IPCA+: paga os juros e guarda a correção da inflação', () {
    const t = Titulo(id: 1, nome: 'CDB', produto: 'cdb', indexador: 'ipca', taxa: 6, vencimento: '2027-07-15', juros: 'semestral');
    final k = conta(t, [aplica('2024-01-15', 10000)], c);
    final d = k.jurosAte('2025-01-31').last.data;
    expect(d, '2025-01-15');
    expect(k.at(d).gross, closeTo(10000 * c.of('ipca', 0).factor('2024-01-15', d), 0.001));
  });

  test('Tesouro comprado ao par: cupom de 6% ou 10% ao ano sobre o valor de face, e o preço continua no par', () {
    for (final (produto, idx, taxa) in [('tesouro_ipca', 'ipca', 6.0), ('tesouro_pre', 'pre', 10.0)]) {
      final t = Titulo(id: 1, nome: 'T', produto: produto, indexador: idx, taxa: taxa, vencimento: '2035-05-15', juros: 'semestral');
      final k = conta(t, [aplica('2024-05-15', 10000)], c);
      final j = k.jurosAte('2026-06-30');
      expect([for (final x in j) x.data], ['2024-11-18', '2025-05-15', '2025-11-17', '2026-05-15']); // 15/11 é feriado
      final infl = idx == 'ipca' ? c.of('ipca', 0).factor('2024-05-15', '2024-11-18') : 1.0;
      expect(j.first.bruto, closeTo(10000 * infl * (math.sqrt(1 + taxa / 100) - 1), 10000 * 0.0002));
      expect(j.first.devolvido, 0);
      final face = 10000 * (idx == 'ipca' ? c.of('ipca', 0).factor('2024-05-15', '2026-05-15') : 1.0);
      expect(k.at('2026-05-15').gross, closeTo(face, face * 0.004));
    }
  });

  test('Tesouro comprado com desconto: no vencimento chega ao valor de face com o último cupom', () {
    const t = Titulo(id: 1, nome: 'T', produto: 'tesouro_pre', indexador: 'pre', taxa: 14, vencimento: '2028-07-01', juros: 'semestral');
    final k = conta(t, [aplica('2024-07-01', 10000)], c);
    final cupom = k.jurosAte('2028-06-30').last.bruto; // sempre igual no prefixado
    expect(k.at('2028-07-03').gross, closeTo(cupom / 0.0488088 * 1.0488088, 10000 * 0.02));
  });

  test('primeiro pagamento do Tesouro: só o período em que o título era da pessoa paga imposto', () {
    const t = Titulo(id: 1, nome: 'T', produto: 'tesouro_ipca', indexador: 'ipca', taxa: 6, vencimento: '2035-05-15', juros: 'semestral');
    final k = conta(t, [aplica('2024-08-15', 10000)], c);
    final j = k.jurosAte('2024-12-31').single;
    final meu = daysBetween('2024-08-15', '2024-11-18') / daysBetween('2024-05-15', '2024-11-18');
    expect(j.devolvido, closeTo(j.bruto * (1 - meu), 0.001));
    expect(j.imposto, closeTo(j.bruto * meu * 0.225, 0.001));
    expect(k.at('2024-12-31').invested, closeTo(10000 - j.devolvido, 0.001));
  });

  test('resgate parcial diminui os juros; conferir o saldo não muda o cupom do Tesouro', () {
    const t = Titulo(id: 1, nome: 'T', produto: 'tesouro_pre', indexador: 'pre', taxa: 10, vencimento: '2035-01-01', juros: 'semestral');
    double cupom(List<Mov> m) => conta(t, [aplica('2024-01-02', 10000), ...m], c).jurosAte('2025-07-31').last.bruto;
    final cheio = cupom(const []);
    final vale = conta(t, [aplica('2024-01-02', 10000)], c).at('2025-03-10').gross;
    expect(cupom([Mov(2, 1, '2025-03-10', 'resgate', (vale * 50).round())]), closeTo(cheio / 2, 0.01));
    expect(cupom([Mov(2, 1, '2025-03-10', 'saldo', (vale * 90).round())]), closeTo(cheio, 0.01));
  });

  test('taxa menor que o cupom não faz o título valer menos que zero nem inventa prejuízo no imposto', () {
    const t = Titulo(id: 1, nome: 'T', produto: 'tesouro_ipca', indexador: 'ipca', taxa: 2, vencimento: '2030-08-15', juros: 'semestral');
    final x = conta(t, [aplica('2023-08-15', 10000)], c).at('2028-06-01');
    expect(x.gross, greaterThan(9000));
    expect(x.tax, greaterThanOrEqualTo(0));
  });

  Future<AppState> abre(Map<String, Object?> titulo, String data) async {
    final s = AppState(storage: MemoryStorage(), today: () => hoje);
    await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
    await s.create('Helena');
    expect(await s.run(() => s.store.createTitulo({'nome': 'T', 'instituicao': 'Banco Azul', ...titulo}, date: data, cents: 100000_00)), null);
    return s;
  }

  const cdb = {'produto': 'cdb', 'indexador': 'pre', 'taxa': 12, 'vencimento': '2030-01-10', 'juros': 'mensal'};

  test('grava, passa pela cópia, sai ao trocar o tipo, e só vale para quem pode pagar assim', () async {
    final s = await abre(cdb, '2026-01-12');
    await s.store.replaceAll(s.store.exportJson());
    await s.run(() async {});
    expect(s.data!.titulos.single.juros, 'mensal');
    final id = s.data!.titulos.single.id;
    for (final x in [
      {...cdb, 'nome': 'T', 'instituicao': 'Banco Azul', 'juros': 'anual'},
      {...cdb, 'nome': 'T', 'instituicao': 'Banco Azul', 'juros': null},
      {'nome': 'T', 'produto': 'tesouro_ipca', 'indexador': 'ipca', 'taxa': 6, 'vencimento': '2035-05-15', 'juros': 'mensal'},
      {'nome': 'T', 'produto': 'tesouro_selic', 'indexador': 'selic', 'vencimento': '2031-03-01', 'juros': 'semestral'},
    ]) {
      expect(await s.run(() => s.store.updateTitulo(id, x)), null);
      expect(s.data!.titulos.single.juros, isNull);
    }
  });

  test('renda: no CDB mensal cai tudo na conta; no resumo do ano, só os juros que já caíram', () async {
    final s = await abre(cdb, '2026-01-12');
    final w = s.carteira!, t = w.d.titulos.single;
    expect(w.rendaNaConta(), closeTo(w.rendaMensal(), w.rendaMensal() * 0.02));
    final (data, valor) = w.proximoJuros(t)!;
    expect(data, '2027-01-11'); // 10/01/2027 é domingo
    expect(valor, inInclusiveRange(600, 900));
    final (saques, alem) = w.calcs[t.id]!.saquesDoAno(2026, ate: hoje);
    expect((saques.length, alem), (11, 0.0));
    expect(w.earningsOfYear(2026), closeTo(saques.fold(0.0, (a, x) => a + x.bruto) + w.total().earnings, 0.01));
    // e num dia de juros ainda por vir, o ano não conta antes da hora
    final (cedo, _) = w.calcs[t.id]!.saquesDoAno(2026, ate: '2026-12-09');
    expect(cedo.length, 10);
  });

  test('CDB IPCA+: o próximo pagamento estimado não inclui a inflação, que só é paga no fim', () {
    const t = Titulo(id: 1, nome: 'CDB', produto: 'cdb', indexador: 'ipca', taxa: 6, vencimento: '2027-07-15', juros: 'semestral');
    final k = conta(t, [aplica('2024-01-15', 10000)], c);
    final real = math.pow(1.06, 1 / 12) - 1;
    final (data, valor) = k.proximoJuros('2025-01-20', real.toDouble())!;
    final pago = k.jurosAte(data).last;
    expect(pago.data, data);
    expect(valor, closeTo(pago.liquido, pago.liquido * 0.06));
  });

  test('avisos: os de hoje e os dos próximos dois anos, com valor perto do que é pago, e sem valor quando está escondido', () async {
    final s = await abre(cdb, '2026-01-12');
    final l = s.avisosDeJuros();
    expect(l.length, 24);
    expect((l.first['data'], l.first['nome']), ('2027-01-11', 'T'));
    expect(l.first['valor'], startsWith('R\$'));
    for (final (_, _, v) in s.carteira!.jurosParaAvisar()) {
      expect(v, inInclusiveRange(550, 1000));
    }
    discreet.value = true;
    addTearDown(() => discreet.value = false);
    expect(s.avisosDeJuros().every((x) => x['valor'] == null), isTrue);
    discreet.value = false;
    // no próprio dia, o pagamento de hoje continua na lista
    final h = await abre({...cdb, 'vencimento': '2030-01-22'}, '2026-01-12');
    expect(h.avisosDeJuros().first['data'], hoje);
    // sem juros no prazo, ou depois de apagar tudo, não há aviso
    expect((await abre({...cdb, 'juros': null}, '2026-01-12')).avisosDeJuros(), isEmpty);
    final chamadas = <MethodCall>[];
    final canal = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    canal.setMockMethodCallHandler(const MethodChannel('plantio/native'), (c) async {
      chamadas.add(c);
      return null;
    });
    addTearDown(() => canal.setMockMethodCallHandler(const MethodChannel('plantio/native'), null));
    await h.eraseAll();
    expect(chamadas.where((c) => c.method == 'setInterest').last.arguments, {'lista': isEmpty});
    expect(h.avisosDeJuros(), isEmpty);
  });

  test('comprovante: com juros semestrais é outro título do Tesouro', () {
    Comprovante ler(String t) => lerComprovante(t, hoje: hoje);
    final com = ler('Tesouro Prefixado com Juros Semestrais 2035\nValor aplicado R\$ 1.000,00'), sem = ler('Tesouro Prefixado 2035\nValor aplicado R\$ 1.000,00');
    expect((com.juros, com.ano, sem.juros), ('semestral', '2035', null));
    expect(ler('CDB Sofisa\nJuros: mensal').juros, 'mensal');
    expect(ler('CDB Sofisa\nTaxa de juros 12% a.a.').juros, isNull);
    const a = Titulo(id: 1, nome: 'A', produto: 'tesouro_pre', indexador: 'pre', taxa: 13, vencimento: '2035-01-01', juros: 'semestral');
    const b = Titulo(id: 2, nome: 'B', produto: 'tesouro_pre', indexador: 'pre', taxa: 13, vencimento: '2035-01-01');
    expect((mesmoTitulo(com, [a, b])?.id, mesmoTitulo(sem, [a, b])?.id), (1, 2));
  });

  testWidgets('a página do Tesouro mostra o que a pessoa aplicou, sem o ajuste do imposto', (t) async {
    final s = (await t.runAsync(() => abre({'produto': 'tesouro_ipca', 'indexador': 'ipca', 'taxa': 6, 'vencimento': '2035-05-15', 'juros': 'semestral'}, '2026-02-16')))!;
    final x = s.carteira!.snapOf(s.data!.titulos.single);
    expect(x.invested, lessThan(99900));
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: TituloPage(s, s.data!.titulos.single.id)));
    await t.pump();
    expect(find.text(money(100000)), findsOneWidget);
    expect(find.text(money(x.gross - 100000)), findsOneWidget);
  });

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    testWidgets('telas: cadastro, título e Renda (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre({...cdb, 'juros': null}, '2026-01-12')))!;
      final id = s.data!.titulos.single.id;
      Future<void> monta(Widget w) async {
        t.view.physicalSize = Size(largura, 5200);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: buildTheme(),
          builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: x!),
          home: w,
        ));
        await t.pump();
      }

      final antes = s.carteira!.total().gross;
      await monta(TituloPage(s, id));
      await t.tap(find.byTooltip('Editar título'));
      await t.pumpAndSettle();
      await t.tap(find.text('Todo mês'));
      await t.pumpAndSettle();
      expect(find.textContaining('calcula cada pagamento sozinho'), findsOneWidget);
      await t.tap(find.text('Salvar'));
      await t.pumpAndSettle();
      expect(s.data!.titulos.single.juros, 'mensal');
      expect(s.carteira!.total().gross, lessThan(antes - 9000));
      expect(find.text('Paga juros todo mês, na sua conta'), findsOneWidget);
      expect(find.text('Juros que já caíram na conta'), findsOneWidget);
      await monta(Scaffold(body: RendaPage(s)));
      expect(find.text('Cai na sua conta'), findsOneWidget);
      expect(find.text(money0(s.carteira!.rendaNaConta())), findsWidgets);
      expect(find.text('Próximos juros na conta'), findsOneWidget);
      expect(find.textContaining('não cai na sua conta'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
