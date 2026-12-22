// Os dados da pessoa, guardados só neste celular: título, aplicações, resgates, saldos e metas.
// Nenhum servidor recebe esses valores. As regras de antes (do servidor) continuam valendo aqui:
// tudo é conferido antes de gravar, e um título nunca fica sem aplicação.

import 'dart:convert';

import 'aprendizado.dart';
import 'dates.dart';
import 'model.dart';
import 'storage.dart';

class StoreError implements Exception {
  final String message;
  const StoreError(this.message);
  @override
  String toString() => message;
}

enum StoreStatus { empty, ok, broken }

/// Que indexador cada produto aceita (o primeiro é o padrão). Igual a [indexadoresDe] do model.
const _tiposMov = ['aplicacao', 'resgate', 'saldo'];

class Store {
  static const file = 'plantio.json';
  static const dayCopy = 'plantio.copia-do-dia.json'; // o arquivo como estava no começo do dia
  static const broken = 'plantio.estragado.json'; // guardado antes de começar do zero, nunca apagado sozinho
  static const schema = 1;
  static const maxTotal = 10000000000; // R$ 100 milhões
  static const maxTitulos = 300, maxMovs = 5000, maxMetas = 50, maxAniversarios = 100;

  final Storage storage;
  final String Function() today;
  Store(this.storage, {String Function()? today}) : today = today ?? todayBr;

  Map<String, dynamic>? _db;
  Map<String, dynamic>? _anterior; // como estava antes da última mudança (só na memória), para o Desfazer
  String? _brokenText;
  String? _copiedDay;
  StoreStatus status = StoreStatus.empty;

  bool get hasProfile => _db != null;
  String? get lastCopy => _db?['ultima_copia'] as String?;

  /// Lê o arquivo do celular. Se estiver estragado, tenta a cópia do começo do dia; se nada servir,
  /// fica em [StoreStatus.broken] sem apagar nada (a pessoa pode restaurar uma cópia).
  Future<StoreStatus> open() async {
    final main = await storage.read(file);
    if (main == null) {
      _db = null;
      return status = StoreStatus.empty;
    }
    for (final text in [main, await storage.read(dayCopy)]) {
      if (text == null) continue;
      try {
        _db = clean(jsonDecode(text), keepIds: true);
        if (!identical(text, main)) await _write(_db!); // voltou pela cópia do dia: o arquivo principal fica bom de novo
        return status = StoreStatus.ok;
      } catch (_) {/* tenta a próxima */}
    }
    _brokenText = main;
    _db = null;
    return status = StoreStatus.broken;
  }

  /// Primeira vez neste celular: o nome, o objetivo, a renda que quer e as primeiras metas, gravados de uma vez.
  Future<void> create(String name, {int targetCents = 500000, int? totalCents, int outrasCents = 0, String? objetivo, List<NovaMeta> metas = const []}) async {
    final pessoa = {
      'id': 1,
      'nome': _texto(name, 1, 40, 'nome'),
      'renda_alvo_centavos': _inteiro(targetCents, 10000, 100000000, 'renda'),
      'dia_lembrete': 5,
      'lembrete_ativo': true,
      'objetivo': _objetivo(objetivo),
      'plano_desde': today().substring(0, 7),
      if (totalCents != null) 'total_alvo_centavos': _inteiro(totalCents, Pessoa.minTotal, maxTotal, 'total'),
      if (totalCents == null && outrasCents > 0) 'outras_rendas_centavos': _inteiro(outrasCents, 0, 100000000, 'outras rendas'),
    };
    if (metas.length > maxMetas) throw const StoreError('Limite de metas atingido');
    var proximo = 1;
    final listaMetas = <Map<String, dynamic>>[];
    for (final m in metas) {
      final prazo = _prazo(m.prazo);
      if (prazo != null && prazo.compareTo(today().substring(0, 7)) < 0) throw StoreError('O prazo de "${m.nome}" já passou');
      listaMetas.add({'id': proximo++, 'nome': _texto(m.nome, 1, 60, 'nome da meta'), 'alvo_centavos': _inteiro(m.cents, 100, 10000000000, 'valor da meta'), 'prazo': prazo, 'conferido': true});
    }
    if (status == StoreStatus.broken && _brokenText != null) await storage.write(broken, _brokenText!);
    final db = <String, dynamic>{
      'plantio': schema,
      'pessoa': pessoa,
      'titulos': <Map<String, dynamic>>[],
      'movimentos': <Map<String, dynamic>>[],
      'metas': listaMetas,
      'proximo_id': proximo,
      'ultima_copia': null,
    };
    await _write(db);
    _db = db;
    status = StoreStatus.ok;
  }

