// Cópia automática: a chave sem a senha, quando grava, o que acontece quando falha, e as telas.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantio/backup.dart';
import 'package:plantio/screens/ajustes.dart';
import 'package:plantio/screens/inicio.dart';
import 'package:plantio/state.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/theme.dart';

const canal = MethodChannel('plantio/native');

/// O Android de mentira: um arquivo e o que o cofre guarda.
class Celular {
  Map<String, Object?>? estado;
  Uint8List? arquivo;
  String? chave;
  int gravou = 0;
  bool desiste = false;
  String? erro; // código do erro ao gravar
  String onde = 'no Google Drive';
  bool local = false;

  Future<Object?> responde(MethodCall c) async {
    final a = c.arguments is Map ? c.arguments as Map : const {};
    switch (c.method) {
      case 'copiaEstado':
        return estado;
      case 'copiaChave':
        return chave;
      case 'copiaDesliga':
        estado = null;
        chave = null;
        return true;
      case 'copiaEscolhe':
        if (desiste) return null;
        return _grava(a);
      case 'copiaGrava':
        if (erro != null) {
          estado = {...estado!, 'falha_desde': estado!['falha_desde'] ?? a['dia'], 'perdida': erro == 'perdida'};
          throw PlatformException(code: erro!);
        }
        return _grava(a);
    }
    return null;
  }

  Map<String, Object?> _grava(Map a) {
    gravou++;
    arquivo = a['bytes'] as Uint8List;
    chave = a['chave'] as String? ?? chave;
    return estado = {'onde': onde, 'local': local, 'ultima': a['dia'], 'marca': a['marca'], 'falha_desde': null, 'perdida': false};
  }
}

