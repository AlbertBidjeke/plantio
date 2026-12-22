// Cópia automática: onde está, de quando é e se parou. Quem grava é o Android (CopiaAuto.kt), no arquivo que a pessoa escolheu.

import 'dates.dart';

class CopiaAuto {
  final String onde; // "no Google Drive", "neste celular"
  final bool local; // no próprio celular: some junto com ele
  final String? ultima; // AAAA-MM-DD da última gravada
  final String? marca; // a impressão digital do que está gravado
  final String? falhaDesde; // AAAA-MM-DD da primeira falha seguida
  final bool perdida; // o arquivo sumiu: só escolhendo o lugar de novo
  const CopiaAuto({required this.onde, this.local = false, this.ultima, this.marca, this.falhaDesde, this.perdida = false});

  /// Dias de falha até avisar no Início: sem internet por um dia não é problema.
  static const diasDeFalha = 3;

  static CopiaAuto? de(Map? m) => m == null
      ? null
      : CopiaAuto(
          onde: m['onde'] as String? ?? 'no lugar escolhido',
          local: m['local'] == true,
          ultima: m['ultima'] as String?,
          marca: m['marca'] as String?,
          falhaDesde: m['falha_desde'] as String?,
          perdida: m['perdida'] == true,
        );

  bool parou(String hoje) => perdida || (falhaDesde != null && daysBetween(falhaDesde!, hoje) >= diasDeFalha);
}