  /// Tudo o que as telas precisam, mais a Selic e o IPCA.
  AppData toAppData({required List<SelicDay> selic, required Map<String, double> ipca}) {
    final db = _need();
    final movs = [for (final m in db['movimentos'] as List) Mov.fromJson(m as Map<String, dynamic>)]
      ..sort((a, b) => a.data != b.data ? a.data.compareTo(b.data) : a.id.compareTo(b.id));
    return AppData(
      hoje: today(),
      pessoa: Pessoa.fromJson(db['pessoa'] as Map<String, dynamic>),
      titulos: [for (final t in db['titulos'] as List) Titulo.fromJson(t as Map<String, dynamic>)],
      movs: movs,
      metas: [for (final m in db['metas'] as List) Meta.fromJson(m as Map<String, dynamic>)],
      selic: selic,
      ipca: ipca,
      aniversarios: [for (final a in (db['aniversarios'] as List?) ?? const []) Aniversario.fromJson(a as Map<String, dynamic>)]
        ..sort((a, b) => a.proximo(today()).compareTo(b.proximo(today()))),
      consultor: db['consultor'] == null ? null : Consultor.fromJson(db['consultor'] as Map<String, dynamic>),
      bancos: _lerBancos(db['bancos']),
    );
  }

  /// Primeira data com dinheiro aplicado (para saber desde quando a Selic é necessária).
  String? firstDate() {
    String? d;
    for (final m in (_db?['movimentos'] as List?) ?? const []) {
      final x = (m as Map)['data'] as String;
      if (d == null || x.compareTo(d) < 0) d = x;
    }
    return d;
  }

  // ------------------------------------------------------------------ pessoa

  Future<void> updateMe({String? name, int? targetCents, int? reminderDay, bool? reminderOn, String? objetivo}) => _change((db) {
        final p = db['pessoa'] as Map<String, dynamic>;
        if (objetivo != null) p['objetivo'] = _objetivo(objetivo);
        if (name != null) p['nome'] = _texto(name, 1, 40, 'nome');
        if (targetCents != null) p['renda_alvo_centavos'] = _inteiro(targetCents, 10000, 100000000, 'renda');
        if (reminderDay != null) p['dia_lembrete'] = _inteiro(reminderDay, 1, 28, 'dia');
        if (reminderOn != null) p['lembrete_ativo'] = reminderOn;
      });

  /// O plano: o total que quer juntar ou a renda por mês que quer ter (as [outrasCents] saem dela).
  /// Quem só queria juntar para planos passa a ter também este.
  Future<void> setPlano({int? totalCents, int? rendaCents, int outrasCents = 0, String? prazo}) => _change((db) {
        if ((totalCents == null) == (rendaCents == null)) throw const StoreError('Escolha o total ou a renda por mês.');
        final p = db['pessoa'] as Map<String, dynamic>;
        final fim = _prazo(prazo);
        if (fim != null && fim.compareTo(today().substring(0, 7)) <= 0) throw const StoreError('Essa data já passou. Escolha outra.');
        final antes = (p['total_alvo_centavos'], p['renda_alvo_centavos'], p['outras_rendas_centavos'], p['objetivo'] == 'metas');
        p
          ..remove('total_alvo_centavos')
          ..remove('outras_rendas_centavos')
          ..remove('plano_prazo')
          ..remove('ritmo_quieto_ate');
        if (totalCents != null) {
          p['total_alvo_centavos'] = _inteiro(totalCents, Pessoa.minTotal, maxTotal, 'total');
        } else {
          final outras = _inteiro(outrasCents, 0, 100000000, 'outras rendas');
          p['renda_alvo_centavos'] = _inteiro(rendaCents! - outras, 10000, 100000000, 'renda');
          if (outras > 0) p['outras_rendas_centavos'] = outras;
        }
        if (fim != null) {
          p['plano_prazo'] = fim;
          p['ritmo_quieto_ate'] = addMonths(today().substring(0, 7), 4); // três meses inteiros para pegar o ritmo novo
        }
        // só mudou a data: o valor continua sendo de quando foi dito
        if (antes != (p['total_alvo_centavos'], p['renda_alvo_centavos'], p['outras_rendas_centavos'], false)) p['plano_desde'] = today().substring(0, 7);
        if (p['objetivo'] == 'metas') p['objetivo'] = 'ambos';
      });

  /// "Agora não" no aviso de ritmo: volta a olhar daqui a três meses.
  Future<void> adiaRitmo() => _change((db) => (db['pessoa'] as Map<String, dynamic>)['ritmo_quieto_ate'] = addMonths(today().substring(0, 7), 3));

  /// Uma vez por ano: o plano com os valores corrigidos pela inflação ou, sem eles, como está. [desde]: até onde a inflação já foi vista.
  Future<void> corrigePlano({int? totalCents, int? rendaCents, int? outrasCents, required String desde}) => _change((db) {
        final p = db['pessoa'] as Map<String, dynamic>;
        if (totalCents != null) p['total_alvo_centavos'] = _inteiro(totalCents, Pessoa.minTotal, maxTotal, 'total');
        if (rendaCents != null) p['renda_alvo_centavos'] = _inteiro(rendaCents, 10000, 100000000, 'renda');
        if (outrasCents != null) p['outras_rendas_centavos'] = _inteiro(outrasCents, 1, 100000000, 'outras rendas');
        p['plano_desde'] = _prazo(desde);
      });

