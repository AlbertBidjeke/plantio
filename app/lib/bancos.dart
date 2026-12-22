// Atalhos para os apps dos bancos: quais apps do celular parecem ser de banco e quais são dos bancos da carteira.

import 'comprovante.dart';
import 'model.dart';

/// Palavras do nome de bancos e corretoras. Só servem para pôr na frente: quem não estiver aqui aparece em "todos os apps".
const _nomes = {
  'banco', 'bank', 'corretora', 'investimentos', 'investimento', 'invest', 'tesouro', 'financeira', 'cooperativa', //
  'nubank', 'nu', 'itau', 'bradesco', 'santander', 'caixa', 'bb', 'inter', 'xp', 'btg', 'pactual', 'c6', 'neon', 'next', 'pan',
  'rico', 'clear', 'genial', 'agora', 'orama', 'toro', 'warren', 'avenue', 'ion', 'b3', 'digio', 'bmg', 'bv', 'brb', 'pagbank',
  'pagseguro', 'picpay', 'sicoob', 'sicredi', 'unicred', 'cresol', 'ailos', 'safra', 'daycoval', 'sofisa', 'pine', 'banrisul',
  'banestes', 'banese', 'banpara', 'agibank', 'mercantil', 'modal', 'nomad', 'wise', 'stone', 'rendimento',
};
const _pedacos = ['banco', 'bank', 'itau', 'bradesco', 'santander', 'sicoob', 'sicredi', 'btgpactual', 'mercadopago', 'tesourodireto'];

/// Palavras que não dizem qual é o banco.
const _comuns = {'banco', 'bank', 'corretora', 'investimentos', 'investimento', 'invest', 'financeira', 'cooperativa', 'digital', 'brasil', 'app', 'cartao', 'conta', 'sa', 'de', 'do', 'da', 'dos', 'e', 's', 'a', 'economica', 'federal', 'mercado'};

Set<String> _palavras(String s) => {for (final p in semAcento(s).split(RegExp('[^a-z0-9]+'))) if (p.isNotEmpty) p};

bool pareceBanco(AppBanco a) {
  if (_palavras(a.nome).any(_nomes.contains)) return true;
  final junto = '${semAcento(a.nome).replaceAll(' ', '')} ${a.pacote.toLowerCase()}';
  return _pedacos.any(junto.contains);
}

/// O app é de um dos [bancos] da carteira? "Banco Inter S.A." casa com "Inter"; "Banco do Brasil", com "BB" ou "Banco do Brasil".
bool ehDaCarteira(AppBanco a, Iterable<String> bancos) {
  final app = _palavras(a.nome), nomeApp = semAcento(a.nome);
  for (final b in bancos) {
    final nome = semAcento(b).trim();
    if (nome.contains('banco do brasil') || nome == 'bb') {
      if (nomeApp.contains('banco do brasil') || app.contains('bb')) return true;
      continue;
    }
    if (_palavras(b).contains('nu') && app.contains('nubank')) return true;
    if (_palavras(b).difference(_comuns).any((p) => p.length >= 2 && app.contains(p))) return true;
  }
  return false;
}

/// Os apps do celular em ordem de utilidade: os dos bancos da carteira, os outros que parecem banco e o resto, por nome.
({List<AppBanco> carteira, List<AppBanco> bancos, List<AppBanco> outros}) separaApps(Iterable<AppBanco> apps, Iterable<String> instituicoes) {
  final r = (carteira: <AppBanco>[], bancos: <AppBanco>[], outros: <AppBanco>[]);
  final ordem = [...apps]..sort((a, b) => semAcento(a.nome).compareTo(semAcento(b.nome)));
  for (final a in ordem) {
    (!pareceBanco(a) && !ehDaCarteira(a, instituicoes) ? r.outros : (ehDaCarteira(a, instituicoes) ? r.carteira : r.bancos)).add(a);
  }
  return r;
}

bool pareceTesouro(AppBanco a) => _palavras(a.nome).contains('tesouro');

/// O título é deste app? O do Tesouro cuida de todos os títulos do Tesouro; os outros, dos títulos do mesmo banco.
bool tituloDoApp(AppBanco a, Titulo t) =>
    (pareceTesouro(a) && t.produto.startsWith('tesouro')) || (t.instituicao != null && ehDaCarteira(a, [t.instituicao!]));

/// O banco que emite os títulos vendidos neste app. null se não der para saber: corretora e banco de investimento
/// vendem títulos de vários bancos, e é o emissor que conta para a garantia do FGC.
String? emissorDoApp(AppBanco a) {
  final p = _palavras(a.nome);
  if (p.any(const {'corretora', 'investimentos', 'investimento', 'invest', 'xp', 'btg'}.contains)) return null;
  if (p.contains('caixa')) return 'Caixa';
  final nome = semAcento(a.nome);
  final achados = {...bancosEm(nome), ...bancosEm('banco $nome')};
  return achados.length == 1 ? achados.single : null;
}

/// O banco aberto pelo atalho, para perguntar na volta se houve aporte. Fica só na memória.
class IdaAoBanco {
  static const minimo = Duration(seconds: 20), maximo = Duration(minutes: 30); // foi só um toque errado; já é outro assunto
  static ({AppBanco banco, DateTime quando})? _ida;

  static void saiu(AppBanco b, {DateTime? agora}) => _ida = (banco: b, quando: agora ?? DateTime.now());
  static void esquece() => _ida = null;

  /// De qual banco a pessoa acabou de voltar (vale uma vez só).
  static AppBanco? voltou({DateTime? agora}) {
    final i = _ida;
    _ida = null;
    if (i == null) return null;
    final fora = (agora ?? DateTime.now()).difference(i.quando);
    return fora >= minimo && fora <= maximo ? i.banco : null;
  }
}
