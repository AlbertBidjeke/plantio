// Aprende com as correções: quando a pessoa conserta um campo lido de um comprovante, guarda onde aquele valor estava
// (o rótulo, como "montante da operação") e usa nos próximos comprovantes com o mesmo jeito.
//
// Guarda só o rótulo e uma marca numérica do layout, nunca o texto, os valores ou os nomes que estavam no comprovante.

import 'comprovante.dart';
import 'format.dart';

/// Onde fica um campo nos comprovantes de um banco.
class Regra {
  /// valor, data, vencimento, taxa ou banco.
  final String campo;
  /// O texto que vem antes do valor (sem acento), na mesma linha ou, se [acima], na linha de cima.
  final String rotulo;
  final bool acima;
  /// Na taxa: como o título rende, se a linha não disser.
  final String? indexador;
  /// Como reconhecer o mesmo comprovante: os bancos citados e a marca de cada linha.
  final List<String> bancos;
  final List<int> marcas;
  const Regra({required this.campo, required this.rotulo, required this.acima, this.indexador, required this.bancos, required this.marcas});

  Map<String, Object?> toJson() => {'campo': campo, 'rotulo': rotulo, 'acima': acima, 'indexador': indexador, 'bancos': bancos, 'marcas': marcas};

  /// null se não tiver a forma certa (uma regra estragada é só ignorada: nunca impede de abrir os dados).
  static Regra? fromJson(Object? j) {
    if (j is! Map) return null;
    final campo = j['campo'], rotulo = j['rotulo'], idx = j['indexador'], bancos = j['bancos'], marcas = j['marcas'];
    if (campo is! String || !campos.contains(campo) || rotulo is! String || _rotulo(rotulo) != rotulo) return null;
    if (idx != null && !const {'cdi', 'pre', 'ipca'}.contains(idx)) return null;
    if (bancos is! List || bancos.length > 30 || bancos.any((b) => b is! String || b.length > 40)) return null;
    if (marcas is! List || marcas.length > maxMarcas || marcas.any((m) => m is! int)) return null;
    return Regra(campo: campo, rotulo: rotulo, acima: j['acima'] == true, indexador: idx as String?, bancos: bancos.cast<String>().toList(), marcas: marcas.cast<int>().toList());
  }

  static const campos = {'valor', 'data', 'vencimento', 'taxa', 'banco'};
  static const maxMarcas = 60;
}

const maxRegras = 60, maxApelidos = 60;

/// Tudo o que foi aprendido: as regras e os nomes de banco que a pessoa prefere ("horizonte azul multiplo" -> "Horizonte").
class Aprendido {
  final List<Regra> regras;
  final Map<String, String> apelidos;
  const Aprendido([this.regras = const [], this.apelidos = const {}]);
  bool get vazio => regras.isEmpty && apelidos.isEmpty;

  factory Aprendido.fromJson(Object? j) {
    if (j is! Map) return const Aprendido();
    final r = j['regras'], a = j['apelidos'];
    return Aprendido(
      [if (r is List) for (final x in r.take(maxRegras)) ?Regra.fromJson(x)],
      {
        if (a is Map)
          for (final e in a.entries.take(maxApelidos))
            if (e.key is String && e.value is String && (e.key as String).length <= 60 && (e.value as String).trim().isNotEmpty && (e.value as String).length <= 60) e.key as String: e.value as String,
      },
    );
  }

  Map<String, Object?> toJson() => {'regras': [for (final r in regras) r.toJson()], 'apelidos': apelidos};
}