  Future<void> markCopied() => _change((db) => db['ultima_copia'] = today());

  // ------------------------------------------------------------------ títulos

  /// Título novo, já com a primeira aplicação (e, se veio, o saldo de hoje do extrato). Devolve o id.
  Future<int> createTitulo(Map<String, Object?> titulo, {required String date, required int cents, int? balanceCents, String? balanceDate, Aprendido? aprendido}) async {
    late int id;
    await _change((db) {
      final t = _lerTitulo(titulo, _metaIds(db));
      if ((db['titulos'] as List).length >= maxTitulos) throw const StoreError('Limite de títulos atingido');
      final primeira = _lerMov({'tipo': 'aplicacao', 'data': date, 'valor_centavos': cents});
      final saldo = balanceCents == null ? null : _lerMov({'tipo': 'saldo', 'data': balanceDate, 'valor_centavos': balanceCents});
      if (saldo != null && (saldo['data'] as String).compareTo(primeira['data'] as String) < 0) {
        throw const StoreError('O saldo precisa ser depois da aplicação');
      }
      final movs = db['movimentos'] as List;
      if (movs.length + (saldo == null ? 1 : 2) > maxMovs) throw const StoreError('Limite de registros atingido');
      id = _nextId(db);
      (db['titulos'] as List).add({'id': id, ...t});
      for (final m in [primeira, ?saldo]) {
        movs.add({'id': _nextId(db), 'titulo_id': id, ...m, 'conferido': true});
      }
      if (aprendido != null) db['leitura'] = aprendido.toJson();
    });
    return id;
  }

  Future<void> updateTitulo(int id, Map<String, Object?> titulo) => _change((db) {
        final t = _lerTitulo(titulo, _metaIds(db));
        final atual = _titulo(db, id);
        atual
          ..remove('emissao_antiga')
          ..remove('saque')
          ..remove('juros')
          ..addAll(t);
      });

  /// Quando dá para resgatar (ver [Titulo.saque]).
  Future<void> marcaSaque(int id, String saque) => _change((db) {
        final t = _titulo(db, id), v = _saque(saque);
        if (v == null || !podePrenderDe(t['produto'] as String)) throw const StoreError('Confira quando dá para resgatar.');
        t['saque'] = v;
      });

  Future<void> deleteTitulo(int id) => _change((db) {
        _titulo(db, id);
        (db['titulos'] as List).removeWhere((t) => (t as Map)['id'] == id);
        (db['movimentos'] as List).removeWhere((m) => (m as Map)['titulo_id'] == id);
      });

  // ------------------------------------------------------------------ aplicações, resgates e saldos

  /// [type]: aplicacao, resgate ou saldo. [tudo]: o resgate zerou o título.
  /// [aprendido]: o que as correções ensinaram sobre o comprovante, gravado junto (desfazer volta os dois).
  Future<void> addMov(int tituloId, {required String type, required String date, required int cents, bool tudo = false, Aprendido? aprendido}) => _change((db) {
        final mv = _lerMov({'tipo': type, 'data': date, 'valor_centavos': cents, 'tudo': tudo});
        _titulo(db, tituloId);
        final movs = db['movimentos'] as List;
        if (movs.length >= maxMovs) throw const StoreError('Limite de registros atingido');
        movs.add({'id': _nextId(db), 'titulo_id': tituloId, ...mv, 'conferido': true});
        if (aprendido != null) db['leitura'] = aprendido.toJson();
      });

  Future<void> editMov(int id, {required String type, required String date, required int cents, bool tudo = false}) => _change((db) {
        final mv = _lerMov({'tipo': type, 'data': date, 'valor_centavos': cents, 'tudo': tudo});
        final atual = _mov(db, id);
        if (atual['tipo'] == 'aplicacao' && mv['tipo'] != 'aplicacao' && _outrasAplicacoes(db, atual) == 0) {
          throw const StoreError('O título precisa de pelo menos uma aplicação.');
        }
        atual
          ..['data'] = mv['data']
          ..['tipo'] = mv['tipo']
          ..['valor_centavos'] = mv['valor_centavos']
          ..['conferido'] = true
          ..remove('tudo');
        if (mv['tudo'] == true) atual['tudo'] = true;
      });

  /// Resposta ao aviso de valor suspeito (de um registro ou de uma meta): troca só o valor, ou, sem [cents],
  /// marca que ele está certo. Não pergunta de novo.
  Future<void> confereValor({int? movId, int? metaId, int? cents}) => _change((db) {
        if (movId != null) {
          final m = _mov(db, movId);
          if (cents != null) m['valor_centavos'] = _inteiro(cents, 1, 10000000000, 'valor');
          m['conferido'] = true;
        } else {
          final m = (db['metas'] as List).cast<Map<String, dynamic>>().where((m) => m['id'] == metaId).firstOrNull;
          if (m == null) throw const StoreError('Meta não encontrada');
          if (cents != null) m['alvo_centavos'] = _inteiro(cents, 100, 10000000000, 'valor da meta');
          m['conferido'] = true;
        }
      });

