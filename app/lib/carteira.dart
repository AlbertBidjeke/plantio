// A carteira inteira: total, renda mensal, caminho até a renda desejada, metas, FGC e vencimentos.
// Tudo a partir dos registros e das taxas oficiais, calculado no celular.

import 'dart:math' as math;

import 'calc.dart';
import 'dates.dart';
import 'model.dart';

/// Limite do FGC por banco (CDB e LCI/LCA somados).
const fgcLimit = 250000.0;

enum MetaStatus { concluida, noRitmo, atrasada, semPrazo }

class MetaInfo {
  final Meta meta;
  final double value; // líquido dos títulos ligados à meta
  final double needed; // quanto guardar por mês até o prazo (0: já chega lá rendendo)
  final double recent; // média aplicada por mês nos últimos 3 meses nos títulos da meta
  final MetaStatus status;
  const MetaInfo(this.meta, this.value, this.needed, this.recent, this.status);
  double get progress => meta.alvo <= 0 ? 0 : math.min(1.0, value / meta.alvo);
}

class FgcBank {
  final String name;
  final double value;
  const FgcBank(this.name, this.value);
  double get share => value / fgcLimit;
}

class MonthEarn {
  final String month; // AAAA-MM
  final double earned; // rendimento bruto do mês
  const MonthEarn(this.month, this.earned);
}

/// Um título de onde dá para tirar o dinheiro de que a pessoa precisa, e o que isso custa.
class OpcaoResgate {
  final Titulo t;
  final ContaResgate conta;
  final double rendaPerdida; // quanto a renda por mês diminui
  final bool venceu;
  final int? diasIof, diasIr; // quantos dias faltam para acabar o IOF ou para o imposto cair (até 30)
  const OpcaoResgate(this.t, this.conta, this.rendaPerdida, {this.venceu = false, this.diasIof, this.diasIr});
}

/// Os valores do plano corrigidos, em centavos, e quanto os preços subiram de [desde] até o mês antes de [ate].
typedef CorrecaoDoPlano = ({double alta, String desde, String ate, int? total, int? renda, int? outras});

class Carteira {
  final AppData d;
  late final Curves curves = Curves(d.selic, d.ipca);
  late final Map<int, TituloCalc> calcs = {
    for (final t in d.titulos) t.id: TituloCalc(t, [for (final m in d.movs) if (m.tituloId == t.id) m], curves.of(t.indexador, t.taxa), ipca: t.juros != null && t.indexador == 'ipca' ? curves.of('ipca', 0) : null),
  };

  Carteira(this.d);

  String get hoje => d.hoje;

  Snap snapOf(Titulo t, [String? date]) => calcs[t.id]!.at(date ?? hoje);

  Snap total([String? date]) => d.titulos.fold(Snap.zero, (a, t) => a + snapOf(t, date));

  /// Títulos ainda com dinheiro (os zerados e os já resgatados ficam de fora das listas).
  List<Titulo> get abertos => [for (final t in d.titulos) if (snapOf(t).gross > 0.005) t];

  bool vencido(Titulo t) => t.vencimento != null && t.vencimento!.compareTo(hoje) < 0;

  /// Rendimento líquido de um mês, hoje, de um título (0,0089 = 0,89% ao mês).
  double netMonthlyRate(Titulo t) {
    if (vencido(t)) return 0; // venceu: o dinheiro parou de render até ser reaplicado
    final r = curves.monthlyRate(t.indexador, t.taxa);
    return r * (1 - calcs[t.id]!.irLongoPrazo(hoje));
  }

  /// O mesmo, para um dinheiro novo aplicado em [data] num título que já existe.
  double netMonthlyRateNova(Titulo t, String data) => vencido(t) ? 0 : curves.monthlyRate(t.indexador, t.taxa) * (1 - (t.irFixo(data) ?? longTermIr));

  /// Quanto o dinheiro rende por mês, já sem o imposto de longo prazo.
  double rendaMensal() => d.titulos.fold(0.0, (a, t) => a + snapOf(t).gross * netMonthlyRate(t));