/// Um rótulo limpo: só palavras. null se não servir (vazio, longo demais, com números).
String? _rotulo(String s) {
  final r = semAcento(s).replaceAll(RegExp(r'r\s?\$'), ' ').replaceAll(RegExp(r'[^a-z0-9+%()/ ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return r.length < 2 || r.length > 40 || RegExp(r'\d').hasMatch(r) || !RegExp(r'[a-z]{2}').hasMatch(r) ? null : r;
}

/// O leitor de imagem troca I, l e 1, ou O e 0: para comparar, são iguais.
String _igual(String s) => s.replaceAll(RegExp(r'[l1|]'), 'i').replaceAll('0', 'o').replaceAll(' ', '');

/// O rótulo de um valor que começa em [pos] na linha [i]: o texto antes dele, ou a linha de cima se ele estiver sozinho.
(String, bool)? _rotuloDe(List<String> ls, int i, int pos) {
  // numa linha com várias colunas, conta só o texto depois do número anterior
  final antes = ls[i].substring(0, pos).split(RegExp(r'[\d%]')).last;
  final r = _rotulo(antes);
  if (r != null) return (r, false);
  if (ls[i].substring(0, pos).trim().replaceAll(RegExp(r'[^a-z0-9]'), '').isNotEmpty || i == 0) return null;
  final cima = _rotulo(ls[i - 1]);
  return cima == null ? null : (cima, true);
}

/// A marca de cada linha: um número feito das palavras dela, que não dá para ler de volta.
Set<int> _marcas(List<String> ls) {
  final out = <int>{};
  for (final l in ls) {
    final r = _rotulo(l.split(RegExp(r'[\d$]')).first.replaceAll(RegExp(r'\br\s*$'), ''));
    if (r == null) continue;
    var h = 7;
    for (final c in _igual(r).codeUnits) {
      h = (h * 31 + c) & 0x3fffffff;
    }
    out.add(h);
    if (out.length == Regra.maxMarcas) break;
  }
  return out;
}

/// O mesmo tipo de comprovante: um banco em comum (se os dois citam algum) e pelo menos metade das linhas iguais.
bool _mesmoLayout(Regra r, Set<String> bancos, Set<int> marcas) {
  if (r.bancos.isNotEmpty && bancos.isNotEmpty && !r.bancos.any(bancos.contains)) return false;
  final comuns = r.marcas.where(marcas.contains).length;
  return comuns >= 2 && comuns * 2 >= {...r.marcas, ...marcas}.length;
}

final _taxa = RegExp(r'(?<![\d.,/])(\d{1,3}(?:[.,]\d{1,4})?)(?![\d/]|[.,]\d)');

/// Os números de uma linha que podem ser uma taxa, com a posição.
List<(int, double)> _taxasEm(String l) => [
      for (final m in _taxa.allMatches(l))
        if (parseRate(m[1]!) case final t? when t > 0 && t <= 300) (m.start, t),
    ];

String? _indexadorNa(String l) => l.contains('ipca')
    ? 'ipca'
    : RegExp(r'\b(cdi|di)\b').hasMatch(l)
        ? 'cdi'
        : null;

/// Lê o comprovante já usando o que a pessoa ensinou.
Comprovante lerComOAprendido(String texto, Aprendido a, {required String hoje}) {
  var c = lerComprovante(texto, hoje: hoje);
  if (a.vazio || c.resgate) return c;
  final originais = linhasDe(texto), ls = [for (final l in originais) semAcento(l)];
  final bancos = bancosEm(ls.join('\n')), marcas = _marcas(ls);

  /// O único valor que está no lugar que a regra diz; se houver dois diferentes, nenhum.
  T? unico<T>(Regra r, List<(int, T)> Function(String l) acha) {
    final vistos = <T>{};
    for (var i = 0; i < ls.length; i++) {
      for (final (pos, v) in acha(ls[i])) {
        final x = _rotuloDe(ls, i, pos);
        if (x != null && x.$2 == r.acima && _igual(x.$1) == _igual(r.rotulo)) vistos.add(v);
      }
    }
    return vistos.length == 1 ? vistos.first : null;
  }

  for (final r in a.regras) {
    if (!_mesmoLayout(r, bancos, marcas)) continue;
    final usados = {...c.aprendidos, r.campo};
    switch (r.campo) {
      case 'valor':
        final v = unico(r, valoresEm);
        if (v != null) c = c.com(cents: v, aprendidos: usados);
      case 'data':
        final d = unico(r, datasEm);
        if (d != null && d.compareTo(hoje) <= 0 && d.compareTo('2000-01-01') >= 0) c = c.com(data: d, aprendidos: usados);
      case 'vencimento':
        final d = unico(r, datasEm);
        if (d != null && d.compareTo(hoje) > 0) c = c.com(vencimento: d, aprendidos: usados);
      case 'taxa':
        final t = unico(r, (l) => [for (final (p, t) in _taxasEm(l)) (p, (t, _indexadorNa(l) ?? r.indexador))]);
        if (t != null && t.$2 != null) c = c.com(taxa: t.$1, indexador: t.$2, aprendidos: usados);
      case 'banco':
        for (var i = 0; i < ls.length; i++) {
          final n = _bancoNoLugar(originais, ls, i, r);
          if (n != null) {
            c = c.com(banco: n, aprendidos: usados);
            break;
          }
        }
    }
  }
  final apelido = c.banco == null ? null : a.apelidos[semAcento(c.banco!)];
  return apelido == null ? c : c.com(banco: apelido, aprendidos: {...c.aprendidos, 'banco'});
}

/// O nome do banco depois do rótulo da regra, na linha [i] ou na de baixo.
String? _bancoNoLugar(List<String> originais, List<String> ls, int i, Regra r) {
  if (r.acima) return i > 0 && _igual(_rotulo(ls[i - 1]) ?? '') == _igual(r.rotulo) ? nomeBanco(originais[i]) : null;
  final x = _depoisDoRotulo(ls[i], r.rotulo);
  return x == null ? null : nomeBanco(originais[i].substring(x));
}

/// Onde começa o que vem depois de [rotulo] no começo da linha.
int? _depoisDoRotulo(String l, String rotulo) {
  final palavras = rotulo.split(' ').map(RegExp.escape).join(r'[^a-z0-9]+');
  final m = RegExp('^$palavras(?![a-z0-9])[^a-z0-9]*').firstMatch(l);
  return m == null || m.end >= l.length ? null : m.end;
}

/// O que a pessoa deixou nos campos ao salvar. null: o campo não apareceu na tela (o título já existia) ou ela não mexeu.
typedef Corrigido = ({int? cents, String? data, String? vencimento, double? taxa, String? indexador, String? banco});

/// Junta ao que já se sabia o que esta correção ensina. Só aprende quando o valor certo está no comprovante, num lugar só;
/// se não estiver, a pessoa quis outro valor e não há o que aprender. Devolve também os campos aprendidos agora.
(Aprendido, Set<String>) aprende(Aprendido antes, Comprovante lido, Corrigido certo) {
  final originais = linhasDe(lido.texto), ls = [for (final l in originais) semAcento(l)];
  final bancos = bancosEm(ls.join('\n')), marcas = _marcas(ls);
  final novas = <Regra>[];
  var apelidos = antes.apelidos;
  if (marcas.length < 2) return (antes, const {}); // texto curto demais para reconhecer da próxima vez

  void lugar<T>(String campo, bool Function(T v) eh, List<(int, T)> Function(String l) acha, {String? indexador}) {
    final lugares = <(String, bool)>{};
    for (var i = 0; i < ls.length; i++) {
      for (final (pos, v) in acha(ls[i])) {
        if (!eh(v)) continue;
        final r = _rotuloDe(ls, i, pos);
        if (r == null) continue;
        lugares.add(r);
      }
    }
    if (lugares.length != 1) return;
    novas.add(Regra(campo: campo, rotulo: lugares.first.$1, acima: lugares.first.$2, indexador: indexador, bancos: bancos.toList(), marcas: marcas.toList()));
  }

  if (certo.cents != null && certo.cents != lido.cents) lugar<int>('valor', (v) => v == certo.cents, valoresEm);
  if (certo.data != null && certo.data != lido.data) lugar<String>('data', (v) => v == certo.data, datasEm);
  if (certo.vencimento != null && certo.vencimento != lido.vencimento) lugar<String>('vencimento', (v) => v == certo.vencimento, datasEm);
  final t = certo.taxa;
  if (t != null && certo.indexador != null && (t != lido.taxa || certo.indexador != lido.indexador)) {
    lugar<double>('taxa', (v) => (v - t).abs() < 0.0001, _taxasEm, indexador: certo.indexador);
  }

  final banco = certo.banco?.trim();
  if (banco != null && banco.length >= 2 && semAcento(banco) != semAcento(lido.banco ?? '')) {
    final alvo = semAcento(banco);
    final palavras = {for (final p in alvo.split(RegExp(r'[^a-z0-9]+'))) if (p.length >= 4 && p != 'banco' && p != 'bank') p};
    if (lido.banco != null && palavras.any(semAcento(lido.banco!).contains)) {
      // o mesmo banco, com o nome que a pessoa prefere
      apelidos = {...apelidos, semAcento(lido.banco!): banco};
    } else {
      final lugares = <(String, bool)>{};
      for (var i = 0; i < ls.length; i++) {
        final pos = ls[i].indexOf(alvo);
        if (pos < 0) continue;
        final r = _rotulo(ls[i].substring(0, pos).replaceAll(RegExp(r'\bbanco\s*$'), ''));
        if (r != null) {
          lugares.add((r, false));
        } else if (i > 0) {
          final cima = _rotulo(ls[i - 1]);
          if (cima != null) lugares.add((cima, true));
        }
      }
      if (lugares.length == 1) {
        final r = Regra(campo: 'banco', rotulo: lugares.first.$1, acima: lugares.first.$2, bancos: bancos.toList(), marcas: marcas.toList());
        // confere se a regra acha mesmo o nome; o que ela lê pode vir mais comprido ("Horizonte Azul Multiplo")
        for (var i = 0; i < ls.length; i++) {
          final n = _bancoNoLugar(originais, ls, i, r);
          if (n == null) continue;
          if (semAcento(n).contains(alvo)) {
            novas.add(r);
            if (semAcento(n) != alvo) apelidos = {...apelidos, semAcento(n): banco};
          }
          break;
        }
      }
    }
  }

  final mudou = {for (final r in novas) r.campo, if (!identical(apelidos, antes.apelidos)) 'banco'};
  if (mudou.isEmpty) return (antes, const {});
  // a correção de agora vale mais do que a antiga, para o mesmo campo do mesmo tipo de comprovante
  final ficam = [
    for (final r in antes.regras)
      if (!novas.any((n) => n.campo == r.campo) || !_mesmoLayout(r, bancos, marcas)) r,
  ];
  final regras = [...ficam, ...novas], nomes = apelidos.entries.toList();
  return (
    Aprendido(
      regras.length > maxRegras ? regras.sublist(regras.length - maxRegras) : regras,
      Map.fromEntries(nomes.length > maxApelidos ? nomes.sublist(nomes.length - maxApelidos) : nomes),
    ),
    mudou,
  );
}
