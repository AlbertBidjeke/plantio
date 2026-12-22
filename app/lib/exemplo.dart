// Dados de exemplo para testar no computador (build com --dart-define=EXEMPLO=true). Nunca aparece no APK.

import 'dates.dart';
import 'model.dart';
import 'state.dart';

const exampleMode = bool.fromEnvironment('EXEMPLO', defaultValue: false);

/// Apps inventados, para ver a escolha dos bancos no computador.
const appsDeExemplo = [
  AppBanco('br.exemplo.azul', 'Banco Azul'),
  AppBanco('br.exemplo.rosa', 'Banco Rosa'),
  AppBanco('br.exemplo.verde', 'Banco Verde'),
  AppBanco('br.exemplo.tesouro', 'Tesouro Direto'),
  AppBanco('br.exemplo.corretora', 'Corretora Sol Nascente'),
  AppBanco('br.exemplo.fotos', 'Fotos'),
  AppBanco('br.exemplo.receitas', 'Receitas'),
];

/// Helena, 58 anos: sete títulos e duas metas, com datas relativas a hoje.
Future<void> seedExample(AppState s) async {
  final hoje = s.store.today();
  final dia = int.parse(hoje.substring(8, 10)).clamp(1, 28).toString().padLeft(2, '0');
  String mesesAtras(int n) => '${addMonths(hoje.substring(0, 7), -n)}-$dia';
  String mesesFrente(int n) => '${addMonths(hoje.substring(0, 7), n)}-$dia';
  final st = s.store;
  await s.run(() async {
    await st.create('Helena');
    final viagem = await st.saveMeta(name: 'Viagem a Portugal', targetCents: 30000 * 100, deadline: addMonths(hoje.substring(0, 7), 9));
    final reforma = await st.saveMeta(name: 'Reforma da cozinha', targetCents: 35000 * 100, deadline: addMonths(hoje.substring(0, 7), 15));
    Future<int> t(String nome, String produto, String idx, double? taxa, String? venc, int reais, String data, {int? meta, String? banco, String? saque, String? juros}) => st.createTitulo(
          {'nome': nome, 'produto': produto, 'indexador': idx, 'taxa': taxa, 'vencimento': venc, 'instituicao': banco, 'meta_id': meta, 'saque': saque, 'juros': juros},
          date: data,
          cents: reais * 100,
        );
    final selic = await t('Tesouro Selic 2031', 'tesouro_selic', 'selic', 0, '2031-03-01', 100000, mesesAtras(36));
    for (var i = 5; i >= 1; i--) {
      await st.addMov(selic, type: 'aplicacao', date: mesesAtras(i), cents: 1500 * 100);
    }
    await t('CDB Banco Azul ${addDays(hoje, 23).substring(0, 4)}', 'cdb', 'cdi', 110, addDays(hoje, 23), 50000, mesesAtras(24), banco: 'Banco Azul');
    await t('CDB Banco Azul ${mesesFrente(36).substring(0, 4)}', 'cdb', 'pre', 13.2, mesesFrente(36), 60000, mesesAtras(18), banco: 'Banco Azul', juros: 'mensal');
    await t('LCI Banco Verde ${mesesFrente(16).substring(0, 4)}', 'lci_lca', 'cdi', 94, mesesFrente(16), 85000, mesesAtras(12), banco: 'Banco Verde', saque: 'vencimento');
    await t('Tesouro IPCA+ com juros 2035', 'tesouro_ipca', 'ipca', 6.4, '2035-05-15', 100000, mesesAtras(36), juros: 'semestral');
    await t('CDB Banco Rosa ${mesesFrente(10).substring(0, 4)}', 'cdb', 'cdi', 105, mesesFrente(10), 15000, mesesAtras(10), meta: viagem, banco: 'Banco Rosa', saque: 'sempre');
    await t('Tesouro Selic 2029', 'tesouro_selic', 'selic', 0, '2029-03-01', 12000, mesesAtras(8), meta: reforma);
  });
}
