// Quanto vale cada título, calculado no celular pela curva dele. Sem IA e sem preço de mercado:
// Tesouro, CDB e LCI/LCA (e a poupança de títulos antigos) seguem a Selic, o CDI, a taxa fixa ou o IPCA oficiais, dia útil a dia útil.
// O valor é o "na curva" (o que o título vale se ficar até o vencimento), não o preço de venda antecipada do Tesouro.

import 'dart:math' as math;

import 'business_days.dart';
import 'dates.dart';
import 'model.dart';

/// CDI diário (% ao dia) a partir da Selic diária. A série do Banco Central que o app usa (11) é a Selic
/// efetiva (over), que já fica cerca de 0,10 ponto abaixo da meta do Copom; o CDI anda junto com ela
/// (meta 15% -> over 14,90% -> CDI 14,90%). Por isso o CDI é a própria Selic efetiva, sem outro desconto.
double cdiDaily(double selicDailyPct) => selicDailyPct;

/// Taxa ao ano equivalente a uma taxa diária em % ao dia, em 252 dias úteis (0,0525 -> 0,1415 = 14,15%).
double annualFromDaily(double dailyPct) => (math.pow(1 + dailyPct / 100, 252) - 1).toDouble();

/// Tabela regressiva do IR da renda fixa, pelo tempo de cada aplicação.
double irRate(int days) {
  if (days <= 180) return 0.225;
  if (days <= 360) return 0.20;
  if (days <= 720) return 0.175;
  return 0.15;
}

/// O que esperar do imposto de um título pela tabela regressiva. [datas]: quando foi feita cada aplicação aberta.
String fraseFaixaIr(List<String> datas, String hoje) {
  final dias = {for (final d in datas) daysBetween(d, hoje)};
  final (int n, int de)? prox = [for (final x in dias) if (daysToNextIrBracket(x) case final n?) (n, x)].fold(null, (a, b) => a == null || b.$1 < a.$1 ? b : a);
  if (prox == null) return 'O imposto deste título já está na menor faixa (15%).';
  String pc(double r) => '${(r * 100).toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')}%';
  final (n, x) = prox;
  final de = pc(irRate(x)), para = pc(irRate(x + n)), quando = 'em $n ${n == 1 ? 'dia' : 'dias'}';
  final fim = para == '15%' ? 'É a menor faixa.' : 'Depois de 2 anos, fica em 15%.';
  return dias.length == 1
      ? 'O imposto cai de $de para $para $quando. $fim'
      : 'Uma parte do que você aplicou passa a pagar menos imposto $quando: $para em vez de $de. Cada aplicação conta o seu próprio tempo, e a menor faixa é de 15%.';
}

/// IR de longo prazo, usado na renda mensal (o dinheiro que fica mais de 2 anos paga 15%).
const longTermIr = 0.15;

/// Quantos dias faltam para a aplicação cair na próxima faixa do IR (null: já está nos 15%).
int? daysToNextIrBracket(int days) {
  for (final limit in [180, 360, 720]) {
    if (days <= limit) return limit - days + 1;
  }
  return null;
}

/// IOF regressivo sobre o rendimento nos primeiros 30 dias (dia 1 = 96%, dia 30 = 0%).
const _iof = [96, 93, 90, 86, 83, 80, 76, 73, 70, 66, 63, 60, 56, 53, 50, 46, 43, 40, 36, 33, 30, 26, 23, 20, 16, 13, 10, 6, 3, 0];
double iofRate(int days) {
  if (days <= 0) return 0.96;
  if (days >= 30) return 0.0;
  return _iof[days - 1] / 100;
}

/// IPCA do mês (% no mês). Mês ainda sem número: o último conhecido (a mesma projeção que o Tesouro faz).
double ipcaOf(Map<String, double> ipca, String ym) {
  final v = ipca[ym];
  if (v != null) return v;
  String? last;
  for (final k in ipca.keys) {
    if (k.compareTo(ym) < 0 && (last == null || k.compareTo(last) > 0)) last = k;
  }
  return last == null ? 0.4 : ipca[last]!; // sem nenhum IPCA: 0,4% ao mês, perto da meta de inflação
}