void main() {
  final mensageiro = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late Celular cel;
  var hoje = '2026-12-22';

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
  setUp(() {
    hoje = '2026-12-22';
    cel = Celular();
    mensageiro.setMockMethodCallHandler(canal, cel.responde);
  });
  tearDown(() => mensageiro.setMockMethodCallHandler(canal, null));

  Future<AppState> abre({bool ligada = false}) async {
    final s = AppState(storage: MemoryStorage(), today: () => hoje);
    addTearDown(s.dispose);
    await s.open(bundledRates: File('assets/taxas.json').readAsStringSync());
    await s.create('Helena');
    await s.run(() => s.store.createTitulo({'nome': 'CDB', 'produto': 'cdb', 'indexador': 'cdi', 'taxa': 100, 'vencimento': '2030-01-10', 'instituicao': 'A'}, date: '2026-11-10', cents: 10000_00));
    if (ligada) {
      // a chave de verdade leva segundos: aqui, uma pronta
      cel.chave = ChaveCopia(List.filled(16, 1), List.filled(32, 2), Backup.iterations).texto();
      cel.estado = {'onde': cel.onde, 'local': cel.local, 'ultima': '2026-12-01', 'marca': 'velha', 'falha_desde': null, 'perdida': false};
      await s.carregaCopia();
    }
    return s;
  }

  test('a cópia feita com a chave abre com a senha, e a chave não mostra a senha', () async {
    final c = await Backup.chaveDe('joao de barro', rounds: 100000);
    final volta = ChaveCopia.deTexto(c.texto());
    expect(c.texto(), isNot(contains('barro')));
    final a = await Backup.encryptCom('{"oi":1}', volta), b = await Backup.encryptCom('{"oi":1}', volta);
    expect(a, isNot(b)); // número novo a cada gravação
    expect(await Backup.decrypt(a, 'joao de barro'), '{"oi":1}');
    await expectLater(Backup.decrypt(a, 'joao de barra'), throwsA(isA<BackupError>()));
    expect(await Backup.confere('joao de barro', volta), isTrue);
    expect(await Backup.confere('joao de barra', volta), isFalse);
    await expectLater(Backup.chaveDe('curta'), throwsA(isA<BackupError>()));
  });

  test('liga, grava só quando algo muda, troca a senha e restaura em outro celular', () async {
    final s = await abre();
    expect(s.copiaAuto, null);
    await s.gravaCopia();
    expect(cel.gravou, 0); // desligada
    cel.desiste = true;
    expect(await (await s.preparaCopia(password: 'senha boa 1'))(), isFalse);
    expect(s.copiaAuto, null);
    cel.desiste = false;
    expect(await (await s.preparaCopia(password: 'senha boa 1'))(), isTrue);
    expect((s.copiaAuto!.onde, s.copiaAuto!.ultima, cel.gravou), ('no Google Drive', hoje, 1));
    expect(utf8.decode(cel.arquivo!), isNot(contains('Helena')));
    await s.gravaCopia();
    expect(cel.gravou, 1); // nada mudou
    await s.run(() => s.store.updateMe(name: 'Helena Maria'));
    final v = s.store.versao;
    await s.gravaCopia();
    expect(cel.gravou, 2);
    expect(identical(v, s.store.versao), isTrue); // a cópia não atrapalha o Desfazer
    // trocar a senha no meio de uma gravação: vale a nova
    await s.run(() => s.store.updateMe(name: 'Helena M.'));
    await Future.wait([s.gravaCopia(), s.trocaSenhaDaCopia('senha nova 2')]);
    expect(await s.confereSenhaDaCopia('senha nova 2'), isTrue);
    expect(await s.confereSenhaDaCopia('senha boa 1'), isFalse);
    final outro = AppState(storage: MemoryStorage(), today: () => hoje);
    addTearDown(outro.dispose);
    await outro.open(bundledRates: File('assets/taxas.json').readAsStringSync());
    expect(await outro.restore(cel.arquivo!, 'senha boa 1'), isNotNull);
    expect(await outro.restore(cel.arquivo!, 'senha nova 2'), null);
    expect((outro.data!.pessoa.nome, outro.data!.titulos.single.nome), ('Helena M.', 'CDB'));
  });

  test('na abertura grava o que ficou para trás; mudanças seguidas viram uma cópia; apagar tudo não mexe no arquivo', () async {
    final s = await abre(ligada: true);
    expect(cel.gravou, 1);
    for (final n in ['A', 'B', 'C']) {
      await s.run(() => s.store.updateMe(name: n));
    }
    s.copiaPendente(); // foi para o fundo
    await Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return cel.gravou < 2;
    });
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect(cel.gravou, 2);
    final arquivo = cel.arquivo;
    await s.run(() => s.store.updateMe(name: 'D'));
    await s.eraseAll();
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect((s.copiaAuto, cel.estado, cel.chave), (null, null, null));
    expect(identical(arquivo, cel.arquivo), isTrue);
  });

  test('falha: tenta de novo, avisa depois de três dias ou na hora se o arquivo sumiu', () async {
    final s = await abre(ligada: true);
    cel.erro = 'copia';
    await s.run(() => s.store.updateMe(name: 'A'));
    await s.gravaCopia();
    expect(s.copiaAuto!.falhaDesde, '2026-12-22');
    expect((s.copiaAuto!.parou('2026-12-24'), s.copiaAuto!.parou('2026-12-25')), (false, true));
    cel.erro = null;
    await s.gravaCopia();
    expect((s.copiaAuto!.falhaDesde, s.copiaAuto!.parou('2026-12-25')), (null, false));
    cel.erro = 'perdida';
    await s.run(() => s.store.updateMe(name: 'B'));
    await s.gravaCopia();
    expect(s.copiaAuto!.parou(hoje), isTrue);
  });

  for (final (largura, letra) in [(400.0, 1.0), (320.0, 1.6)]) {
    Future<void> tela(WidgetTester t, AppState s, Widget Function() w) async {
      t.view.physicalSize = Size(largura, 6000);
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

    /// Deixa a conta da senha terminar (ela roda fora da tela).
    Future<void> espera(WidgetTester t, Finder f) async {
      for (var i = 0; i < 150 && f.evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.pump(const Duration(milliseconds: 400));
      expect(f, findsOneWidget);
    }

    testWidgets('Ajustes: liga com a senha e o lugar, confere a senha e desliga (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre()))!;
      await tela(t, s, () => AjustesPage(s));
      await t.tap(find.text('Cópia automática'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.enterText(find.widgetWithText(TextField, 'Senha'), 'senha boa 1');
      await t.enterText(find.widgetWithText(TextField, 'Repita a senha'), 'senha boa 1');
      await t.tap(find.text('Continuar'));
      await espera(t, find.text('Agora, escolha o lugar'));
      expect(t.takeException(), isNull);
      await t.tap(find.text('Escolher o lugar'));
      await espera(t, find.textContaining('Fica no Google Drive, atualizada em 22/12/2026'));
      expect(cel.gravou, 1);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Conferir a senha'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'outra senha');
      await t.tap(find.text('Conferir'));
      await espera(t, find.textContaining('Não é essa senha.'));
      await t.enterText(find.byType(TextField), 'senha boa 1');
      await t.tap(find.text('Conferir'));
      await espera(t, find.textContaining('Senha certa!'));
      expect(t.takeException(), isNull);
      await t.tap(find.text('Cópia automática'));
      await t.pumpAndSettle();
      await t.tap(find.text('Desligar'));
      await t.pumpAndSettle();
      expect((s.copiaAuto, cel.estado), (null, null));
      expect(cel.arquivo, isNotNull);
    });

    testWidgets('Início: convida, some quando está no Drive e avisa quando parou (tela $largura, letra $letra)', (t) async {
      final s = (await t.runAsync(() => abre()))!;
      await tela(t, s, () => InicioPage(s, goTo: (_) {}));
      expect(find.text('Ligar a cópia automática'), findsOneWidget);
      cel.local = true;
      cel.onde = 'neste celular';
      final l = (await t.runAsync(() => abre(ligada: true)))!;
      await tela(t, l, () => InicioPage(l, goTo: (_) {}));
      expect(find.text('Mudar para o Drive'), findsOneWidget);
      cel.local = false;
      final d = (await t.runAsync(() => abre(ligada: true)))!;
      await tela(t, d, () => InicioPage(d, goTo: (_) {}));
      expect(find.text('Guarde uma cópia dos seus dados'), findsNothing);
      expect(find.text('A cópia automática parou'), findsNothing);
      cel.erro = 'perdida';
      await t.runAsync(() async {
        await d.run(() => d.store.updateMe(name: 'B'));
        await d.gravaCopia();
      });
      await t.pumpAndSettle();
      expect(find.text('A cópia automática parou'), findsOneWidget);
      expect(t.takeException(), isNull);
      cel.erro = null;
      await t.tap(find.text('Escolher o lugar'));
      await espera(t, find.text('Agora, escolha o lugar'));
      await t.tap(find.text('Escolher o lugar').last);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pumpAndSettle();
      expect(find.text('A cópia automática parou'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
