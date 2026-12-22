import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart' show Sha256;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'backup.dart';
import 'carteira.dart';
import 'copia_auto.dart';
import 'dates.dart';
import 'format.dart';
import 'model.dart';
import 'native.dart';
import 'rates.dart';
import 'storage.dart';
import 'store.dart';

/// Estado do app: os dados guardados no celular, a Selic e o IPCA, e a carteira calculada em cima deles.
class AppState extends ChangeNotifier {
  static const ratesFile = 'taxas.json';

  final Storage storage;
  late final Store store;
  final RateFetcher fetcher;
  RateBook book = RateBook.empty();
  AppData? data;
  Carteira? carteira;
  String? error;
  bool _refreshing = false;

  AppState({Storage? storage, RateFetcher? fetcher, String Function()? today})
      : storage = storage ?? Storage.device(),
        fetcher = fetcher ?? RateFetcher() {
    store = Store(this.storage, today: today);
  }

  bool get hasProfile => store.hasProfile;
  StoreStatus get status => store.status;

  /// Abre os dados do celular e as taxas guardadas (rápido, sem internet).
  Future<void> open({String? bundledRates}) async {
    await store.open();
    final base = bundledRates ?? await _asset();
    if (base != null) book.merge(RateBook.fromJson(jsonDecode(base) as Map<String, dynamic>));
    try {
      final saved = await storage.read(ratesFile);
      if (saved != null) book.merge(RateBook.fromJson(jsonDecode(saved) as Map<String, dynamic>));
    } catch (_) {/* taxas guardadas estragadas: ficam as que vêm no app, e o celular busca o resto */}
    if (hasProfile) _rebuild();
  }

  static Future<String?> _asset() async {
    try {
      return await rootBundle.loadString('assets/taxas.json');
    } catch (_) {
      return null;
    }
  }

  /// Refaz a carteira e, se faltar Selic ou IPCA, busca na internet (sem travar a tela).
  Future<void> load() async {
    error = null;
    if (!hasProfile) return;
    try {
      await store.renovaPresentes();
    } catch (_) {/* sem espaço para gravar: tenta na próxima abertura */}
    _rebuild();
    notifyListeners();
    await refreshRates();
  }