/// Inflação dos últimos 12 meses conhecidos (0,045 = 4,5%).
double ipca12m(Map<String, double> ipca) {
  final keys = ipca.keys.toList()..sort();
  if (keys.isEmpty) return 0.045;
  var f = 1.0;
  for (final k in keys.skip(math.max(0, keys.length - 12))) {
    f *= 1 + ipca[k]! / 100;
  }
  if (keys.length < 12) f = math.pow(f, 12 / keys.length).toDouble();
  return f - 1;
}

/// Fator acumulado de um jeito de render: F[i] = produto de (1 + taxa do dia) até o dia útil i.
class Curve {
  final List<String> dates;
  final List<double> cum;
  Curve._(this.dates, this.cum);

  /// [daily]: taxa de cada dia útil (fração, 0,0005 = 0,05% ao dia).
  factory Curve(List<String> dates, double Function(int i, String date) daily) {
    final cum = <double>[];
    var f = 1.0;
    for (var i = 0; i < dates.length; i++) {
      f *= 1 + daily(i, dates[i]);
      cum.add(f);
    }
    return Curve._(dates, cum);
  }

  bool get isEmpty => dates.isEmpty;
  String? get first => dates.isEmpty ? null : dates.first;

  double _upTo(String d) {
    var lo = 0, hi = dates.length - 1, ans = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (dates[mid].compareTo(d) <= 0) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans < 0 ? 1.0 : cum[ans];
  }

  /// Quanto R$ 1 aplicado em [from] vale em [to]: taxas dos dias úteis depois de [from] até [to].
  double factor(String from, String to) => to.compareTo(from) <= 0 ? 1.0 : _upTo(to) / _upTo(from);
}

/// As curvas de todos os jeitos de render, montadas uma vez sobre o calendário da Selic.
class Curves {
  final List<SelicDay> selic;
  final Map<String, double> ipca;
  final _cache = <String, Curve>{};
  late final List<String> _dates = [for (final s in selic) s.date];
  final _du = <String, int>{};

  Curves(List<SelicDay> selic, this.ipca) : selic = [...selic]..sort((a, b) => a.date.compareTo(b.date));

  int _bd(String ym) => _du[ym] ??= math.max(1, businessDaysInMonth(ym));

  /// Poupança: 0,5% ao mês se a Selic passa de 8,5% ao ano; senão 70% da Selic (a TR fica de fora: é quase zero).
  static double poupancaMonthly(double selicAnnual) =>
      selicAnnual > 0.085 ? 0.005 : (math.pow(1 + 0.7 * selicAnnual, 1 / 12) - 1).toDouble();

  Curve of(String indexador, double? taxa) {
    final t = taxa ?? 0;
    return _cache.putIfAbsent('$indexador:$t', () {
      switch (indexador) {
        case 'cdi':
          final pct = (taxa ?? 100) / 100;
          return Curve(_dates, (i, _) => cdiDaily(selic[i].rate) * pct / 100);
        case 'pre':
          final d = (math.pow(1 + t / 100, 1 / 252) - 1).toDouble();
          return Curve(_dates, (_, _) => d);
        case 'ipca':
          final spread = math.pow(1 + t / 100, 1 / 252);
          return Curve(_dates, (_, date) {
            final ym = date.substring(0, 7);
            return spread * math.pow(1 + ipcaOf(ipca, ym) / 100, 1 / _bd(ym)) - 1;
          });
        case 'poupanca':
          return Curve(_dates, (i, date) {
            final m = poupancaMonthly(annualFromDaily(selic[i].rate));
            return math.pow(1 + m, 1 / _bd(date.substring(0, 7))) - 1;
          });
        default: // selic (+ ágio ou deságio ao ano)
          final spread = math.pow(1 + t / 100, 1 / 252);
          return Curve(_dates, (i, _) => (1 + selic[i].rate / 100) * spread - 1);
      }
    });
  }

  /// Selic efetiva de hoje ao ano, a do último dia (0,1365 = 13,65%): é ela que rende no Tesouro Selic.
  /// Usa o último dia, não uma média, para a conta mudar logo depois de uma decisão do Copom.
  double selicAnnualNow() => selic.isEmpty ? 0.1 : annualFromDaily(selic.last.rate);