  /// O que o título rende em um mês, sem contar a inflação (que não é paga com os juros).
  double _realMensal(Titulo t) => t.indexador == 'ipca' ? curves.monthlyRate('pre', t.taxa) : curves.monthlyRate(t.indexador, t.taxa);

  /// De tudo o que o título rende por mês, a parte que cai na conta (juros mensais ou semestrais, na média do mês).
  double caiNaConta(Titulo t) {
    if (t.juros == null || vencido(t)) return 0;
    return calcs[t.id]!.jurosPorMes(hoje, _realMensal(t)).clamp(0.0, math.max(0.0, snapOf(t).gross * netMonthlyRate(t))).toDouble();
  }

  double rendaNaConta() => d.titulos.fold(0.0, (a, t) => a + caiNaConta(t));

  /// O próximo pagamento de juros de um título: quando e quanto, já sem imposto. null: não paga, ou não paga mais.
  (String, double)? proximoJuros(Titulo t) => t.juros == null ? null : calcs[t.id]!.proximoJuros(hoje, _realMensal(t));

  /// Os juros de hoje e os dos próximos dois anos, para o celular avisar no dia mesmo que o app não seja aberto.
  List<(Titulo, String, double)> jurosParaAvisar() => [
        for (final t in d.titulos)
          if (t.juros != null) ...[
            if (calcs[t.id]!.jurosAte(hoje).where((j) => j.data == hoje).fold(0.0, (a, j) => a + j.liquido) case final v when v > 0.005) (t, hoje, v),
            for (final (data, v) in calcs[t.id]!.futurosJuros(hoje, _realMensal(t), n: t.juros == 'mensal' ? 24 : 4)) (t, data, v),
          ],
      ];

  /// Os próximos juros de todos os títulos, do mais próximo ao mais distante.
  List<(Titulo, String, double)> proximosJuros() => [
        for (final t in d.titulos)
          if (proximoJuros(t) case (final data, final valor)?) (t, data, valor),
      ]..sort((a, b) => a.$2.compareTo(b.$2));

  /// Renda média por real guardado (para projetar). Sem nada guardado: 100% do CDI, com IR.
  double avgNetMonthlyRate() {
    final g = total().gross;
    if (g <= 0) return curves.monthlyRate('cdi', 100) * (1 - longTermIr);
    return rendaMensal() / g;
  }

  /// A inflação dos últimos 12 meses, por mês (sem contar queda de preços).
  double get _inflacaoMes => math.max(0.0, math.pow(1 + ipca12m(d.ipca), 1 / 12) - 1);

  /// Renda mensal acima da inflação (o que sobra depois de repor o poder de compra).
  double rendaReal() => gastoSemPerder(total().gross);

  // --- o plano: tudo em dinheiro de hoje ---

  /// Quanto um total renderia por mês, com os títulos e as taxas de hoje.
  double rendaDe(double total) => total * avgNetMonthlyRate();

  /// Quanto dá para gastar por mês sem esse total perder valor.
  double gastoSemPerder(double total) => total * ((1 + avgNetMonthlyRate()) / (1 + _inflacaoMes) - 1);

  /// O total que rende [renda] por mês. null: as taxas não rendem nada.
  double? totalPara(double renda) {
    final r = avgNetMonthlyRate();
    return r <= 0 ? null : renda / r;
  }

  /// O total que o plano pede e quanto do caminho já foi: pelo total guardado ou pela renda.
  ({double? total, double feito}) plano() {
    final p = d.pessoa;
    if (p.totalAlvoCents case final t?) return (total: t / 100, feito: total().gross / (t / 100));
    return (total: totalPara(p.rendaAlvo), feito: p.rendaAlvo <= 0 ? 0 : rendaMensal() / p.rendaAlvo);
  }

