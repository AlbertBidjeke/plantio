// Datas no formato AAAA-MM-DD (comparam bem como texto) e meses AAAA-MM.

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseIso(String s) => DateTime.utc(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), int.parse(s.substring(8, 10)));

int daysBetween(String a, String b) => parseIso(b).difference(parseIso(a)).inDays;

String addDays(String d, int n) => isoDate(parseIso(d).add(Duration(days: n)));

/// "2026-12" + 2 -> "2027-02"
String addMonths(String ym, int n) {
  final t = int.parse(ym.substring(0, 4)) * 12 + int.parse(ym.substring(5, 7)) - 1 + n;
  return '${(t ~/ 12).toString().padLeft(4, '0')}-${(t % 12 + 1).toString().padLeft(2, '0')}';
}

/// Meses de [from] até [to] (AAAA-MM): "2026-12" -> "2027-03" = 3.
int monthsBetween(String from, String to) =>
    (int.parse(to.substring(0, 4)) * 12 + int.parse(to.substring(5, 7))) - (int.parse(from.substring(0, 4)) * 12 + int.parse(from.substring(5, 7)));

/// Último dia do mês (AAAA-MM) -> AAAA-MM-DD.
String monthEnd(String ym) => isoDate(DateTime.utc(int.parse(ym.substring(0, 4)), int.parse(ym.substring(5, 7)) + 1, 0));

/// [n] meses depois (ou antes) de uma data, no mesmo dia; o dia 31 vira o último dia dos meses curtos.
String addMonthsDate(String d, int n) {
  final fim = monthEnd(addMonths(d.substring(0, 7), n));
  final mesmo = '${fim.substring(0, 8)}${d.substring(8, 10)}';
  return mesmo.compareTo(fim) > 0 ? fim : mesmo;
}

/// Hoje no horário de Brasília (UTC-3, sem horário de verão), AAAA-MM-DD.
String todayBr() => isoDate(DateTime.now().toUtc().subtract(const Duration(hours: 3)));