  /// A meta do Copom, que é o número das notícias (13,75%): a efetiva mais 0,10, no múltiplo de 0,25 mais perto.
  double selicMetaNow() => ((selicAnnualNow() * 100 + 0.10) / 0.25).round() * 0.25 / 100;

  /// O CDI anda junto com a Selic efetiva.
  double cdiAnnualNow() => selicAnnualNow();

  /// Rendimento bruto de um mês, hoje, de um jeito de render (0,0105 = 1,05% ao mês).
  double monthlyRate(String indexador, double? taxa) {
    final t = taxa ?? 0;
    double m(double annual) => (math.pow(1 + annual, 1 / 12) - 1).toDouble();
    return switch (indexador) {
      'cdi' => (math.pow(1 + (math.pow(1 + cdiAnnualNow(), 1 / 252) - 1) * (taxa ?? 100) / 100, 21) - 1).toDouble(),
      'pre' => m(t / 100),
      'ipca' => (1 + m(t / 100)) * (1 + m(ipca12m(ipca))) - 1,
      'poupanca' => poupancaMonthly(selicAnnualNow()),
      _ => (1 + m(selicAnnualNow())) * (1 + m(t / 100)) - 1,
    };
  }
}

/// Quanto sobra no bolso (já sem imposto) de [valor] aplicado em [data] por [meses], com as taxas de hoje.
double liquidoNoFim(Curves c, {required double valor, required String produto, required String indexador, required double taxa, required int meses, required String data}) {
  final bruto = valor * math.pow(1 + c.monthlyRate(indexador, taxa), meses);
  final dias = daysBetween(data, addDays(data, (meses * 365.25 / 12).round()));
  return bruto - (bruto - valor) * (irFixoDe(produto, data) ?? irRate(dias));
}

/// Quantos % do CDI um CDB precisa pagar para deixar o mesmo [liquido]. null: fora do que existe (acima de 300%).
double? cdiQueEmpata(Curves c, {required double valor, required double liquido, required int meses, required String data}) {
  double em(double pct) => liquidoNoFim(c, valor: valor, produto: 'cdb', indexador: 'cdi', taxa: pct, meses: meses, data: data);
  var a = 0.0, b = 300.0;
  if (em(a) > liquido || em(b) < liquido) return null;
  for (var i = 0; i < 50; i++) {
    final m = (a + b) / 2;
    em(m) < liquido ? a = m : b = m;
  }
  return (a + b) / 2;
}

/// Uma aplicação ainda investida (resgates tiram das mais antigas primeiro).
class _Lot {
  final String date;
  double custo; // o que foi aplicado e ainda não voltou
  double valor; // quanto valia em [desde]; daí em diante, segue a curva
  String desde;
  double face = 0; // Tesouro com juros: o valor de face no dia da aplicação, sobre o qual os juros são pagos
  _Lot(this.date, double aplicado)
      : custo = aplicado,
        valor = aplicado,
        desde = date;

  bool get aberto => valor > 0;
  void fecha() => custo = valor = face = 0;

  /// Fica só com a fração [f].
  void fica(double f) {
    custo *= f;
    valor *= f;
    face *= f;
    if (f < 1e-9) fecha();
  }
}

/// Juros que caíram na conta durante o prazo. [devolvido]: parte do primeiro pagamento que é de antes da compra;
/// não é rendimento, e diminui o que foi aplicado (Lei 12.431, art. 5º).
class Juros {
  final String data;
  final double bruto, imposto, devolvido;
  final double? ir;
  const Juros(this.data, this.bruto, this.imposto, this.devolvido, this.ir);
  double get liquido => bruto - imposto;
}

/// Foto de um título (ou da soma de vários) numa data.
class Snap {
  final double invested; // o que está aplicado (custo, sem os rendimentos)
  final double gross; // quanto vale na curva
  final double tax; // IR + IOF se resgatar tudo hoje
  const Snap(this.invested, this.gross, this.tax);
  static const zero = Snap(0, 0, 0);
  double get net => gross - tax;
  double get earnings => gross - invested;
  Snap operator +(Snap o) => Snap(invested + o.invested, gross + o.gross, tax + o.tax);
}

