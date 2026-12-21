// Dias úteis: sem sábado, domingo e feriado nacional (calendário da ANBIMA), calculados no celular, sem internet.
// Usados na curva do IPCA+ e da poupança (a inflação do mês se divide pelos dias úteis dele).

import 'dates.dart';

/// Domingo de Páscoa do ano (algoritmo de Meeus/Jones/Butcher).
DateTime easter(int year) {
  final a = year % 19, b = year ~/ 100, c = year % 100, d = b ~/ 4, e = b % 4;
  final f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3, h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final x = h + l - 7 * m + 114;
  return DateTime.utc(year, x ~/ 31, x % 31 + 1);
}

final _holidays = <int, Set<String>>{};

/// Feriados nacionais do ano (AAAA-MM-DD): os de data fixa, Carnaval, Sexta-feira Santa e Corpus Christi.
Set<String> holidays(int year) => _holidays[year] ??= () {
  final p = easter(year);
  String shift(int days) => isoDate(p.add(Duration(days: days)));
  return {
    for (final md in ['01-01', '04-21', '05-01', '09-07', '10-12', '11-02', '11-15', '11-20', '12-25']) '$year-$md',
    shift(-48), // segunda de Carnaval
    shift(-47), // terça de Carnaval
    shift(-2), // Sexta-feira Santa
    shift(60), // Corpus Christi
  };
}();

bool isBusinessDay(DateTime d) => d.weekday <= DateTime.friday && !holidays(d.year).contains(isoDate(d));

/// Dias úteis do mês (AAAA-MM).
int businessDaysInMonth(String ym) {
  final y = int.parse(ym.substring(0, 4)), m = int.parse(ym.substring(5, 7));
  var n = 0;
  for (var d = DateTime.utc(y, m, 1); d.month == m; d = d.add(const Duration(days: 1))) {
    if (isBusinessDay(d)) n++;
  }
  return n;
}