  Future<void> refreshRates() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      if (await fetcher.refresh(book, today: store.today())) {
        if (hasProfile) _rebuild();
        notifyListeners();
      }
      await storage.write(ratesFile, jsonEncode(book.toJson()));
    } catch (_) {
      // sem internet: segue com o que tem; a Selic dos dias que faltam fica estimada
    } finally {
      _refreshing = false;
    }
  }

  void _rebuild() {
    final hoje = store.today();
    // Selic desde a primeira aplicação (para a curva) ou dos últimos 400 dias (renda mensal), o que vier antes
    var desde = addDays(hoje, -400);
    final primeira = store.firstDate();
    if (primeira != null && primeira.compareTo(desde) < 0) desde = primeira.compareTo(selicDesde) < 0 ? selicDesde : primeira;
    final mesIpca = addMonths(desde.substring(0, 7), -13);
    data = store.toAppData(
      selic: book.selicDays(from: desde, today: hoje),
      ipca: {for (final e in book.ipca.entries) if (e.key.compareTo(mesIpca) >= 0) e.key: e.value},
    );
    carteira = Carteira(data!);
    _syncPhone();
    _agendaCopia();
  }

  /// Grava algo e refaz as contas. Devolve a mensagem de erro, ou null se deu certo.
  Future<String?> run(Future<void> Function() action) async {
    try {
      await action();
      _rebuild();
      notifyListeners();
      return null;
    } on StoreError catch (e) {
      return e.message;
    } catch (_) {
      return 'Não consegui gravar no celular. Confira se há espaço livre e tente de novo.';
    }
  }

  Future<String?> create(String name, {int targetCents = 500000, int? totalCents, int outrasCents = 0, String? objetivo, List<NovaMeta> metas = const []}) =>
      run(() => store.create(name, targetCents: targetCents, totalCents: totalCents, outrasCents: outrasCents, objetivo: objetivo, metas: metas));

  // ------------------------------------------------------------------ cópia de segurança

  /// Arquivo da cópia, protegido pela senha. A conta da senha roda fora da tela (leva alguns segundos).
  Future<Uint8List> exportCopy(String password) async {
    final json = store.exportJson();
    final bytes = await compute(_encrypt, [json, password]);
    await store.markCopied();
    _rebuild();
    notifyListeners();
    return bytes;
  }

  /// Troca os dados do celular pelos da cópia. Devolve a mensagem de erro, ou null se deu certo.
  Future<String?> restore(Uint8List bytes, String password) async {
    try {
      final json = await compute(_decrypt, [bytes, password]);
      await store.replaceAll(json);
      _rebuild();
      notifyListeners();
      return null;
    } on BackupError catch (e) {
      return e.message;
    } on StoreError catch (e) {
      return e.message;
    } catch (_) {
      return 'Não consegui abrir a cópia.';
    }
  }

  // ------------------------------------------------------------------ cópia automática

  /// null: desligada.
  CopiaAuto? copiaAuto;
  Timer? _copiaTimer;
  bool _copiando = false, _copiaDeNovo = false;
  Future<void> _fila = Future.value();

  /// Um trabalho por vez no arquivo da cópia: gravar com a chave velha enquanto a senha muda deixaria a cópia fora de alcance.
  Future<T> _naFila<T>(Future<T> Function() f) {
    final r = _fila.then((_) => f());
    _fila = r.then((_) {}, onError: (_) {});
    return r;
  }

  /// Na abertura do app: vê se está ligada e grava o que tiver ficado para trás.
  Future<void> carregaCopia() async {
    try {
      copiaAuto = await Native.copiaEstado();
    } catch (_) {
      return;
    }
    if (copiaAuto == null) return;
    notifyListeners();
    await gravaCopia();
  }

  /// Espera um instante: várias mudanças seguidas viram uma cópia só.
  void _agendaCopia() {
    if (copiaAuto == null) return;
    _copiaTimer?.cancel();
    _copiaTimer = Timer(const Duration(seconds: 2), gravaCopia);
  }

  /// O app foi para o fundo antes de a cópia sair: grava já.
  void copiaPendente() {
    if (_copiaTimer?.isActive ?? false) gravaCopia().ignore();
  }

  /// Regrava a cópia, se algo mudou. O erro fica no estado: aparece em Ajustes e, se durar, no Início.
  Future<void> gravaCopia() async {
    _copiaTimer?.cancel();
    if (_copiando) {
      _copiaDeNovo = true;
      return;
    }
    if (copiaAuto == null || !hasProfile) return;
    _copiando = true;
    final antes = copiaAuto;
    try {
      await _naFila(_regrava);
    } catch (_) {
      try {
        copiaAuto = await Native.copiaEstado();
      } catch (_) {/* tenta na próxima mudança ou abertura */}
    } finally {
      _copiando = false;
      if (!identical(antes, copiaAuto)) notifyListeners();
    }
  }

  Future<void> _regrava() async {
    do {
      _copiaDeNovo = false;
      final json = store.exportJson(), marca = await _marca(json);
      if (marca == copiaAuto?.marca && copiaAuto?.falhaDesde == null && !(copiaAuto?.perdida ?? false)) break;
      final bytes = await compute(_encryptCom, [json, (await Native.copiaChave())!]);
      if (!hasProfile) return; // apagou tudo no meio: a cópia boa fica como está
      copiaAuto = await Native.copiaGrava(bytes: bytes, marca: marca, dia: store.today());
    } while (_copiaDeNovo && hasProfile && copiaAuto != null);
  }

  static Future<String> _marca(String json) async => base64Encode((await Sha256().hash(utf8.encode(json))).bytes);

  /// Prepara a primeira cópia (a conta da senha leva alguns segundos). Sem [password], usa a mesma senha de antes, para só mudar o lugar.
  /// Devolve o que falta para gravar: a pessoa escolher onde.
  Future<Future<bool> Function()> preparaCopia({String? password}) async {
    final json = store.exportJson(), marca = await _marca(json);
    final chave = password == null ? (await Native.copiaChave())! : await compute(_chaveDe, password);
    final bytes = await compute(_encryptCom, [json, chave]);
    return () async {
      final c = await _naFila(() => Native.copiaEscolhe(nome: Backup.fileAuto, bytes: bytes, chave: chave, marca: marca, dia: store.today()));
      if (c == null) return false;
      copiaAuto = c;
      notifyListeners();
      return true;
    };
  }

  Future<bool> confereSenhaDaCopia(String password) async => compute(_confere, [password, (await Native.copiaChave())!]);

  Future<void> trocaSenhaDaCopia(String password) async {
    final chave = await compute(_chaveDe, password);
    await _naFila(() async {
      final json = store.exportJson(), marca = await _marca(json);
      copiaAuto = await Native.copiaGrava(bytes: await compute(_encryptCom, [json, chave]), marca: marca, dia: store.today(), chave: chave);
    });
    notifyListeners();
  }

  Future<void> desligaCopia() async {
    _copiaTimer?.cancel();
    await _naFila(Native.copiaDesliga);
    copiaAuto = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _copiaTimer?.cancel();
    super.dispose();
  }

  /// Apaga tudo deste celular (para passar o aparelho adiante).
  Future<void> eraseAll() async {
    _copiaTimer?.cancel();
    copiaAuto = null; // o arquivo da cópia automática fica onde está, sem ser regravado
    await store.eraseAll();
    await Native.setReminder(on: false, day: 5);
    await Native.setMaturities(const []);
    await Native.setBirthdays(const []);
    await Native.setInterest(const []);
    try {
      await _naFila(Native.copiaDesliga);
      copiaAuto = null;
    } catch (_) {/* sem os dados, não há mais o que copiar */}
    try {
      await Native.limpaCompartilhados();
    } catch (_) {/* o Android limpa o cache sozinho */}
    data = null;
    carteira = null;
    notifyListeners();
  }

  /// Lembrete e vencimentos no celular, refeitos sempre que os dados mudam.
  void _syncPhone() {
    final d = data!, c = carteira!;
    Native.setBirthdays([
      for (final a in d.aniversarios)
        if (a.lembrar) {'id': a.id, 'dia': a.dia, 'nome': a.nome},
    ]).ignore();
    Native.setMaturities([
      for (final t in d.titulos)
        if (t.vencimento != null && t.vencimento!.compareTo(d.hoje) >= 0 && c.snapOf(t).gross > 0.005)
          {'id': t.id, 'data': t.vencimento, 'nome': t.nome},
    ]).ignore();
    avisaValores();
  }

  /// Os avisos que podem levar valores (o lembrete do mês e os juros), refeitos também quando a pessoa esconde ou mostra os valores.
  void avisaValores() {
    final d = data;
    if (d == null) return;
    String? doneMonth;
    for (final m in d.movs) {
      if (m.tipo == 'aplicacao' && (doneMonth == null || m.data.substring(0, 7).compareTo(doneMonth) > 0)) doneMonth = m.data.substring(0, 7);
    }
    Native.setReminder(on: d.pessoa.lembreteAtivo, day: d.pessoa.diaLembrete, doneMonth: doneMonth, amounts: valoresDoLembrete()).ignore();
    Native.setInterest(avisosDeJuros()).ignore();
  }

  /// Quanto o plano pede em cada mês (AAAA-MM: "R\$ 1.200"). Vazio com os valores escondidos: o lembrete vai sem o valor.
  Map<String, String> valoresDoLembrete() =>
      discreet.value ? const {} : {for (final MapEntry(key: mes, value: v) in (carteira?.planoPorMes() ?? const <String, double>{}).entries) mes: money0(v)};

  List<Map<String, Object?>> avisosDeJuros() => [
        for (final (t, data, valor) in carteira?.jurosParaAvisar() ?? const <(Titulo, String, double)>[])
          {'id': t.id, 'data': data, 'nome': t.nome, 'valor': discreet.value ? null : money0(valor)},
      ];
}

Future<Uint8List> _encrypt(List<Object> a) => Backup.encrypt(a[0] as String, a[1] as String);
Future<Uint8List> _encryptCom(List<String> a) => Backup.encryptCom(a[0], ChaveCopia.deTexto(a[1]));
Future<String> _chaveDe(String password) async => (await Backup.chaveDe(password)).texto();
Future<bool> _confere(List<String> a) => Backup.confere(a[0], ChaveCopia.deTexto(a[1]));
Future<String> _decrypt(List<Object> a) => Backup.decrypt(a[0] as List<int>, a[1] as String);
