// Visual do Plantio: azul-marinho e dourado sobre creme, letra grande (18) e títulos com serifa.
// Pensado para quem tem 50+: contraste alto, botões de 56 de altura, nada de texto cinza claro.

import 'package:material_ui/material_ui.dart';

class P {
  static const marinho = Color(0xFF0F2340);
  static const marinho2 = Color(0xFF1D3A63);
  static const linhaMarinho = Color(0xFF2A426A);
  static const dourado = Color(0xFFC9A227);
  static const douradoClaro = Color(0xFFE2BE4F);
  static const douradoTexto = Color(0xFF7A5C0E); // links e destaques sobre fundo claro (contraste AA)
  static const creme = Color(0xFFF6F3EA);
  static const tinta = Color(0xFF17202E);
  static const texto = Color(0xFF3D4657);
  static const apagado = Color(0xFF5A6272);
  static const borda = Color(0xFFE4DECC);
  static const trilho = Color(0xFFECE6D6);
  static const verde = Color(0xFF1C7A4E);
  static const verdeClaro = Color(0xFF8FD9B0); // sobre o marinho
  static const azulClaro = Color(0xFFC9D3E3); // texto secundário sobre o marinho
  static const avisoFundo = Color(0xFFFFF8E6);
  static const avisoBorda = Color(0xFFE8D49A);
  static const vermelho = Color(0xFFA3342B);

  /// Cores da barra da carteira, por tipo de título.
  static const produtos = {
    'tesouro_selic': marinho,
    'tesouro_reserva': Color(0xFF3F6E9E),
    'tesouro_ipca': Color(0xFF4A6FA5),
    'tesouro_pre': Color(0xFF8FA6C8),
    'cdb': dourado,
    'lci_lca': Color(0xFF7A5C0E),
    'poupanca': Color(0xFFBFB8A4),
  };
}

const serif = 'serif';

ThemeData buildTheme() {
  final cs = ColorScheme.fromSeed(seedColor: P.marinho, brightness: Brightness.light).copyWith(
    primary: P.marinho,
    onPrimary: Colors.white,
    secondary: P.dourado,
    onSecondary: P.marinho,
    surface: P.creme,
    onSurface: P.tinta,
    onSurfaceVariant: P.apagado,
    outline: P.apagado,
    outlineVariant: P.borda,
    error: P.vermelho,
  );
  const body = TextStyle(fontSize: 18, height: 1.4, color: P.tinta);
  final text = const TextTheme(
    displaySmall: TextStyle(fontFamily: serif, fontSize: 36, fontWeight: FontWeight.w700, color: P.marinho),
    headlineMedium: TextStyle(fontFamily: serif, fontSize: 30, fontWeight: FontWeight.w700, color: P.marinho),
    headlineSmall: TextStyle(fontFamily: serif, fontSize: 26, fontWeight: FontWeight.w700, color: P.marinho),
    titleLarge: TextStyle(fontFamily: serif, fontSize: 22, fontWeight: FontWeight.w700, color: P.marinho),
    titleMedium: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: P.tinta),
    titleSmall: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: P.tinta),
    bodyLarge: body,
    bodyMedium: TextStyle(fontSize: 17, height: 1.4, color: P.texto),
    bodySmall: TextStyle(fontSize: 15, height: 1.35, color: P.apagado),
    labelLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    labelMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: P.apagado),
  );
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: P.creme,
    textTheme: text,
    appBarTheme: const AppBarTheme(
      backgroundColor: P.creme,
      foregroundColor: P.marinho,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(fontFamily: serif, fontSize: 24, fontWeight: FontWeight.w700, color: P.marinho),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: P.borda)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        backgroundColor: P.marinho,
        foregroundColor: Colors.white,
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        foregroundColor: P.marinho,
        side: const BorderSide(color: P.marinho, width: 1.5),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: P.douradoTexto, textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      labelStyle: const TextStyle(fontSize: 17, color: P.apagado),
      floatingLabelStyle: const TextStyle(fontSize: 17, color: P.marinho),
      border: border(P.borda),
      enabledBorder: border(P.borda),
      focusedBorder: border(P.marinho, 2),
      errorBorder: border(P.vermelho),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: P.trilho,
      height: 80,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(fontSize: 15, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500, color: s.contains(WidgetState.selected) ? P.marinho : P.apagado),
      ),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 28, color: s.contains(WidgetState.selected) ? P.marinho : P.apagado)),
    ),
    chipTheme: const ChipThemeData(side: BorderSide(color: P.borda), labelStyle: TextStyle(fontSize: 16, color: P.tinta)),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: P.marinho,
      contentTextStyle: const TextStyle(fontSize: 17, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: const DividerThemeData(color: P.borda, space: 1),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.zero, titleTextStyle: TextStyle(fontSize: 18, color: P.tinta)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? P.marinho : null),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: P.marinho, linearTrackColor: P.trilho),
  );
}