  /// Um ano ou mais depois de dito, o plano vale menos: quanto os preços subiram e os valores que compram o mesmo de antes.
  /// null: ainda não é hora, os preços não subiram ou a pessoa não tem um plano.
  CorrecaoDoPlano? correcaoDoPlano() {
    final p = d.pessoa, desde = p.planoDesde;
    if (desde == null || p.objetivo == 'metas') return null;
    var mes = desde, f = 1.0, n = 0;
    while (mes.compareTo(hoje.substring(0, 7)) < 0) {
      final x = d.ipca[mes];
      if (x == null) break; // ainda não publicada
      f *= 1 + x / 100;
      mes = addMonths(mes, 1);
      n++;
    }
    if (n < 12) return null;
    int? corrige(int? cents, int maximo) {
      if (cents == null || cents == 0) return null;
      final v = cents / 100 * f;
      final passo = v >= 100000 ? 1000 : (v >= 1000 ? 10 : 1);
      return math.min(maximo, (v / passo).round() * passo * 100);
    }

    final total = corrige(p.totalAlvoCents, 10000000000);
    final renda = p.porTotal ? null : corrige(p.rendaAlvoCents, 100000000);
    final outras = p.porTotal ? null : corrige(p.outrasRendasCents, 100000000);
    if ((total ?? renda!) <= (p.totalAlvoCents ?? p.rendaAlvoCents)) return null;
    return (alta: f - 1, desde: desde, ate: mes, total: total, renda: renda, outras: outras);
  }

  /// Mês (AAAA-MM) em que o guardado compra o que [alvo] compra hoje, guardando [monthly] por mês. null: mais de 50 anos.
  String? mesQueChega(double alvo, double monthly) {
    final r = avgNetMonthlyRate(), i = _inflacaoMes;
    var v = total().gross, need = alvo;
    final start = hoje.substring(0, 7);
    if (v >= need) return start;
    for (var k = 1; k <= 600; k++) {
      v = v * (1 + r) + monthly;
      need *= 1 + i;
      if (v >= need) return addMonths(start, k);
    }
    return null;
  }

  /// Quanto guardar por mês para chegar a [alvo] (em dinheiro de hoje) no mês [ym], arredondado para cima. 0: chega só rendendo.
  /// [espera]: começando daqui a tantos meses, sem guardar nada até lá.
  double porMesAte(double alvo, String ym, {int espera = 0}) {
    final n = math.max(1, monthsBetween(hoje.substring(0, 7), ym)), vezes = math.max(1, n - espera);
    final r = avgNetMonthlyRate(), cresce = math.pow(1 + r, n);
    final falta = alvo * math.pow(1 + _inflacaoMes, n) - total().gross * cresce;
    if (falta <= 0) return 0;
    final v = r.abs() < 1e-9 ? falta / vezes : falta * r / (math.pow(1 + r, vezes) - 1);
    return (v / 10).ceil() * 10.0;
  }

  /// Quanto a pessoa costuma guardar por mês; sem histórico, R$ 1.000 como exemplo.
  double ritmo() => temMedia ? (avgContribution() / 100).round() * 100.0 : 1000.0;
  bool get temMedia => avgContribution() >= 100;

  /// O plano tem data e a pessoa guarda menos do que ele pede: quanto guarda, quanto falta por mês e quando chega assim.
  /// null: está no ritmo, não há data, ou ainda não é hora de falar disso.
  ({double media, double falta, String prazo, String? chega})? ritmoAtrasado() {
    final p = d.pessoa, mes = hoje.substring(0, 7), prazo = p.planoPrazo;
    if (p.objetivo == 'metas' || prazo == null || prazo.compareTo(mes) <= 0) return null;
    if ((p.ritmoQuietoAte ?? '').compareTo(mes) > 0 || correcaoDoPlano() != null) return null; // um aviso do plano por vez
    final (:total, :feito) = plano();
    if (total == null || feito >= 1) return null;
    // quem guarda de uma vez só, no 13º por exemplo, não está atrasado: vale a melhor das duas médias
    final ultimos = monthlyContributions(n: 13).sublist(0, 12);
    double media(int n) => ultimos.sublist(12 - n).fold(0.0, (a, b) => a + b) / n;
    final guarda = math.max(0.0, math.max(media(3), media(12)));
    final precisa = porMesAte(total, prazo), falta = precisa - guarda;
    if (falta < math.max(50, precisa * 0.1)) return null;
    return (media: guarda, falta: (falta / 10).ceil() * 10.0, prazo: prazo, chega: mesQueChega(total, guarda));
  }

