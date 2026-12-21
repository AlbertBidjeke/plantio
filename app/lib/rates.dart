// Selic e IPCA, buscados pelo próprio celular, sem servidor.
// - Selic diária (série 11 do Banco Central, % ao dia): o histórico desde 2016 já vem dentro do app
//   (assets/taxas.json, refeito a cada versão) e o celular busca só os dias que faltam.
// - IPCA mensal (IBGE, tabela 1737, variável 63, % no mês).
// Sem internet, o app usa o que já tem: os dias sem Selic publicada repetem a última taxa (marcados
// como estimados) até o Banco Central publicar.
// Este arquivo não depende do Flutter: o tool/taxas.dart usa o mesmo código para refazer o histórico.

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'business_days.dart';
import 'dates.dart';
import 'model.dart';

const selicDesde = '2016-01-01';

class RateBook {
  /// Dias com a Selic publicada pelo Banco Central (AAAA-MM-DD -> % ao dia).
  final Map<String, double> selic;

  /// AAAA-MM -> % no mês.
  final Map<String, double> ipca;

  /// Última vez que tentou buscar (para não insistir a cada abertura).
  String? triedSelic, triedIpca;

  RateBook(this.selic, this.ipca, {this.triedSelic, this.triedIpca});

  factory RateBook.empty() => RateBook({}, {});

  /// Formato do arquivo: {"selic": [["2026-12-18", 0.05], ...], "ipca": [["2026-11", 0.18], ...]}
  factory RateBook.fromJson(Map<String, dynamic> j) {
    final selic = <String, double>{};
    for (final x in (j['selic'] as List?) ?? const []) {
      final d = x[0], t = x[1];
      if (d is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) && t is num && t > 0 && t < 1) selic[d] = t.toDouble();
    }
    final ipca = <String, double>{};
    for (final x in (j['ipca'] as List?) ?? const []) {
      final m = x[0], v = x[1];
      if (m is String && RegExp(r'^\d{4}-\d{2}$').hasMatch(m) && v is num && v.abs() < 50) ipca[m] = v.toDouble();
    }
    return RateBook(selic, ipca, triedSelic: j['tentou_selic'] as String?, triedIpca: j['tentou_ipca'] as String?);
  }

  Map<String, dynamic> toJson() {
    final s = selic.keys.toList()..sort();
    final i = ipca.keys.toList()..sort();
    return {
      'selic': [for (final d in s) [d, selic[d]]],
      'ipca': [for (final m in i) [m, ipca[m]]],
      'tentou_selic': ?triedSelic,
      'tentou_ipca': ?triedIpca,
    };
  }

  /// Junta outro livro (o que vem dentro do app com o guardado no celular): fica o mais completo.
  void merge(RateBook other) {
    selic.addAll(other.selic);
    ipca.addAll(other.ipca);
    triedSelic ??= other.triedSelic;
    triedIpca ??= other.triedIpca;
  }

  String? get lastSelic => selic.isEmpty ? null : selic.keys.reduce((a, b) => a.compareTo(b) > 0 ? a : b);
  String? get lastIpca => ipca.isEmpty ? null : ipca.keys.reduce((a, b) => a.compareTo(b) > 0 ? a : b);

  /// Selic de [from] até [today], com os dias úteis ainda sem publicação preenchidos pela última taxa (estimados).
  List<SelicDay> selicDays({required String from, required String today}) {
    final keys = selic.keys.where((d) => d.compareTo(from) >= 0 && d.compareTo(today) <= 0).toList()..sort();
    final out = [for (final d in keys) SelicDay(d, selic[d]!)];
    final last = lastSelic;
    if (last == null) return out;
    final rate = selic[last]!;
    var d = addDays(last, 1);
    if (d.compareTo(from) < 0) d = from;
    for (; d.compareTo(today) <= 0; d = addDays(d, 1)) {
      if (isBusinessDay(parseIso(d))) out.add(SelicDay(d, rate, true));
    }
    return out;
  }

  /// O que falta buscar: algum dia útil antes de hoje sem Selic, ou o IPCA do mês passado.
  bool needsSelic(String today) {
    final last = lastSelic;
    if (last == null) return true;
    for (var d = addDays(last, 1); d.compareTo(today) < 0; d = addDays(d, 1)) {
      if (isBusinessDay(parseIso(d))) return true;
    }
    return false;
  }

  bool needsIpca(String today) {
    final last = lastIpca;
    return last == null || last.compareTo(addMonths(today.substring(0, 7), -1)) < 0;
  }
}