/// O que saiu de uma aplicação num resgate. [ir]: 0 isento, 0.05 LCI/LCA nova, null tabela regressiva.
class Saque {
  final String data;
  final double custo, bruto, imposto;
  final double? ir;
  const Saque(this.data, this.custo, this.bruto, this.imposto, this.ir);
  double get liquido => math.max(0.0, bruto - custo - imposto);
}

/// A conta de um resgate: do valor bruto ao que cai na conta.
class ContaResgate {
  final double custo, bruto, imposto;
  final double vale; // quanto o título valia no dia, bruto
  final bool tudo;
  const ContaResgate(this.custo, this.bruto, this.imposto, this.vale, {this.tudo = false});
  double get liquido => bruto - imposto;
  double get rendimento => liquido - custo; // já sem imposto
  double get sobra => tudo ? 0 : math.max(0.0, vale - bruto); // continua aplicado
  double get alem => tudo ? 0 : math.max(0.0, bruto - vale); // mais do que o título tinha
}

/// No mesmo dia, a aplicação vem antes; resgate e saldo valem na ordem em que foram registrados
/// (quem confere o saldo e depois resgata tira do saldo conferido).
const _order = {'aplicacao': 0, 'resgate': 1, 'saldo': 1};

/// A conta de um título: aplicações em parcelas, resgates das mais antigas, saldo do extrato corrigindo a curva.
class TituloCalc {
  final Titulo t;
  final List<Mov> movs; // deste título, em ordem
  final Curve curve;
  final Curve? ipca; // só a inflação, para os juros dos títulos IPCA+
  TituloCalc(this.t, List<Mov> movs, this.curve, {this.ipca})
      : movs = [...movs]..sort((a, b) {
            final c = a.data.compareTo(b.data);
            if (c != 0) return c;
            final o = _order[a.tipo]!.compareTo(_order[b.tipo]!);
            return o != 0 ? o : a.id.compareTo(b.id);
          });

  /// Depois do vencimento o título para de render (o banco paga o valor na conta).
  String _cap(String date) => t.vencimento != null && date.compareTo(t.vencimento!) > 0 ? t.vencimento! : date;

  double _value(_Lot l, String date) => l.valor * curve.factor(l.desde, _cap(date));

  // ---------------------------------------------------------------- juros durante o prazo

  int get _cadaMeses => t.juros == 'mensal' ? 1 : 6;

  /// Os dias de juros, contados para trás a partir do vencimento; se não há banco no dia, paga no próximo dia útil.
  /// O último pagamento vem junto com o vencimento e por isso fica de fora.
  late final List<String> _datasJuros = () {
    if (t.juros == null || t.vencimento == null || movs.isEmpty) return const <String>[];
    final out = <String>[];
    // um a mais, antes da primeira aplicação: é dele que se conta o período do primeiro pagamento
    for (var n = 1; n <= 1200; n++) {
      final certo = addMonthsDate(t.vencimento!, -n * _cadaMeses);
      var d = parseIso(certo);
      while (!isBusinessDay(d)) {
        d = d.add(const Duration(days: 1));
      }
      out.add(isoDate(d));
      if (certo.compareTo(movs.first.data) <= 0) break;
    }
    return out.reversed.toList();
  }();

  double _inflacao(String de, String ate) => t.indexador == 'ipca' ? ipca?.factor(de, _cap(ate)) ?? 1 : 1;

  /// Juros de cada semestre sobre o valor de face: 6% ao ano no Tesouro IPCA+, 10% no Prefixado.
  double get _cupom => math.sqrt(t.produto == 'tesouro_ipca' ? 1.06 : 1.10) - 1;

  /// O valor de face do que foi comprado: o preço pago é a soma dos pagamentos futuros trazidos pela taxa contratada.
  double _faceDe(double pago, String date) {
    final y = 1 + (t.taxa ?? 0) / 100;
    double hoje(String d) => math.pow(y, -daysBetween(date, d) / 365.25).toDouble();
    var preco = (1 + _cupom) * hoje(t.vencimento!);
    for (final d in _datasJuros) {
      if (d.compareTo(date) > 0) preco += _cupom * hoje(d);
    }
    return pago / preco;
  }

