// Refaz assets/taxas.json: Selic diária desde 2016 (Banco Central) e IPCA mensal (IBGE).
// O app já nasce com esse histórico e só busca o que faltar. O publicar.ps1 roda isto antes de cada versão.
//
// Uso (na pasta app):  dart run tool/taxas.dart

import 'dart:convert';
import 'dart:io';

import 'package:plantio/dates.dart';
import 'package:plantio/rates.dart';

Future<void> main() async {
  final f = File('assets/taxas.json');
  final book = f.existsSync() ? RateBook.fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>) : RateBook.empty();
  final fetch = RateFetcher();
  final hoje = todayBr();
  // confere o histórico inteiro de novo (corrige qualquer dia que tenha mudado)
  final selic = await fetch.selic(selicDesde, hoje);
  if (selic == null || selic.length < 2000) {
    stderr.writeln('O Banco Central não respondeu direito (${selic?.length ?? 0} dias). Nada mudou.');
    exit(1);
  }
  final ipca = await fetch.ipca(140);
  if (ipca == null || ipca.length < 100) {
    stderr.writeln('O IBGE não respondeu direito (${ipca?.length ?? 0} meses). Nada mudou.');
    exit(1);
  }
  final novo = RateBook(selic, {...book.ipca, ...ipca});
  final json = novo.toJson()
    ..remove('tentou_selic')
    ..remove('tentou_ipca');
  f.writeAsStringSync(jsonEncode(json));
  stdout.writeln('Selic: ${selic.length} dias (até ${novo.lastSelic}). IPCA: ${novo.ipca.length} meses (até ${novo.lastIpca}).');
  fetch.client.close();
}
