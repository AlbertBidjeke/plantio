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
  final double principal;
  double remaining = 1.0; // fração ainda aplicada
  double k = 1.0; // correção do saldo informado (extrato)
  _Lot(this.date, this.principal);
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
  TituloCalc(this.t, List<Mov> movs, this.curve)
      : movs = [...movs]..sort((a, b) {
            final c = a.data.compareTo(b.data);
            if (c != 0) return c;
            final o = _order[a.tipo]!.compareTo(_order[b.tipo]!);
            return o != 0 ? o : a.id.compareTo(b.id);
          });

  /// Depois do vencimento o título para de render (o banco paga o valor na conta).
  String _cap(String date) => t.vencimento != null && date.compareTo(t.vencimento!) > 0 ? t.vencimento! : date;

  double _value(_Lot l, String date) => l.principal * l.remaining * l.k * curve.factor(l.date, _cap(date));

  /// [sacou] recebe cada parte resgatada; [sobrou], o que o banco pagou além do valor estimado pelo app.
  List<_Lot> _lots(String date, {void Function(_Lot l, String data, double custo, double bruto)? sacou, void Function(_Lot l, String data, double valor)? sobrou}) {
    final lots = <_Lot>[];
    for (final m in movs) {
      if (m.data.compareTo(date) > 0) break;
      switch (m.tipo) {
        case 'aplicacao':
          lots.add(_Lot(m.data, m.valor));
        case 'resgate' when m.tudo:
          // o valor do banco vale mais que a estimativa: a diferença se divide entre as aplicações
          final v = lots.fold(0.0, (a, l) => a + (l.remaining > 0 ? _value(l, m.data) : 0));
          for (final l in lots) {
            if (l.remaining > 0 && v > 0) sacou?.call(l, m.data, l.principal * l.remaining, _value(l, m.data) * m.valor / v);
            l.remaining = 0;
          }
        case 'resgate':
          var left = m.valor;
          _Lot? ultimo;
          for (final l in lots) {
            if (left <= 1e-9) break;
            if (l.remaining <= 0) continue;
            final v = _value(l, m.data);
            if (v <= 0) continue;
            final take = math.min(v, left);
            sacou?.call(l, m.data, l.principal * l.remaining * take / v, take);
            ultimo = l;
            l.remaining *= 1 - take / v;
            if (l.remaining < 1e-9) l.remaining = 0;
            left -= take;
          }
          if (left > 0.005 && ultimo != null) sobrou?.call(ultimo, m.data, left);
        case 'saldo':
          final v = lots.fold(0.0, (a, l) => a + (l.remaining > 0 ? _value(l, m.data) : 0));
          if (m.valor <= 0) {
            for (final l in lots) {
              if (l.remaining > 0) sacou?.call(l, m.data, l.principal * l.remaining, _value(l, m.data));
              l.remaining = 0;
            }
          } else if (v > 0) {
            final ratio = m.valor / v;
            for (final l in lots) {
              l.k *= ratio;
            }
          }
      }
    }
    return lots;
  }

  Snap at(String date) {
    var invested = 0.0, gross = 0.0, tax = 0.0;
    final end = _cap(date);
    for (final l in _lots(date)) {
      if (l.remaining <= 0) continue;
      final base = l.principal * l.remaining;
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
  TituloCalc sem(int movId) => TituloCalc(t, [for (final m in movs) if (m.id != movId) m], curve);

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
    final abertos = [for (final l in lots) if (l.remaining > 0) l], end = _cap(date);
    final vale = abertos.fold(0.0, (a, l) => a + _value(l, date));
    var custo = 0.0, imposto = 0.0, left = bruto;
    for (final l in abertos) {
      final v = _value(l, date), base = l.principal * l.remaining;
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

  /// O que foi resgatado no ano, aplicação por aplicação, e quanto o banco pagou além do estimado.
  (List<Saque>, double) saquesDoAno(int ano) {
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
    return (out, alem);
  }

  /// Data da aplicação mais antiga ainda investida e a mais nova (para o aviso da faixa do IR).
  List<String> openLotDates(String date) => [for (final l in _lots(date)) if (l.remaining > 0) l.date];

  /// O imposto de quem deixa o dinheiro por mais de dois anos (para a renda mensal): a média das aplicações abertas.
  double irLongoPrazo(String date) {
    var v = 0.0, ir = 0.0;
    for (final l in _lots(date)) {
      if (l.remaining <= 0) continue;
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

  /// O que entrou menos o que saiu entre [from] (exclusive) e [to] (inclusive).
  double netFlow(String from, String to) {
    var v = 0.0;
    for (final m in movs) {
      if (m.data.compareTo(from) <= 0 || m.data.compareTo(to) > 0) continue;
      if (m.tipo == 'aplicacao') v += m.valor;
      if (m.tipo == 'resgate') v -= m.valor;
    }
    return v;
  }
}