  /// Quanto os juros pagam em [date] se a aplicação valer [v]: no Tesouro, o cupom; no banco, tudo o que passou do
  /// valor aplicado (corrigido pela inflação, nos títulos IPCA+).
  double _jurosEm(_Lot l, String date, double v) =>
      (t.tesouro ? _cupom * l.face * _inflacao(l.date, date) : v - l.custo * _inflacao(l.date, date)).clamp(0.0, math.max(0.0, v)).toDouble();

  Juros _paga(_Lot l, String antes, String d) {
    final v = _value(l, d), c = _jurosEm(l, d, v);
    // Tesouro comprado no meio do período: os juros de antes da compra já estavam no preço pago
    final meu = t.tesouro && l.date.compareTo(antes) > 0 ? daysBetween(l.date, d) / daysBetween(antes, d) : 1.0;
    final volta = math.min(l.custo, c * (1 - meu));
    l
      ..valor = v - c
      ..desde = d
      ..custo -= volta;
    return Juros(d, c, _imposto(l.date, d, c - volta), volta, t.irFixo(l.date));
  }

  /// Os juros que já caíram na conta até [date], por aplicação, do mais antigo ao mais novo.
  List<Juros> jurosAte(String date) {
    if (t.juros == null) return const [];
    return _pagos[date] ??= () {
      final out = <Juros>[];
      _lots(date, pagou: out.add);
      return out;
    }();
  }

  final _pagos = <String, List<Juros>>{};

  /// O próximo pagamento de juros depois de [date], já sem imposto.
  (String, double)? proximoJuros(String date, double real) => futurosJuros(date, real, n: 1).firstOrNull;

  /// Os [n] próximos pagamentos de juros depois de [date], já sem imposto, estimados com [real]: o rendimento bruto de
  /// um mês sem a inflação (nos títulos IPCA+, a correção não é paga com os juros).
  List<(String, double)> futurosJuros(String date, double real, {int n = 12}) {
    final datas = [for (final d in _datasJuros) if (d.compareTo(date) > 0) d].take(n).toList();
    if (datas.isEmpty) return const [];
    final lots = [for (final l in _lots(date)) if (l.aberto) l];
    final out = <(String, double)>[];
    for (final (i, d) in datas.indexed) {
      var soma = 0.0;
      for (final l in lots) {
        // depois do primeiro pagamento, o título do banco volta ao valor aplicado e recomeça
        final de = i == 0 ? _value(l, date) : (t.tesouro ? _value(l, date) : l.custo * _inflacao(l.date, date));
        final x = _jurosEm(l, date, de * math.pow(1 + real, daysBetween(i == 0 ? date : datas[i - 1], d) / 30.4375));
        soma += x - _imposto(l.date, d, x);
      }
      if (soma > 0.005) out.add((d, soma));
    }
    return out;
  }

  /// Quanto cai na conta por mês, em média, já sem o imposto de longo prazo. [taxaReal]: o rendimento bruto de um mês
  /// que não é inflação.
  double jurosPorMes(String date, double taxaReal) {
    if (!_datasJuros.any((d) => d.compareTo(date) > 0)) return 0;
    var soma = 0.0;
    for (final l in _lots(date)) {
      if (!l.aberto) continue;
      final base = _inflacao(l.date, date);
      soma += (t.tesouro ? _cupom * l.face * base / 6 : l.custo * base * taxaReal) * (1 - (t.irFixo(l.date) ?? longTermIr));
    }
    return soma;
  }