  /// O que o plano com data pede neste mês e nos próximos 11 (AAAA-MM: valor), para o lembrete. Cada um já conta que nada
  /// foi guardado até lá: quando a pessoa registra algo, a lista é refeita. Vazio: sem data, ou o plano não pede mais nada.
  Map<String, double> planoPorMes() {
    final p = d.pessoa, mes = hoje.substring(0, 7), prazo = p.planoPrazo;
    if (p.objetivo == 'metas' || prazo == null || prazo.compareTo(mes) <= 0) return const {};
    final (:total, :feito) = plano();
    if (total == null || feito >= 1 || porMesAte(total, prazo) <= 0) return const {};
    return {for (var k = 0; k < math.min(12, monthsBetween(mes, prazo)); k++) addMonths(mes, k): porMesAte(total, prazo, espera: k)};
  }

  /// Aplicado menos resgatado em cada um dos últimos [n] meses (o atual por último).
  List<double> monthlyContributions({int n = 12, Set<int>? only}) {
    final now = hoje.substring(0, 7);
    final out = List<double>.filled(n, 0);
    for (final m in d.movs) {
      if (only != null && !only.contains(m.tituloId)) continue;
      final k = monthsBetween(m.data.substring(0, 7), now);
      if (k < 0 || k >= n) continue;
      if (m.tipo == 'aplicacao') out[n - 1 - k] += m.valor;
      if (m.tipo == 'resgate') out[n - 1 - k] -= m.valor;
    }
    return out;
  }

  /// Média do que a pessoa guardou por mês nos últimos 6 meses fechados (nunca negativa).
  double avgContribution() {
    final c = monthlyContributions(n: 7);
    final closed = c.sublist(0, 6);
    return math.max(0.0, closed.fold(0.0, (a, b) => a + b) / 6);
  }

  bool contributedThisMonth() => d.movs.any((m) => m.tipo == 'aplicacao' && m.data.startsWith(hoje.substring(0, 7)));

  /// Mês (AAAA-MM) em que a renda mensal chega à desejada (em dinheiro de hoje) guardando [monthly] por mês. null: mais de 50 anos.
  String? monthReaching(double target, double monthly) {
    final t = totalPara(target);
    return t == null ? null : mesQueChega(t, monthly);
  }

  /// Rendimento bruto de cada um dos últimos [n] meses (o atual até hoje).
  List<MonthEarn> monthlyEarnings({int n = 12}) {
    final now = hoje.substring(0, 7);
    final out = <MonthEarn>[];
    for (var k = n - 1; k >= 0; k--) {
      final ym = addMonths(now, -k);
      final from = monthEnd(addMonths(ym, -1));
      final to = k == 0 ? hoje : monthEnd(ym);
      var earned = 0.0;
      for (final t in d.titulos) {
        final c = calcs[t.id]!;
        earned += c.at(to).gross - c.at(from).gross - c.netFlow(from, to);
      }
      out.add(MonthEarn(ym, earned));
    }
    return out;
  }

  /// Rendimento bruto do ano (de 1º de janeiro até hoje, ou o ano inteiro de [year]).
  double earningsOfYear(int year) {
    final from = '${year - 1}-12-31';
    final to = '$year-12-31'.compareTo(hoje) > 0 ? hoje : '$year-12-31';
    var e = 0.0;
    for (final t in d.titulos) {
      final c = calcs[t.id]!;
      e += c.at(to).gross - c.at(from).gross - c.netFlow(from, to);
    }
    return e;
  }