  Future<void> deleteMov(int id) => _change((db) {
        final atual = _mov(db, id);
        if (atual['tipo'] == 'aplicacao' && _outrasAplicacoes(db, atual) == 0) {
          throw const StoreError('Esta é a única aplicação. Para tirar tudo, apague o título.');
        }
        (db['movimentos'] as List).removeWhere((m) => (m as Map)['id'] == id);
      });

  // ------------------------------------------------------------------ metas

  Future<int?> saveMeta({int? id, required String name, required int targetCents, String? deadline}) async {
    int? saved;
    await _change((db) {
      final nome = _texto(name, 1, 60, 'nome');
      final alvo = _inteiro(targetCents, 100, 10000000000, 'valor da meta');
      final prazo = _prazo(deadline);
      if (prazo != null && prazo.compareTo(today().substring(0, 7)) < 0) throw const StoreError('Prazo inválido');
      final metas = db['metas'] as List;
      if (id != null) {
        final m = metas.cast<Map<String, dynamic>>().where((m) => m['id'] == id).firstOrNull;
        if (m == null) throw const StoreError('Meta não encontrada');
        m
          ..['nome'] = nome
          ..['alvo_centavos'] = alvo
          ..['prazo'] = prazo
          ..['conferido'] = true;
        // a meta de um presente: o valor novo também vale para os próximos anos
        for (final a in (db['aniversarios'] as List?) ?? const []) {
          if ((a as Map)['meta_id'] == id) a['presente_centavos'] = alvo;
        }
        saved = id;
        return;
      }
      if (metas.length >= maxMetas) throw const StoreError('Limite de metas atingido');
      saved = _nextId(db);
      metas.add({'id': saved, 'nome': nome, 'alvo_centavos': alvo, 'prazo': prazo, 'conferido': true});
    });
    return saved;
  }

  /// Os títulos continuam, só deixam de contar para a meta.
  Future<void> deleteMeta(int id) => _change((db) {
        if (!(db['metas'] as List).any((m) => (m as Map)['id'] == id)) throw const StoreError('Meta não encontrada');
        _tiraMeta(db, id);
      });

  static void _tiraMeta(Map<String, dynamic> db, int id) {
    (db['metas'] as List).removeWhere((m) => (m as Map)['id'] == id);
    for (final t in db['titulos'] as List) {
      if ((t as Map)['meta_id'] == id) t['meta_id'] = null;
    }
    for (final a in (db['aniversarios'] as List?) ?? const []) {
      if ((a as Map)['meta_id'] == id) {
        a['meta_id'] = null;
        a['presente_centavos'] = null; // sem a meta, não a cria de novo no ano que vem
      }
    }
  }

  // ------------------------------------------------------------------ aniversários

  /// Cria ou muda um aniversário. Com [presenteCents], cria (ou atualiza) a meta do presente, para o mês do próximo
  /// aniversário; sem ele, a meta sai e os títulos ligados a ela continuam na carteira.
  Future<int> saveAniversario({int? id, required String nome, required String dia, bool lembrar = true, int? presenteCents}) async {
    late int salvo;
    await _change((db) {
      final n = _texto(nome, 1, 40, 'nome'), d = _diaMes(dia);
      final valor = presenteCents == null ? null : _inteiro(presenteCents, 100, 10000000000, 'valor do presente');
      final lista = (db['aniversarios'] ??= <Map<String, dynamic>>[]) as List;
      Map<String, dynamic>? a;
      if (id != null) {
        a = lista.cast<Map<String, dynamic>>().where((x) => x['id'] == id).firstOrNull;
        if (a == null) throw const StoreError('Aniversário não encontrado');
      } else {
        if (lista.length >= maxAniversarios) throw const StoreError('Limite de aniversários atingido');
        a = {'id': _nextId(db), 'meta_id': null};
        lista.add(a);
      }
      a
        ..['nome'] = n
        ..['dia'] = d
        ..['lembrar'] = lembrar;
      final metaId = a['meta_id'] as int?;
      if (valor == null) {
        if (metaId != null) _tiraMeta(db, metaId);
      } else {
        final metas = db['metas'] as List;
        var m = metas.cast<Map<String, dynamic>>().where((x) => x['id'] == metaId).firstOrNull;
        if (m == null) {
          if (metas.length >= maxMetas) throw const StoreError('Limite de metas atingido');
          m = {'id': _nextId(db)};
          metas.add(m);
          a['meta_id'] = m['id'];
        }
        m
          ..['nome'] = nomeDoPresente(n)
          ..['alvo_centavos'] = valor
          ..['prazo'] = proximoAniversario(d, today()).substring(0, 7)
          ..['conferido'] = true;
      }
      a['presente_centavos'] = valor;
      salvo = a['id'] as int;
    });
    return salvo;
  }

