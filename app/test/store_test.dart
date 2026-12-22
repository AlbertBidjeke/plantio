// As regras que antes o servidor conferia, agora no celular: validação, um título nunca sem aplicação,
// metas apagadas soltam os títulos, arquivo estragado não apaga nada, cópia com senha.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plantio/backup.dart';
import 'package:plantio/conferencia.dart';
import 'package:plantio/model.dart';
import 'package:plantio/rates.dart';
import 'package:plantio/storage.dart';
import 'package:plantio/store.dart';

const hoje = '2026-12-20';
Map<String, Object?> cdb([Map<String, Object?> extra = const {}]) =>
    {'nome': 'CDB Banco Azul', 'produto': 'cdb', 'indexador': 'cdi', 'taxa': 110, 'instituicao': 'Banco Azul', 'vencimento': '2028-01-10', ...extra};

Future<Store> novo([MemoryStorage? mem]) async {
  final s = Store(mem ?? MemoryStorage(), today: () => hoje);
  await s.open();
  await s.create('Helena');
  return s;
}

void main() {
  test('primeira vez: vazio; depois de criar, o arquivo existe e reabre igual', () async {
    final mem = MemoryStorage();
    final s = Store(mem, today: () => hoje);
    expect(await s.open(), StoreStatus.empty);
    await s.create('  Helena  ');
    final id = await s.createTitulo(cdb(), date: '2026-01-05', cents: 10000_00, balanceCents: 10900_00, balanceDate: hoje);
    final s2 = Store(mem, today: () => hoje);
    expect(await s2.open(), StoreStatus.ok);
    final d = s2.toAppData(selic: const [], ipca: const {});
    expect(d.pessoa.nome, 'Helena');
    expect(d.titulos.single.id, id);
    expect(d.titulos.single.taxa, 110);
    expect(d.movs.map((m) => m.tipo), ['aplicacao', 'saldo']);
  });

  test('primeiro acesso: nome, objetivo, renda e metas entram de uma vez', () async {
    final mem = MemoryStorage();
    final s = Store(mem, today: () => hoje);
    await s.open();
    // meta com prazo no passado: nada é gravado
    await expectLater(s.create('Helena', objetivo: 'ambos', metas: [(nome: 'Velha', cents: 1000_00, prazo: '2025-01')]), throwsA(isA<StoreError>()));
    expect(s.hasProfile, isFalse);
    await expectLater(s.create('Helena', objetivo: 'qualquer'), throwsA(isA<StoreError>()));
    await s.create('Helena', targetCents: 8000_00, objetivo: 'metas', metas: [
      (nome: 'Viagem a Portugal', cents: 30000_00, prazo: '2028-09'),
      (nome: 'Reforma', cents: 35000_00, prazo: null),
    ]);
    final s2 = Store(mem, today: () => hoje);
    await s2.open();
    final d = s2.toAppData(selic: const [], ipca: const {});
    expect(d.pessoa.objetivo, 'metas');
    expect(d.pessoa.rendaAlvoCents, 8000_00);
    expect(d.metas.map((m) => m.nome), ['Viagem a Portugal', 'Reforma']);
    // o próximo id não repete o das metas
    final id = await s2.createTitulo(cdb({'meta_id': d.metas.first.id}), date: '2026-01-05', cents: 100_00);
    expect(id, greaterThan(d.metas.last.id));
    // o objetivo muda nos ajustes e passa pela cópia
    await s2.updateMe(objetivo: 'renda');
    final copia = await novo();
    await copia.replaceAll(s2.exportJson());
    expect(copia.toAppData(selic: const [], ipca: const {}).pessoa.objetivo, 'renda');
  });

  test('Tesouro Reserva rende Selic e não pede vencimento; poupança antiga continua lida', () async {
    final s = await novo();
    final id = await s.createTitulo({'nome': 'Tesouro Reserva', 'produto': 'tesouro_reserva', 'indexador': 'selic'}, date: '2026-06-01', cents: 5000_00);
    final t = s.toAppData(selic: const [], ipca: const {}).titulos.firstWhere((t) => t.id == id);
    expect(t.vencimento, isNull);
    expect(t.tesouro, isTrue);
    expect(t.temFgc, isFalse);
    expect(t.tabelaRegressiva, isTrue);
    await expectLater(s.createTitulo({'nome': 'X', 'produto': 'tesouro_reserva', 'indexador': 'cdi', 'taxa': 100}, date: '2026-06-01', cents: 100_00),
        throwsA(isA<StoreError>()));
    // quem já tinha poupança (cópia antiga) não perde o registro
    await s.createTitulo({'nome': 'Poupança', 'produto': 'poupanca', 'indexador': 'poupanca'}, date: '2026-06-01', cents: 100_00);
    expect(s.toAppData(selic: const [], ipca: const {}).titulos.length, 2);
  });

  test('valor suspeito de versão antiga: corrige ou confirma, e não pergunta de novo', () async {
    final s = await novo();
    await s.createTitulo({'nome': 'Reserva', 'produto': 'tesouro_reserva', 'indexador': 'selic'}, date: '2026-06-01', cents: 2_00);
    await s.createTitulo({'nome': 'Selic', 'produto': 'tesouro_selic'}, date: '2026-06-02', cents: 20_00);
    await s.saveMeta(name: 'Viagem', targetCents: 30_00);
    AppData ler(Store x) => x.toAppData(selic: const [], ipca: const {});
    // digitado agora: já passou pela conferência
    expect(valoresSuspeitos(ler(s)), isEmpty);
    // dados de uma versão antiga: sem a marca, e com o prazo da meta já vencido
    final velho = jsonDecode(s.exportJson()) as Map<String, dynamic>;
    for (final m in [...velho['movimentos'] as List, ...velho['metas'] as List]) {
      (m as Map).remove('conferido');
    }
    ((velho['metas'] as List).first as Map)['prazo'] = '2026-01';
    await s.replaceAll(jsonEncode(velho));
    final achados = valoresSuspeitos(ler(s));
    expect(achados.length, 3);
    final selic = achados.firstWhere((x) => x.mov?.cents == 20_00), reserva = achados.firstWhere((x) => x.mov?.cents == 2_00), meta = achados.firstWhere((x) => x.meta != null);
    await s.confereValor(movId: reserva.mov!.id, cents: reserva.sugestao);
    await s.confereValor(movId: selic.mov!.id); // R$ 20,00 está certo
    await s.confereValor(metaId: meta.meta!.id, cents: meta.sugestao);
    // vale também depois de uma cópia
    final outro = Store(MemoryStorage(), today: () => hoje);
    await outro.replaceAll(s.exportJson());
    for (final x in [s, outro]) {
      final d = ler(x);
      expect(valoresSuspeitos(d), isEmpty);
      expect(d.movs.map((m) => m.cents), [2000_00, 20_00]);
      expect((d.metas.single.alvoCents, d.metas.single.prazo), (30000_00, '2026-01'));
    }
    await expectLater(s.confereValor(movId: 999), throwsA(isA<StoreError>()));
  });

  test('LCI emitida até 2026: a marca é guardada, vai na cópia e pode ser tirada', () async {
    final s = await novo();
    Map<String, Object?> lci(bool antiga) => cdb({'produto': 'lci_lca', 'taxa': 92, 'emissao_antiga': antiga});
    final id = await s.createTitulo(lci(true), date: '2026-01-05', cents: 1000_00);
    bool marca(Store x) => x.toAppData(selic: const [], ipca: const {}).titulo(x == s ? id : x.toAppData(selic: const [], ipca: const {}).titulos.single.id)!.emissaoAntiga;
    expect(marca(s), isTrue);
    final outro = Store(MemoryStorage(), today: () => hoje);
    await outro.replaceAll(s.exportJson());
    expect(marca(outro), isTrue);
    await s.updateTitulo(id, lci(false));
    expect(marca(s), isFalse);
    // num CDB a marca não existe
    await s.updateTitulo(id, cdb({'emissao_antiga': true}));
    expect(marca(s), isFalse);
  });

  test('desfazer: volta a última mudança, também no arquivo; se algo mudou depois, não desfaz', () async {
    final mem = MemoryStorage();
    final s = await novo(mem);
    final meta = await s.saveMeta(name: 'Viagem', targetCents: 30000_00);
    final id = await s.createTitulo(cdb({'meta_id': meta}), date: '2026-01-05', cents: 1000_00);
    AppData ler(Store x) => x.toAppData(selic: const [], ipca: const {});
    final antes = s.exportJson();
    // título com todo o histórico
    await s.deleteTitulo(id);
    expect(ler(s).titulos, isEmpty);
    await s.desfazer(s.versao);
    expect(s.exportJson(), antes);
    final reaberto = Store(mem, today: () => hoje);
    await reaberto.open();
    expect(ler(reaberto).movs.single.cents, 1000_00);
    // meta: o título volta a apontar para ela
    await s.deleteMeta(meta!);
    expect(ler(s).titulos.single.metaId, isNull);
    await s.desfazer(s.versao);
    expect(ler(s).titulos.single.metaId, meta);
    // não desfaz duas vezes
    await expectLater(s.desfazer(s.versao), throwsA(isA<StoreError>()));
    // outra mudança no meio: não leva o aporte novo junto
    await s.editMov(ler(s).movs.single.id, type: 'aplicacao', date: '2026-01-05', cents: 9_00);
    final marca = s.versao;
    await s.addMov(id, type: 'aplicacao', date: '2026-02-05', cents: 500_00);
    await expectLater(s.desfazer(marca), throwsA(isA<StoreError>()));
    expect(ler(s).movs.map((m) => m.cents), [9_00, 500_00]);
    // depois de restaurar uma cópia, não volta para os dados de antes dela
    await s.replaceAll(antes);
    await expectLater(s.desfazer(s.versao), throwsA(isA<StoreError>()));
  });

  test('confere tipo, indexador, taxa e datas', () async {
    final s = await novo();
    Future<void> falha(Map<String, Object?> t, {String date = '2026-01-05', int cents = 100}) =>
        expectLater(s.createTitulo(t, date: date, cents: cents), throwsA(isA<StoreError>()));
    await falha(cdb({'produto': 'acoes'}));
    await falha(cdb({'indexador': 'selic'}));
    await falha(cdb({'taxa': 0}));
    await falha(cdb({'taxa': 999}));
    await falha(cdb({'vencimento': '2026-02-30'}));
    await falha(cdb({'nome': ''}));
    await falha(cdb({'meta_id': 999}));
    await falha(cdb(), date: '2026-12-21'); // futuro
    await falha(cdb(), date: '1999-12-31');
    await falha(cdb(), cents: 0);
    final sel = await s.createTitulo({'nome': 'Tesouro Selic', 'produto': 'tesouro_selic'}, date: hoje, cents: 100);
    final t = s.toAppData(selic: const [], ipca: const {}).titulo(sel)!;
    expect(t.indexador, 'selic');
    expect(t.taxa, 0);
    expect(s.toAppData(selic: const [], ipca: const {}).titulos.length, 1, reason: 'nada das tentativas erradas foi gravado');
  });

  test('a única aplicação não sai sozinha; resgate e saldo entram e saem', () async {
    final s = await novo();
    final id = await s.createTitulo(cdb(), date: '2026-01-05', cents: 10000_00);
    final aplic = s.toAppData(selic: const [], ipca: const {}).movs.single.id;
    expect(() => s.deleteMov(aplic), throwsA(isA<StoreError>()));
    expect(() => s.editMov(aplic, type: 'resgate', date: '2026-01-05', cents: 100), throwsA(isA<StoreError>()));
    await s.addMov(id, type: 'resgate', date: '2026-06-01', cents: 1000_00);
    var movs = s.toAppData(selic: const [], ipca: const {}).movs;
    final resg = movs.firstWhere((m) => m.tipo == 'resgate').id;
    await s.editMov(resg, type: 'resgate', date: '2026-06-01', cents: 1500_00);
    expect(s.toAppData(selic: const [], ipca: const {}).movs.firstWhere((m) => m.id == resg).cents, 1500_00);
    await s.deleteMov(resg);
    await s.addMov(id, type: 'aplicacao', date: '2026-07-01', cents: 500_00);
    movs = s.toAppData(selic: const [], ipca: const {}).movs;
    await s.deleteMov(aplic); // agora há outra aplicação
    await s.deleteTitulo(id);
    final d = s.toAppData(selic: const [], ipca: const {});
    expect(d.titulos, isEmpty);
    expect(d.movs, isEmpty, reason: 'os registros saem junto com o título');
  });

  test('meta apagada solta os títulos, que continuam; limites', () async {
    final s = await novo();
    final meta = await s.saveMeta(name: 'Viagem', targetCents: 30000_00, deadline: '2027-09');
    final id = await s.createTitulo(cdb({'meta_id': meta}), date: '2026-01-05', cents: 100);
    expect(s.toAppData(selic: const [], ipca: const {}).titulo(id)!.metaId, meta);
    await s.deleteMeta(meta!);
    final d = s.toAppData(selic: const [], ipca: const {});
    expect(d.metas, isEmpty);
    expect(d.titulo(id)!.metaId, isNull);
    expect(() => s.saveMeta(name: 'Velha', targetCents: 100_00, deadline: '2026-11'), throwsA(isA<StoreError>()), reason: 'prazo no passado');
  });

  test('ajustes: renda desejada e dia do lembrete', () async {
    final s = await novo();
    await s.updateMe(targetCents: 8000_00, reminderDay: 10, reminderOn: false, name: 'Helena Souza');
    final p = s.toAppData(selic: const [], ipca: const {}).pessoa;
    expect([p.nome, p.rendaAlvoCents, p.diaLembrete, p.lembreteAtivo], ['Helena Souza', 8000_00, 10, false]);
    expect(() => s.updateMe(reminderDay: 31), throwsA(isA<StoreError>()));
    expect(() => s.updateMe(targetCents: 1), throwsA(isA<StoreError>()));
  });

  test('arquivo estragado: volta pela cópia do dia; sem ela, não apaga nada', () async {
    final mem = MemoryStorage();
    final s = await novo(mem);
    await s.createTitulo(cdb(), date: '2026-01-05', cents: 100);
    // o dia seguinte guarda a cópia do dia antes de gravar
    final amanha = Store(mem, today: () => '2026-12-21');
    await amanha.open();
    await amanha.updateMe(name: 'Helena S');
    mem.files[Store.file] = '{"plantio": 1, "pess'; // desligou no meio (não deveria acontecer, mas...)
    final s2 = Store(mem, today: () => '2026-12-21');
    expect(await s2.open(), StoreStatus.ok);
    expect(s2.toAppData(selic: const [], ipca: const {}).titulos.length, 1);

    mem.files[Store.file] = 'lixo';
    mem.files[Store.dayCopy] = 'lixo também';
    final s3 = Store(mem, today: () => hoje);
    expect(await s3.open(), StoreStatus.broken);
    expect(s3.hasProfile, isFalse);
    expect(mem.files[Store.file], 'lixo', reason: 'nada foi apagado');
    await s3.create('Recomeço');
    expect(mem.files[Store.broken], 'lixo', reason: 'o arquivo estragado fica guardado à parte');
  });

  test('cópia com senha: volta igual; senha errada, arquivo alterado e lixo são recusados', () async {
    final s = await novo();
    final meta = await s.saveMeta(name: 'Viagem', targetCents: 30000_00, deadline: '2027-09');
    await s.createTitulo(cdb({'meta_id': meta}), date: '2026-01-05', cents: 10000_00, balanceCents: 10500_00, balanceDate: hoje);
    final bytes = await Backup.encrypt(s.exportJson(), 'minha senha 123', rounds: 100000);
    expect(utf8.decode(bytes).contains('Banco Azul'), isFalse, reason: 'nada legível no arquivo');

    final outro = Store(MemoryStorage(), today: () => hoje);
    await outro.open();
    await outro.replaceAll(await Backup.decrypt(bytes, 'minha senha 123'));
    final d = outro.toAppData(selic: const [], ipca: const {});
    expect(d.titulos.single.nome, 'CDB Banco Azul');
    expect(d.titulos.single.metaId, meta);
    expect(d.movs.length, 2);
    // ids novos não colidem com os da cópia
    final novoId = await outro.saveMeta(name: 'Outra', targetCents: 100_00);
    expect({...d.metas.map((m) => m.id), ...d.titulos.map((t) => t.id), ...d.movs.map((m) => m.id)}.contains(novoId), isFalse);

    await expectLater(Backup.decrypt(bytes, 'senha errada'), throwsA(isA<BackupError>()));
    final j = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final dados = base64Decode(j['dados'] as String)..[0] ^= 1;
    j['dados'] = base64Encode(dados);
    await expectLater(Backup.decrypt(utf8.encode(jsonEncode(j)), 'minha senha 123'), throwsA(isA<BackupError>()));
    await expectLater(Backup.decrypt(utf8.encode('não é cópia'), 'x'), throwsA(isA<BackupError>()));
    expect(() => Backup.encrypt('{}', 'curta'), throwsA(isA<BackupError>()));
  });

  test('cópia com dados impossíveis não entra (e nada muda)', () async {
    final s = await novo();
    await s.createTitulo(cdb(), date: '2026-01-05', cents: 100);
    final antes = s.exportJson();
    final ruim = jsonDecode(antes) as Map<String, dynamic>;
    (ruim['movimentos'] as List).clear(); // título sem aplicação
    expect(() => s.replaceAll(jsonEncode(ruim)), throwsA(isA<StoreError>()));
    final futura = jsonDecode(antes) as Map<String, dynamic>..['plantio'] = 99;
    expect(() => s.replaceAll(jsonEncode(futura)), throwsA(isA<StoreError>()));
    final repetido = jsonDecode(antes) as Map<String, dynamic>;
    (repetido['movimentos'] as List).first['id'] = (repetido['titulos'] as List).first['id'];
    expect(() => s.replaceAll(jsonEncode(repetido)), throwsA(isA<StoreError>()));
    expect(() => s.replaceAll('{"x":'), throwsA(isA<StoreError>()));
    expect(s.exportJson(), antes);
  });

  group('taxas', () {
    test('dias úteis sem Selic publicada ficam estimados com a última taxa', () {
      final book = RateBook({'2026-12-17': 0.05, '2026-12-18': 0.051}, {});
      final dias = book.selicDays(from: '2026-12-17', today: '2026-12-22');
      expect(dias.map((d) => d.date), ['2026-12-17', '2026-12-18', '2026-12-21', '2026-12-22']);
      expect(dias.map((d) => d.estimated), [false, false, true, true]);
      expect(dias.last.rate, 0.051);
      expect(book.needsSelic('2026-12-21'), isFalse, reason: 'segunda: a Selic de sexta já está');
      expect(book.needsSelic('2026-12-22'), isTrue);
    });

    test('busca só o que falta, tenta de novo depois de um 304, e não insiste a cada abertura', () async {
      final pedidos = <Uri>[];
      final client = MockClient((req) async {
        pedidos.add(req.url);
        if (req.url.host == 'api.bcb.gov.br') {
          if (req.url.queryParameters['dataFinal'] == '22/12/2026') return http.Response('', 304);
          return http.Response('[{"data":"21/12/2026","valor":"0.052"}]', 200);
        }
        return http.Response(jsonEncode([
          {'resultados': [{'series': [{'serie': {'202611': '0.18', '202610': 'x'}}]}]}
        ]), 200);
      });
      final book = RateBook({'2026-12-18': 0.051}, {'2026-10': 0.09});
      final f = RateFetcher(client);
      final agora = DateTime.utc(2026, 12, 22, 15);
      expect(await f.refresh(book, today: '2026-12-22', now: agora), isTrue);
      expect(book.selic['2026-12-21'], 0.052);
      expect(book.ipca['2026-11'], 0.18);
      expect(pedidos.first.queryParameters['dataInicial'], '19/12/2026');
      final n = pedidos.length;
      expect(await f.refresh(book, today: '2026-12-22', now: agora.add(const Duration(hours: 1))), isFalse);
      expect(pedidos.length, n, reason: 'uma hora depois não pede de novo');
    });

    test('sem internet: não muda nada e não quebra', () async {
      final book = RateBook({'2026-12-18': 0.051}, {});
      final f = RateFetcher(MockClient((_) async => throw Exception('sem rede')));
      expect(await f.refresh(book, today: '2026-12-22'), isFalse);
      expect(book.selic.length, 1);
    });
  });
}