  MetaInfo metaInfo(Meta m) {
    final ids = {for (final t in d.titulos) if (t.metaId == m.id) t.id};
    var value = 0.0;
    for (final t in d.titulos) {
      if (ids.contains(t.id)) value += snapOf(t).net;
    }
    final c = monthlyContributions(n: 4, only: ids);
    final recent = math.max(0.0, (c[0] + c[1] + c[2]) / 3);
    if (value >= m.alvo) return MetaInfo(m, value, 0, recent, MetaStatus.concluida);
    if (m.prazo == null) return MetaInfo(m, value, 0, recent, MetaStatus.semPrazo);
    final n = math.max(1, monthsBetween(hoje.substring(0, 7), m.prazo!));
    final r = avgNetMonthlyRate();
    final grown = value * math.pow(1 + r, n);
    double needed;
    if (grown >= m.alvo) {
      needed = 0;
    } else if (r > 0) {
      needed = (m.alvo - grown) * r / (math.pow(1 + r, n) - 1);
    } else {
      needed = (m.alvo - value) / n;
    }
    final ok = needed <= 0 || recent >= needed * 0.95;
    return MetaInfo(m, value, needed, recent, ok ? MetaStatus.noRitmo : MetaStatus.atrasada);
  }

  /// Dinheiro por banco no FGC (CDB e LCI/LCA), do maior para o menor.
  List<FgcBank> fgc() {
    final byBank = <String, double>{};
    final names = <String, String>{};
    for (final t in d.titulos) {
      if (!t.temFgc) continue;
      final g = snapOf(t).gross;
      if (g <= 0) continue;
      final name = (t.instituicao ?? '').trim();
      final key = name.isEmpty ? '?' : name.toLowerCase();
      names[key] ??= name.isEmpty ? 'Banco sem nome' : name;
      byBank[key] = (byBank[key] ?? 0) + g;
    }
    return [for (final e in byBank.entries) FgcBank(names[e.key]!, e.value)]..sort((a, b) => b.value.compareTo(a.value));
  }

  /// Como fica o banco no FGC se entrarem mais [valor] reais nele. null: sem banco, ou longe do limite (menos de 80%).
  FgcBank? fgcCom(String? banco, double valor) {
    final nome = (banco ?? '').trim();
    if (nome.isEmpty || valor <= 0) return null;
    final atual = fgc().where((b) => b.name.toLowerCase() == nome.toLowerCase()).firstOrNull;
    final x = FgcBank(atual?.name ?? nome, (atual?.value ?? 0) + valor);
    return x.share < 0.8 ? null : x;
  }

  /// Títulos que vencem nos próximos [days] dias, ou que já venceram e ainda têm dinheiro, do mais próximo.
  List<Titulo> vencendo({int days = 30}) {
    final limit = addDays(hoje, days);
    return [
      for (final t in d.titulos)
        if (t.vencimento != null && t.vencimento!.compareTo(limit) <= 0 && snapOf(t).gross > 0.005) t,
    ]..sort((a, b) => a.vencimento!.compareTo(b.vencimento!));
  }

  /// Títulos perto de cair na próxima faixa do IR (até [days] dias), para quem pensa em resgatar: vale a aplicação mais
  /// antiga, que é a primeira a sair.
  List<(Titulo, int)> irSoon({int days = 15}) {
    final out = <(Titulo, int)>[];
    for (final t in d.titulos) {
      if (!t.tabelaRegressiva || snapOf(t).gross <= 0.005) continue;
      final n = daysToNextIrBracket(daysBetween(calcs[t.id]!.openLotDates(hoje).first, hoje));
      if (n != null && n <= days) out.add((t, n));
    }
    return out;
  }

  OpcaoResgate _opcao(Titulo t, double liquido) {
    final k = calcs[t.id]!, total = snapOf(t);
    // o título inteiro: sem isto, o arredondamento deixaria um centavo para trás
    final conta = liquido >= total.net - 0.01 ? k.contaResgate(hoje, total.gross, tudo: true) : k.paraReceber(hoje, liquido);
    final venceu = t.vencimento != null && t.vencimento!.compareTo(hoje) <= 0;
    int? iof, ir;
    if (t.tabelaRegressiva && !venceu && conta.imposto > 0.005) {
      final dias = daysBetween(k.openLotDates(hoje).first, hoje); // o resgate começa pela aplicação mais antiga
      if (dias < 30) {
        iof = 30 - dias;
      } else {
        final n = daysToNextIrBracket(dias);
        if (n != null && n <= 30) ir = n;
      }
    }
    return OpcaoResgate(t, conta, conta.bruto * netMonthlyRate(t), venceu: venceu, diasIof: iof, diasIr: ir);
  }