  Future<void> deleteAniversario(int id) => _change((db) {
        final lista = (db['aniversarios'] as List?) ?? const [];
        final a = lista.cast<Map<String, dynamic>>().where((x) => x['id'] == id).firstOrNull;
        if (a == null) throw const StoreError('Aniversário não encontrado');
        if (a['meta_id'] != null) _tiraMeta(db, a['meta_id'] as int);
        lista.remove(a);
      });

  /// Passou o aniversário: a meta do presente vai sozinha para o ano que vem. Só grava se algo mudou.
  Future<void> renovaPresentes() async {
    Map<int, String> novos(Map<String, dynamic> db) => {
          for (final a in (db['aniversarios'] as List?) ?? const [])
            if ((a as Map)['meta_id'] != null) a['meta_id'] as int: proximoAniversario(a['dia'] as String, today()).substring(0, 7),
        };
    if (_db == null) return;
    final prazos = novos(_db!);
    if (!(_db!['metas'] as List).any((m) => prazos.containsKey((m as Map)['id']) && m['prazo'] != prazos[m['id']])) return;
    await _change((db) {
      for (final m in db['metas'] as List) {
        final p = prazos[(m as Map)['id']];
        if (p != null) m['prazo'] = p;
      }
    });
  }

  // ------------------------------------------------------------------ consultor

  /// Começa ou muda o acompanhamento. As datas dos relatórios já preparados ficam.
  Future<void> saveConsultor({required String nome, required bool valores, required bool metas, required int cada, String perguntas = ''}) => _change((db) {
        final antes = db['consultor'] as Map?;
        db['consultor'] = _lerConsultor({...?antes, 'nome': nome, 'valores': valores, 'metas': metas, 'cada': cada, 'perguntas': perguntas, 'desde': antes?['desde'] ?? today()});
      });

  Future<void> deleteConsultor() => _change((db) => db.remove('consultor'));

  /// Um relatório foi preparado hoje: o próximo lembrete e o próximo período contam daqui.
  Future<void> marcaRelatorio() => _change((db) {
        final c = db['consultor'] as Map?;
        if (c == null) throw const StoreError('Diga primeiro o nome do consultor.');
        if (c['ultimo'] == today()) return;
        c['anterior'] = c['ultimo'];
        c['ultimo'] = today();
      });

  // ------------------------------------------------------------------ atalhos dos bancos

  /// Os bancos do Início, na ordem. Lista vazia: a pessoa não quer atalhos.
  Future<void> setBancos(List<AppBanco> bancos) => _change((db) => db['bancos'] = [for (final b in _lerBancos([for (final b in bancos) b.toJson()])!) b.toJson()]);

  // ------------------------------------------------------------------ leitura de comprovantes

  /// O que as correções da pessoa ensinaram sobre os comprovantes.
  Aprendido get aprendido => Aprendido.fromJson(_db?['leitura']);

  Future<void> guardaAprendido(Aprendido a) => _change((db) => a.vazio ? db.remove('leitura') : db['leitura'] = a.toJson());

  // ------------------------------------------------------------------ cópia de segurança

  /// Os dados inteiros, para a cópia de segurança.
  String exportJson() => jsonEncode(_need());

  /// Troca tudo pelo conteúdo de uma cópia (conferida inteira antes; se algo não servir, nada muda).
  Future<void> replaceAll(String json) async {
    final Object? raw;
    try {
      raw = jsonDecode(json);
    } catch (_) {
      throw const StoreError('O arquivo não é uma cópia do Plantio.');
    }
    final db = clean(raw);
    if (status == StoreStatus.broken && _brokenText != null) await storage.write(broken, _brokenText!);
    await _write(db);
    _db = db;
    _anterior = null;
    status = StoreStatus.ok;
  }

  /// Apaga tudo deste celular (para passar o aparelho adiante).
  Future<void> eraseAll() async {
    await storage.delete(file);
    await storage.delete(dayCopy);
    _db = null;
    _anterior = null;
    status = StoreStatus.empty;
  }

  // ------------------------------------------------------------------ por dentro

  Map<String, dynamic> _need() => _db ?? (throw const StoreError('Ainda não há dados neste celular.'));

  /// Muda uma cópia, grava, e só então passa a valer: se a gravação falhar, nada muda.
  Future<void> _change(void Function(Map<String, dynamic> db) edit) async {
    final next = jsonDecode(jsonEncode(_need())) as Map<String, dynamic>;
    edit(next);
    await _write(next);
    _anterior = _db;
    _db = next;
  }

  /// Identifica o estado de agora; guarde logo depois de uma mudança para poder desfazê-la.
  Object? get versao => _db;

  /// Volta ao que era antes da mudança que deixou os dados em [versao]. Se algo mudou depois, não desfaz:
  /// levaria junto a mudança mais nova.
  Future<void> desfazer(Object? versao) async {
    final antes = _anterior;
    if (antes == null || !identical(versao, _db)) throw const StoreError('Os dados já mudaram depois disso. Não dá mais para desfazer.');
    await _write(antes);
    _db = antes;
    _anterior = null;
  }

