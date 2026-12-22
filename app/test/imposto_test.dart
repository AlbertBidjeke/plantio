// Resumo do Imposto de Renda: custo em 31/12, rendimento só do que foi resgatado, isentos separados, avisos e a tela.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/format.dart';
import 'package:plantio/imposto.dart';
import 'package:plantio/relatorio.dart';
import 'package:plantio/relatorio_pdf.dart';
import 'package:plantio/screens/renda_page.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/theme.dart';

Future<AppState> abre(String hoje, Future<void> Function(AppState s) monta) async {
  final s = AppState(storage: MemoryStorage(), today: () => hoje);
  await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
  await s.create('Helena');
  await s.run(() => monta(s));
  return s;
}

Future<int> cdb(AppState s, String nome, String data, int cents, {String banco = 'Banco Azul', String? venc}) =>
    s.store.createTitulo({'nome': nome, 'produto': 'cdb', 'indexador': 'pre', 'taxa': 12, 'instituicao': banco, 'vencimento': venc}, date: data, cents: cents);

Secao parte(Relatorio r, String titulo) => r.secoes.firstWhere((s) => s.titulo == titulo);

/// "R$ 1.234,56" -> 1234.56
double reais(String s) => parseCents(s.replaceAll('\u00A0', ' '))! / 100;

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    // a letra padrão dos testes é bem mais larga que a do celular
    for (final familia in ['Roboto', 'serif']) {
      final f = FontLoader(familia);
      for (final x in ['Regular', 'Bold']) {
        f.addFont(File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-$x.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await f.load();
    }
  });
  tearDown(() => discreet.value = false);

  test('metade resgatada: metade do custo fica, e só o rendimento dela conta, já sem o imposto', () async {
    late double valia;
    final s = await abre('2026-12-22', (s) async => cdb(s, 'CDB', '2024-01-10', 10000_00));
    final t = s.data!.titulos.single;
    valia = s.carteira!.snapOf(t, '2026-06-10').gross;
    await s.run(() => s.store.addMov(t.id, type: 'resgate', date: '2026-06-10', cents: (valia / 2 * 100).round()));
    final r = resumoIr(s.carteira!, 2026);
    final b = parte(r, 'Bens e Direitos');
    expect(b.colunas.sublist(3), ['31/12/2025', 'Hoje']);
    expect(b.linhas.single.sublist(0, 3), ['CDB', 'Banco Azul', '04 / 02']);
    expect(reais(b.linhas.single[3]), 10000);
    expect(reais(b.linhas.single[4]), closeTo(5000, 0.02));
    final y = parte(r, 'Rendimentos').linhas.single;
    expect(y.sublist(0, 3), ['Banco Azul', 'Tributação exclusiva', '06']);
    expect(reais(y[3]), closeTo((valia - 10000) / 2 * 0.85, 0.02)); // mais de 2 anos: 15%
    // no ano anterior nada foi resgatado
    final r25 = resumoIr(s.carteira!, 2025);
    expect(parte(r25, 'Bens e Direitos').colunas.last, '31/12/2025');
    expect(parte(r25, 'Rendimentos').linhas.single.single, contains('Nenhum resgate'));
    expect(r25.secoes.any((x) => x.titulo == 'Para conferir'), isFalse);
  });

  test('isentos separados; aplicado e resgatado no mesmo ano não vira bem; bancos não se misturam', () async {
    final s = await abre('2026-12-22', (s) async {
      final lci = await s.store.createTitulo({'nome': 'LCI', 'produto': 'lci_lca', 'indexador': 'pre', 'taxa': 10, 'instituicao': 'Banco Verde'}, date: '2025-02-03', cents: 5000_00);
      await s.store.addMov(lci, type: 'resgate', date: '2026-03-03', cents: 2000_00);
      final curto = await cdb(s, 'CDB curto', '2026-02-02', 1000_00, banco: 'Banco Rosa');
      await s.store.addMov(curto, type: 'saldo', date: '2026-08-03', cents: 0);
    });
    final r = resumoIr(s.carteira!, 2026);
    expect([for (final l in parte(r, 'Bens e Direitos').linhas) (l[0], l[2])], [('LCI', '04 / 03')]);
    expect([for (final l in parte(r, 'Rendimentos').linhas) (l[0], l[1], l[2])], [('Banco Rosa', 'Tributação exclusiva', '06'), ('Banco Verde', 'Isentos', '12')]);
    expect(parte(r, 'Para conferir').linhas.single.single, contains('encerrado com saldo zero'));
  });

  test('LCI nova paga 5% e não ganha um código inventado', () async {
    final s = await abre('2028-12-20', (s) async {
      final id = await s.store.createTitulo({'nome': 'LCI', 'produto': 'lci_lca', 'indexador': 'pre', 'taxa': 10}, date: '2027-02-03', cents: 5000_00);
      await s.store.addMov(id, type: 'resgate', date: '2028-02-03', cents: 2000_00);
    });
    final r = resumoIr(s.carteira!, 2028);
    expect(parte(r, 'Bens e Direitos').linhas.single[2], semCodigo);
    expect(parte(r, 'Rendimentos').linhas.single.sublist(1, 3), ['LCI/LCA com 5% de imposto', semCodigo]);
  });

  test('avisos: resgate acima do estimado entra no rendimento, e vencido sem resgate não', () async {
    final s = await abre('2026-12-22', (s) async {
      final a = await cdb(s, 'CDB A', '2026-01-05', 1000_00);
      await s.store.addMov(a, type: 'resgate', date: '2026-07-06', cents: 1500_00);
      await cdb(s, 'CDB B', '2025-01-06', 1000_00, venc: '2026-02-02');
    });
    final r = resumoIr(s.carteira!, 2026);
    // 500 de rendimento, 182 dias: 20% de imposto
    expect(reais(parte(r, 'Rendimentos').linhas.single[3]), closeTo(400, 0.02));
    final avisos = [for (final l in parte(r, 'Para conferir').linhas) l.single];
    expect(avisos.length, 2);
    expect(avisos[0], allOf(startsWith('CDB A'), contains('passou em')));
    expect(avisos[1], allOf(startsWith('CDB B'), contains('sem resgate registrado')));
  });

  test('ano sugerido: até junho, o que passou; PDF sai; esconder valores vale só na tela', () async {
    Future<void> um(AppState s) async => cdb(s, 'CDB', '2025-01-06', 1000_00);
    final marco = await abre('2027-03-10', um), dez = await abre('2026-12-22', um);
    expect((anoSugerido(marco.data!), anoSugerido(dez.data!)), (2026, 2026));
    expect(anosDoIr(marco.data!), [2027, 2026, 2025]);
    final novo = await abre('2027-03-10', (s) async => cdb(s, 'CDB', '2027-01-06', 1000_00));
    expect(anoSugerido(novo.data!), 2027);
    discreet.value = true;
    expect(parte(resumoIr(dez.carteira!, 2026), 'Bens e Direitos').linhas.single[3], contains('1.000,00'));
    expect(parte(resumoIr(dez.carteira!, 2026, tela: true), 'Bens e Direitos').linhas.single[3], contains('••••'));
    final bytes = await relatorioPdf(resumoIr(dez.carteira!, 2026));
    final saida = Platform.environment['PLANTIO_PDF_IR'];
    if (saida != null) File(saida).writeAsBytesSync(bytes);
    expect(bytes.length, greaterThan(1000));
  });

  for (final (largura, letra) in [(360.0, 1.0), (320.0, 1.6)]) {
    testWidgets('tela: abre pela Renda, troca o ano e guarda em PDF (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre('2026-12-22', (s) async {
            final id = await cdb(s, 'CDB Azul', '2025-01-06', 1000_00);
            await s.store.addMov(id, type: 'resgate', date: '2026-07-06', cents: 500_00);
          })))!;
      const canal = MethodChannel('plantio/native');
      String? enviado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (c) async {
        if (c.method == 'shareFile') enviado = (c.arguments as Map)['nome'] as String;
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      t.view.physicalSize = Size(largura, 4200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(letra)), child: w!),
        home: Scaffold(body: RendaPage(s)),
      ));
      await t.pump();
      await t.scrollUntilVisible(find.text('Resumo para o Imposto de Renda'), 300);
      await t.ensureVisible(find.text('Resumo para o Imposto de Renda'));
      await t.pumpAndSettle();
      await t.tap(find.text('Resumo para o Imposto de Renda'));
      await t.pumpAndSettle();
      expect(find.text('Código: 06'), findsOneWidget);
      await t.tap(find.byType(DropdownButtonFormField<int>));
      await t.pumpAndSettle();
      await t.tap(find.text('2025 (declaração de 2026)').last);
      await t.pumpAndSettle();
      expect(find.textContaining('Nenhum resgate com rendimento registrado em 2025'), findsOneWidget);
      await t.runAsync(() async {
        await t.tap(find.text('Guardar em PDF'));
        for (var i = 0; i < 100 && enviado == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await t.pumpAndSettle();
      expect(enviado, 'Plantio-imposto-de-renda-2025.pdf');
      expect(t.takeException(), isNull);
    });
  }
}
