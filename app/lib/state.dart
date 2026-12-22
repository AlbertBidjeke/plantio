import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'backup.dart';
import 'carteira.dart';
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

  /// Apaga tudo deste celular (para passar o aparelho adiante).
  Future<void> eraseAll() async {
    await store.eraseAll();
    await Native.setReminder(on: false, day: 5);
    await Native.setMaturities(const []);
    await Native.setBirthdays(const []);
    await Native.setInterest(const []);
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
Future<String> _decrypt(List<Object> a) => Backup.decrypt(a[0] as List<int>, a[1] as String);