  Future<void> _write(Map<String, dynamic> db) async {
    final d = today();
    if (_copiedDay != d) {
      // uma vez por dia guarda o arquivo como estava (se algo estragar o principal, volta por ele)
      final atual = await storage.read(file);
      if (atual != null) await storage.write(dayCopy, atual);
      _copiedDay = d;
    }
    await storage.write(file, jsonEncode(db));
  }

  static int _nextId(Map<String, dynamic> db) {
    final id = (db['proximo_id'] as int?) ?? 1;
    db['proximo_id'] = id + 1;
    return id;
  }

  static Set<int> _metaIds(Map<String, dynamic> db) => {for (final m in db['metas'] as List) (m as Map)['id'] as int};

  static Map<String, dynamic> _titulo(Map<String, dynamic> db, int id) =>
      (db['titulos'] as List).cast<Map<String, dynamic>>().where((t) => t['id'] == id).firstOrNull ?? (throw const StoreError('Título não encontrado'));

  static Map<String, dynamic> _mov(Map<String, dynamic> db, int id) =>
      (db['movimentos'] as List).cast<Map<String, dynamic>>().where((m) => m['id'] == id).firstOrNull ?? (throw const StoreError('Registro não encontrado'));

  static int _outrasAplicacoes(Map<String, dynamic> db, Map<String, dynamic> mov) => (db['movimentos'] as List)
      .cast<Map<String, dynamic>>()
      .where((m) => m['titulo_id'] == mov['titulo_id'] && m['tipo'] == 'aplicacao' && m['id'] != mov['id'])
      .length;

  /// Confere os campos do título.
  static Map<String, Object?> _lerTitulo(Map<String, Object?> b, Set<int> metas) {
    final produto = '${b['produto'] ?? ''}';
    final aceitos = indexadoresDe[produto];
    if (aceitos == null) throw const StoreError('Tipo de título inválido');
    final indexador = '${b['indexador'] ?? aceitos.first}';
    if (!aceitos.contains(indexador)) throw const StoreError('Esse tipo de título não rende assim');
    final taxa = switch (indexador) {
      'cdi' => _numero(b['taxa'] ?? 100, 1, 300, 'taxa (% do CDI)'),
      'pre' => _numero(b['taxa'], 0.01, 60, 'taxa (% ao ano)'),
      'ipca' => _numero(b['taxa'], -5, 30, 'taxa (IPCA + %)'),
      'selic' => b['taxa'] == null || b['taxa'] == '' ? 0.0 : _numero(b['taxa'], -5, 10, 'taxa (Selic + %)'),
      _ => null,
    };
    final venc = b['vencimento'] == null || b['vencimento'] == '' ? null : _data(b['vencimento']);
    if (venc != null && (venc.compareTo('2000-01-01') < 0 || venc.compareTo('2090-12-31') > 0)) throw const StoreError('Vencimento inválido');
    final inst = b['instituicao'] == null || '${b['instituicao']}'.trim().isEmpty ? null : _texto(b['instituicao'], 1, 60, 'banco');
    final metaId = b['meta_id'] == null ? null : _inteiro(b['meta_id'], 1, 1000000000000, 'meta');
    if (metaId != null && !metas.contains(metaId)) throw const StoreError('Meta não encontrada');
    return {
      'nome': _texto(b['nome'], 1, 60, 'nome'),
      'produto': produto,
      'indexador': indexador,
      'taxa': taxa,
      'instituicao': inst,
      'vencimento': venc,
      'meta_id': metaId,
      if (produto == 'lci_lca' && b['emissao_antiga'] == true) 'emissao_antiga': true,
      if (podePrenderDe(produto)) 'saque': ?_saque(b['saque']),
      if (venc != null && jurosDe(produto).contains(b['juros'])) 'juros': b['juros'],
    };
  }

  /// O que não tiver a forma certa vira "não se sabe": não vale a pena recusar o título por isso.
  static String? _saque(Object? x) {
    if (x == saqueSempre || x == saqueNoVencimento) return x as String;
    try {
      return x == null ? null : _data(x);
    } on StoreError {
      return null;
    }
  }

  Map<String, Object?> _lerMov(Map<String, Object?> b, {bool future = false}) {
    final tipo = '${b['tipo'] ?? ''}';
    if (!_tiposMov.contains(tipo)) throw const StoreError('Tipo de registro inválido');
    final data = _data(b['data']);
    if (data.compareTo('2000-01-01') < 0) throw const StoreError('Data antiga demais');
    if (!future && data.compareTo(today()) > 0) throw const StoreError('A data não pode ser no futuro');
    final valor = _inteiro(b['valor_centavos'], tipo == 'saldo' ? 0 : 1, 10000000000, 'valor');
    return {
      'data': data,
      'tipo': tipo,
      'valor_centavos': valor,
      'origem': b['origem'] == 'extrato' ? 'extrato' : 'manual',
      if (tipo == 'resgate' && b['tudo'] == true) 'tudo': true,
    };
  }