  /// Títulos com dinheiro que hoje não dá para resgatar, do que fica livre primeiro ao último.
  List<Titulo> get presos => [for (final t in abertos) if (t.livre(hoje) == false) t]..sort((a, b) => (a.livreEm ?? '9').compareTo(b.livreEm ?? '9'));

  /// Quanto cairia na conta resgatando hoje: o que com certeza está livre e o que ainda não se sabe.
  (double, double) livreHoje() {
    var livre = 0.0, duvida = 0.0;
    for (final t in abertos) {
      final l = t.livre(hoje), v = snapOf(t).net;
      if (l == true) livre += v;
      if (l == null) duvida += v;
    }
    return (livre, duvida);
  }

  /// Vencido primeiro (parou de render), depois o que com certeza está livre, depois o que falta confirmar.
  int _ordemLivre(Titulo t) => t.vencimento != null && t.vencimento!.compareTo(hoje) <= 0 ? 0 : (t.livre(hoje) == true ? 1 : 2);

  /// De qual título tirar [liquido] reais (o que cai na conta): os livres antes, e do que paga menos imposto para o
  /// que paga mais. Só entram os que têm o valor inteiro e não estão presos.
  List<OpcaoResgate> ondeTirar(double liquido) {
    if (liquido <= 0) return const [];
    return [for (final t in abertos) if (t.livre(hoje) != false && snapOf(t).net >= liquido - 0.005) _opcao(t, liquido)]..sort((a, b) {
        final o = _ordemLivre(a.t).compareTo(_ordemLivre(b.t));
        if (o != 0) return o;
        final x = (a.conta.imposto * 100).round().compareTo((b.conta.imposto * 100).round());
        return x != 0 ? x : a.rendaPerdida.compareTo(b.rendaPerdida);
      });
  }

  /// Nenhum título sozinho tem [liquido]: junta vários, os livres antes, começando pelos que pagam menos imposto por
  /// real recebido. Vazio se nem tudo o que não está preso chega lá.
  List<OpcaoResgate> juntar(double liquido) {
    final (livre, duvida) = livreHoje();
    if (liquido <= 0 || livre + duvida < liquido - 0.005) return const [];
    double peso(Titulo t) => snapOf(t).tax / math.max(0.01, snapOf(t).net);
    final ordem = [for (final t in abertos) if (t.livre(hoje) != false) t]..sort((a, b) {
        final o = _ordemLivre(a).compareTo(_ordemLivre(b));
        if (o != 0) return o;
        final x = peso(a).compareTo(peso(b));
        return x != 0 ? x : netMonthlyRate(a).compareTo(netMonthlyRate(b));
      });
    final out = <OpcaoResgate>[];
    var falta = liquido;
    for (final t in ordem) {
      if (falta <= 0.005) break;
      final o = _opcao(t, math.min(falta, snapOf(t).net));
      out.add(o);
      falta -= o.conta.liquido;
    }
    return out;
  }

  /// Soma por tipo de título (para a barra da carteira), do maior para o menor.
  List<(String, double)> byProduct({bool net = false}) {
    final m = <String, double>{};
    for (final t in d.titulos) {
      final s = snapOf(t);
      final v = net ? s.net : s.gross;
      if (v > 0.005) m[t.produto] = (m[t.produto] ?? 0) + v;
    }
    return [for (final e in m.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// Títulos cuja conta precisa do saldo do extrato (aplicação anterior ao histórico guardado).
  List<Titulo> needBalance() => [for (final t in d.titulos) if (calcs[t.id]!.needsBalance()) t];
}