  /// [sacou] recebe cada parte resgatada; [sobrou], o que o banco pagou além do valor estimado pelo app.
  /// [pagou], os juros que caíram na conta.
  List<_Lot> _lots(String date, {void Function(Juros j)? pagou, void Function(_Lot l, String data, double custo, double bruto)? sacou, void Function(_Lot l, String data, double valor)? sobrou}) {
    final lots = <_Lot>[];
    var prox = 0;
    void juros(String ate) {
      for (; prox < _datasJuros.length && _datasJuros[prox].compareTo(ate) <= 0; prox++) {
        final d = _datasJuros[prox];
        if (curve.isEmpty || d.compareTo(curve.first!) <= 0) continue; // antes do histórico não há como calcular
        for (final l in lots) {
          if (!l.aberto || l.date.compareTo(d) >= 0) continue;
          final j = _paga(l, prox == 0 ? l.date : _datasJuros[prox - 1], d);
          if (j.bruto > 0) pagou?.call(j);
        }
      }
    }

    for (final m in movs) {
      if (m.data.compareTo(date) > 0) break;
      juros(m.data); // no mesmo dia, os juros vêm antes
      switch (m.tipo) {
        case 'aplicacao':
          final l = _Lot(m.data, m.valor);
          if (t.tesouro && _datasJuros.isNotEmpty && m.data.compareTo(t.vencimento!) < 0) l.face = _faceDe(m.valor, m.data);
          lots.add(l);
        case 'resgate' when m.tudo:
          // o valor do banco vale mais que a estimativa: a diferença se divide entre as aplicações
          final v = lots.fold(0.0, (a, l) => a + _value(l, m.data));
          for (final l in lots) {
            if (l.aberto && v > 0) sacou?.call(l, m.data, l.custo, _value(l, m.data) * m.valor / v);
            l.fecha();
          }
        case 'resgate':
          var left = m.valor;
          _Lot? ultimo;
          for (final l in lots) {
            if (left <= 1e-9) break;
            if (!l.aberto) continue;
            final v = _value(l, m.data);
            if (v <= 0) continue;
            final take = math.min(v, left);
            sacou?.call(l, m.data, l.custo * take / v, take);
            ultimo = l;
            l.fica(1 - take / v);
            left -= take;
          }
          if (left > 0.005 && ultimo != null) sobrou?.call(ultimo, m.data, left);
        case 'saldo':
          final v = lots.fold(0.0, (a, l) => a + _value(l, m.data));
          if (m.valor <= 0) {
            for (final l in lots) {
              if (l.aberto) sacou?.call(l, m.data, l.custo, _value(l, m.data));
              l.fecha();
            }
          } else if (v > 0) {
            final ratio = m.valor / v;
            for (final l in lots) {
              l.valor *= ratio;
              // o preço do dia não muda os juros do Tesouro; só na aplicação de antes do histórico é o saldo que diz o valor de face
              if (l.face > 0 && !curve.isEmpty && daysBetween(l.date, curve.first!) > 7 && m.data.compareTo(t.vencimento!) < 0) {
                l.face = _faceDe(_value(l, m.data), m.data) / _inflacao(l.date, m.data);
              }
            }
          }
      }
    }
    juros(date);
    return lots;
  }

  Snap at(String date) {
    var invested = 0.0, gross = 0.0, tax = 0.0;
    final end = _cap(date);
    for (final l in _lots(date)) {
      if (!l.aberto) continue;
      final base = l.custo;
      final v = _value(l, date);
      invested += base;
      gross += v;
      tax += _imposto(l.date, end, math.max(0.0, v - base));
    }
    return Snap(invested, gross, tax);
  }

  /// IR e IOF sobre o rendimento [earn] do dinheiro aplicado em [de] e resgatado em [ate].
  double _imposto(String de, String ate, double earn) {
    final fixo = t.irFixo(de);
    if (fixo != null) return earn * fixo;
    final days = daysBetween(de, ate);
    final iof = earn * iofRate(days);
    return iof + (earn - iof) * irRate(days);
  }

  /// A mesma conta sem um dos registros (para corrigir um resgate, ele próprio não pode contar).
  TituloCalc sem(int movId) => TituloCalc(t, [for (final m in movs) if (m.id != movId) m], curve, ipca: ipca);

  /// Quanto de imposto e quanto cai na conta ao resgatar [bruto] em [date]. [tudo]: zera o título por esse valor.
  ContaResgate contaResgate(String date, double bruto, {bool tudo = false}) => _conta(_lots(date), date, bruto, tudo);