  /// Confere um arquivo inteiro (o do celular ou uma cópia): só passa o que tem forma e valores válidos.
  /// [keepIds]: o arquivo do próprio celular mantém o contador de ids.
  Map<String, dynamic> clean(Object? raw, {bool keepIds = false}) {
    if (raw is! Map) throw const StoreError('O arquivo não é uma cópia do Plantio.');
    final v = raw['plantio'];
    if (v is! int) throw const StoreError('O arquivo não é uma cópia do Plantio.');
    if (v > schema) throw const StoreError('Esta cópia é de uma versão mais nova do Plantio. Atualize o app e tente de novo.');
    List<Map> lista(String k, int max) {
      final l = raw[k];
      if (l is! List || l.length > max || l.any((x) => x is! Map)) throw const StoreError('A cópia está incompleta ou estragada.');
      return l.cast<Map>();
    }

    final ids = <int>{};
    int id(Object? x) {
      final n = _inteiro(x, 1, 1000000000000, 'id');
      if (!ids.add(n)) throw const StoreError('A cópia está incompleta ou estragada.');
      return n;
    }

    final p = raw['pessoa'];
    if (p is! Map) throw const StoreError('A cópia está incompleta ou estragada.');
    final pessoa = {
      'id': 1,
      'nome': _texto(p['nome'], 1, 40, 'nome'),
      'renda_alvo_centavos': _inteiro(p['renda_alvo_centavos'], 10000, 100000000, 'renda'),
      'dia_lembrete': _inteiro(p['dia_lembrete'], 1, 28, 'dia'),
      'lembrete_ativo': p['lembrete_ativo'] == true,
      'objetivo': objetivos.contains(p['objetivo']) ? p['objetivo'] : null,
      // o plano estragado sai sozinho: volta a valer a renda por mês
      if (p['total_alvo_centavos'] case final int t when t >= Pessoa.minTotal && t <= maxTotal) 'total_alvo_centavos': t
      else if (p['outras_rendas_centavos'] case final int o when o > 0 && o <= 100000000) 'outras_rendas_centavos': o,
      if (p['plano_prazo'] case final String m when RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(m)) 'plano_prazo': m,
      if (p['ritmo_quieto_ate'] case final String m
          when RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(m) && m.compareTo(addMonths(today().substring(0, 7), 4)) <= 0)
        'ritmo_quieto_ate': m,
      // de antes desta versão, ou com o relógio errado: o ano começa a contar agora
      'plano_desde': switch (p['plano_desde']) {
        final String m when RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(m) && m.compareTo(today().substring(0, 7)) <= 0 => m,
        _ => today().substring(0, 7),
      },
    };
    final metas = [
      for (final m in lista('metas', maxMetas))
        {
          'id': id(m['id']),
          'nome': _texto(m['nome'], 1, 60, 'nome'),
          'alvo_centavos': _inteiro(m['alvo_centavos'], 100, 10000000000, 'valor da meta'),
          'prazo': _prazo(m['prazo']),
          if (m['conferido'] == true) 'conferido': true,
        },
    ];
    final metaIds = {for (final m in metas) m['id'] as int};
    final titulos = <Map<String, dynamic>>[];
    for (final t in lista('titulos', maxTitulos)) {
      final b = Map<String, Object?>.from(t);
      if (b['meta_id'] != null && !metaIds.contains(b['meta_id'])) b['meta_id'] = null;
      titulos.add({'id': id(t['id']), ..._lerTitulo(b, metaIds)});
    }
    final tituloIds = {for (final t in titulos) t['id'] as int};
    final movs = <Map<String, dynamic>>[];
    for (final m in lista('movimentos', maxMovs)) {
      final dono = _inteiro(m['titulo_id'], 1, 1000000000000, 'título');
      if (!tituloIds.contains(dono)) throw const StoreError('A cópia está incompleta ou estragada.');
      movs.add({'id': id(m['id']), 'titulo_id': dono, ..._lerMov(Map<String, Object?>.from(m), future: true), if (m['conferido'] == true) 'conferido': true});
    }
    for (final t in tituloIds) {
      if (!movs.any((m) => m['titulo_id'] == t && m['tipo'] == 'aplicacao')) throw const StoreError('A cópia está incompleta ou estragada.');
    }
    final aniversarios = <Map<String, dynamic>>[];
    final brutos = raw['aniversarios'];
    final comMeta = <int>{};
    for (final x in brutos is List ? brutos.take(maxAniversarios) : const []) {
      // um aniversário estragado não impede de abrir os investimentos: só ele sai
      try {
        final a = x as Map;
        final meta = a['meta_id'];
        final ligada = meta is int && metaIds.contains(meta) && comMeta.add(meta);
        aniversarios.add({
          'nome': _texto(a['nome'], 1, 40, 'nome'),
          'dia': _diaMes(a['dia']),
          'lembrar': a['lembrar'] == true,
          'meta_id': ligada ? meta : null,
          'presente_centavos': ligada ? metas.firstWhere((m) => m['id'] == meta)['alvo_centavos'] : null,
          'id': id(a['id']),
        });
      } catch (_) {/* ignora este */}
    }
    Map<String, dynamic>? consultor;
    try {
      if (raw['consultor'] case final Map c) consultor = _lerConsultor(c);
    } catch (_) {/* estragado: sai só ele */}
    final maior = ids.fold(0, (a, b) => a > b ? a : b);
    final guardado = raw['proximo_id'];
    final copia = raw['ultima_copia'];
    final leitura = Aprendido.fromJson(raw['leitura']); // o que não tiver a forma certa é só ignorado
    return {
      'plantio': schema,
      'pessoa': pessoa,
      'titulos': titulos,
      'movimentos': movs,
      'metas': metas,
      'proximo_id': keepIds && guardado is int && guardado > maior ? guardado : maior + 1,
      'ultima_copia': copia is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(copia) ? copia : null,
      if (aniversarios.isNotEmpty) 'aniversarios': aniversarios,
      'consultor': ?consultor,
      if (_lerBancos(raw['bancos']) case final b?) 'bancos': [for (final x in b) x.toJson()],
      if (!leitura.vazio) 'leitura': leitura.toJson(),
    };
  }
}