/// Busca as taxas na internet (Banco Central e IBGE).
class RateFetcher {
  final http.Client client;
  RateFetcher([http.Client? client]) : client = client ?? http.Client();

  static const _headers = {'Accept': 'application/json', 'User-Agent': 'Plantio/1.0'};

  /// Selic diária entre duas datas. O Banco Central entrega no máximo 10 anos por pedido: pede de 5 em 5.
  /// Devolve null se algum pedido falhar.
  Future<Map<String, double>?> selic(String from, String to) async {
    String br(String d) => '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
    final out = <String, double>{};
    for (var de = from; de.compareTo(to) <= 0;) {
      var ate = addDays('${int.parse(de.substring(0, 4)) + 5}${de.substring(4)}', -1);
      if (ate.compareTo(to) > 0) ate = to;
      http.Response? r;
      // com a data final num dia ainda sem Selic publicada o Banco Central às vezes responde 304: tenta terminando antes
      for (var volta = 0; volta <= 4; volta++) {
        final ate2 = addDays(ate, -volta);
        if (ate2.compareTo(de) < 0) break;
        final url = 'https://api.bcb.gov.br/dados/serie/bcdata.sgs.11/dados?formato=json&dataInicial=${br(de)}&dataFinal=${br(ate2)}';
        try {
          r = await client.get(Uri.parse(url), headers: _headers).timeout(const Duration(seconds: 25));
        } catch (_) {
          r = null;
        }
        if (r?.statusCode != 304) break;
      }
      // período sem dia útil (um feriado só): o Banco Central responde 404
      if (r?.statusCode == 404) {
        de = addDays(ate, 1);
        continue;
      }
      if (r == null || r.statusCode != 200) return null;
      Object? lista;
      try {
        lista = jsonDecode(utf8.decode(r.bodyBytes));
      } catch (_) {
        return null;
      }
      for (final x in lista is List ? lista : const []) {
        if (x is! Map) continue;
        final p = '${x['data']}'.split('/');
        if (p.length != 3) continue;
        final d = '${p[2]}-${p[1]}-${p[0]}';
        final t = double.tryParse('${x['valor']}');
        if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) && t != null && t > 0 && t < 1) out[d] = t;
      }
      de = addDays(ate, 1);
    }
    return out;
  }

  /// IPCA dos últimos [months] meses. null se o IBGE não responder.
  Future<Map<String, double>?> ipca(int months) async {
    final url = 'https://servicodados.ibge.gov.br/api/v3/agregados/1737/periodos/-$months/variaveis/63?localidades=N1%5Ball%5D';
    try {
      final r = await client.get(Uri.parse(url), headers: _headers).timeout(const Duration(seconds: 25));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final serie = j[0]['resultados'][0]['series'][0]['serie'] as Map;
      final out = <String, double>{};
      serie.forEach((p, v) {
        final x = double.tryParse('$v');
        if (RegExp(r'^\d{6}$').hasMatch('$p') && x != null && x.abs() < 50) out['${'$p'.substring(0, 4)}-${'$p'.substring(4)}'] = x;
      });
      return out;
    } catch (_) {
      return null;
    }
  }

  /// Traz o livro para hoje. Tenta no máximo a cada 3 horas (Selic) e 12 horas (IPCA).
  /// Devolve true se algo novo chegou.
  Future<bool> refresh(RateBook book, {required String today, DateTime? now}) async {
    final agora = (now ?? DateTime.now()).toUtc();
    bool recente(String? quando, int horas) {
      final t = quando == null ? null : DateTime.tryParse(quando);
      return t != null && agora.difference(t).inHours < horas && !agora.isBefore(t);
    }

    var mudou = false;
    if (book.needsSelic(today) && !recente(book.triedSelic, 3)) {
      book.triedSelic = agora.toIso8601String();
      final last = book.lastSelic;
      final novos = await selic(last == null ? selicDesde : addDays(last, 1), today);
      if (novos != null && novos.isNotEmpty) {
        book.selic.addAll(novos);
        mudou = true;
      }
    }
    if (book.needsIpca(today) && !recente(book.triedIpca, 12)) {
      book.triedIpca = agora.toIso8601String();
      final novos = await ipca(book.ipca.isEmpty ? 140 : 24);
      if (novos != null && novos.isNotEmpty) {
        book.ipca.addAll(novos);
        mudou = true;
      }
    }
    return mudou;
  }
}