  /// O caminho inverso: quanto resgatar (bruto) para cair [liquido] na conta.
  ContaResgate paraReceber(String date, double liquido, {bool tudo = false}) {
    final lots = _lots(date);
    var a = 0.0, b = math.max(1.0, liquido);
    // o líquido sempre cresce com o bruto: acha um teto e fecha pela metade
    for (var i = 0; i < 60 && _conta(lots, date, b, tudo).liquido < liquido; i++) {
      b *= 2;
    }
    for (var i = 0; i < 80; i++) {
      final m = (a + b) / 2;
      _conta(lots, date, m, tudo).liquido < liquido ? a = m : b = m;
    }
    return _conta(lots, date, b, tudo);
  }

  ContaResgate _conta(List<_Lot> lots, String date, double bruto, bool tudo) {
    final abertos = [for (final l in lots) if (l.aberto) l], end = _cap(date);
    final vale = abertos.fold(0.0, (a, l) => a + _value(l, date));
    var custo = 0.0, imposto = 0.0, left = bruto;
    for (final l in abertos) {
      final v = _value(l, date), base = l.custo;
      if (v <= 0) continue;
      final sai = tudo ? v * bruto / vale : math.min(v, left);
      final c = tudo ? base : base * sai / v;
      custo += c;
      imposto += _imposto(l.date, end, math.max(0.0, sai - c));
      left -= sai;
      if (!tudo && left <= 0) break;
    }
    if (!tudo && left > 0 && abertos.isNotEmpty) imposto += _imposto(abertos.last.date, end, left);
    return ContaResgate(custo, bruto, imposto, vale, tudo: tudo);
  }

  /// O que foi resgatado ou pago como juros no ano, aplicação por aplicação, e quanto o banco pagou além do estimado.
  /// [ate]: hoje, no ano que ainda não acabou (os juros que ainda não caíram não contam).
  (List<Saque>, double) saquesDoAno(int ano, {String? ate}) {
    final out = <Saque>[];
    var alem = 0.0;
    void soma(_Lot l, String data, double custo, double bruto) {
      if (!data.startsWith('$ano-')) return;
      out.add(Saque(data, custo, bruto, _imposto(l.date, _cap(data), math.max(0.0, bruto - custo)), t.irFixo(l.date)));
    }

    _lots('$ano-12-31', sacou: soma, sobrou: (l, data, v) {
      soma(l, data, 0, v); // é rendimento também: o valor do banco vale mais que a estimativa
      if (data.startsWith('$ano-')) alem += v;
    });
    for (final j in jurosAte(ate ?? '$ano-12-31')) {
      if (j.data.startsWith('$ano-')) out.add(Saque(j.data, j.devolvido, j.bruto, j.imposto, j.ir));
    }
    return (out, alem);
  }

  /// Data da aplicação mais antiga ainda investida e a mais nova (para o aviso da faixa do IR).
  List<String> openLotDates(String date) => [for (final l in _lots(date)) if (l.aberto) l.date];

  /// O imposto de quem deixa o dinheiro por mais de dois anos (para a renda mensal): a média das aplicações abertas.
  double irLongoPrazo(String date) {
    var v = 0.0, ir = 0.0;
    for (final l in _lots(date)) {
      if (!l.aberto) continue;
      final x = _value(l, date);
      v += x;
      ir += x * (t.irFixo(l.date) ?? longTermIr);
    }
    return v <= 0 ? (t.irFixo(date) ?? longTermIr) : ir / v;
  }

  /// A primeira aplicação é anterior ao histórico da Selic guardado: a conta só vale com um saldo do extrato.
  bool needsBalance() {
    if (movs.isEmpty || curve.isEmpty) return false;
    final first = movs.first.data;
    final hasBalance = movs.any((m) => m.tipo == 'saldo');
    return !hasBalance && daysBetween(first, curve.first!) > 7;
  }

  /// O que entrou menos o que saiu (resgates e juros) entre [from] (exclusive) e [to] (inclusive).
  double netFlow(String from, String to) {
    var v = 0.0;
    for (final m in movs) {
      if (m.data.compareTo(from) <= 0 || m.data.compareTo(to) > 0) continue;
      if (m.tipo == 'aplicacao') v += m.valor;
      if (m.tipo == 'resgate') v -= m.valor;
    }
    for (final j in jurosAte(to)) {
      if (j.data.compareTo(from) > 0) v -= j.bruto;
    }
    return v;
  }
}