// ------------------------------------------------------------------ conferência de campos

/// Uma meta do primeiro acesso: nome, valor e o mês em que quer chegar lá (AAAA-MM, opcional).
typedef NovaMeta = ({String nome, int cents, String? prazo});

/// O que a pessoa quer do dinheiro: uma renda por mês, juntar para metas, ou os dois.
const objetivos = {'renda', 'metas', 'ambos'};

String _objetivo(Object? v) {
  if (v == null) return 'ambos';
  if (!objetivos.contains(v)) throw const StoreError('Objetivo inválido');
  return v as String;
}

String? _prazo(Object? v) {
  if (v == null || v == '') return null;
  final s = '$v';
  if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(s) || s.compareTo('2090-12') > 0) throw const StoreError('Prazo inválido');
  return s;
}

/// Atalhos: sai só o que estiver estragado ou repetido.
List<AppBanco>? _lerBancos(Object? l) {
  if (l is! List) return null;
  final vistos = <String>{};
  return [
    for (final x in l)
      if (AppBanco.ler(x) case final b? when vistos.length < AppBanco.max && vistos.add(b.pacote)) b,
  ];
}

Map<String, dynamic> _lerConsultor(Map c) {
  final cada = _inteiro(c['cada'], 0, 12, 'lembrete');
  if (!Consultor.intervalos.contains(cada)) throw const StoreError('Valor inválido: lembrete');
  return {
    'nome': _texto(c['nome'], 1, 40, 'nome do consultor'),
    'perguntas': _texto(c['perguntas'], 0, Consultor.maxPerguntas, 'perguntas'),
    'valores': c['valores'] == true,
    'metas': c['metas'] == true,
    'cada': cada,
    'desde': _data(c['desde']),
    'ultimo': c['ultimo'] == null ? null : _data(c['ultimo']),
    'anterior': c['anterior'] == null ? null : _data(c['anterior']),
  };
}

String nomeDoPresente(String pessoa) => 'Presente: $pessoa';

/// "MM-DD" de um dia que existe (29 de fevereiro vale).
String _diaMes(Object? v) {
  final s = '${v ?? ''}';
  if (!RegExp(r'^\d{2}-\d{2}$').hasMatch(s)) throw const StoreError('Data de aniversário inválida');
  try {
    _data('2024-$s'); // ano bissexto
  } on StoreError {
    throw const StoreError('Data de aniversário inválida');
  }
  return s;
}

String _data(Object? v) {
  final s = '${v ?? ''}';
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) throw const StoreError('Data inválida');
  final d = DateTime.tryParse('${s}T12:00:00Z');
  if (d == null || isoDate(d) != s) throw const StoreError('Data inválida');
  return s;
}

int _inteiro(Object? v, int min, int max, String nome) {
  final n = v is int ? v : (v is double && v == v.roundToDouble() && v.isFinite ? v.toInt() : null);
  if (n == null || n < min || n > max) throw StoreError('Valor inválido: $nome');
  return n;
}

double _numero(Object? v, double min, double max, String nome) {
  final n = v is num ? v.toDouble() : (v is String && v.isNotEmpty ? double.tryParse(v) : null);
  if (n == null || !n.isFinite || n < min || n > max) throw StoreError('Valor inválido: $nome');
  return n;
}

String _texto(Object? v, int min, int max, String nome) {
  final s = '${v ?? ''}'.trim();
  if (s.length < min || s.length > max) throw StoreError('Texto inválido: $nome');
  return s;
}
