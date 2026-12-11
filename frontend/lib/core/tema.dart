import 'package:material_ui/material_ui.dart';

import 'estagiarios.dart';

/// Identidade "papel timbrado": fundo creme, cartões brancos, a cor do
/// estagiário escolhido como cor principal, âmbar só para prazos e títulos
/// em fonte serifada.
ThemeData temaClaro([Estagiario e = Estagiario.padrao]) =>
    _tema(e, Brightness.light);
ThemeData temaEscuro([Estagiario e = Estagiario.padrao]) =>
    _tema(e, Brightness.dark);

/// Fonte única do app, do PDF e do e-mail: Nunito (sem serifa, levemente
/// arredondada; licença OFL, ver assets/fontes/LICENCA.txt).
const fonteApp = 'Nunito';

/// Cores que não mudam com o estagiário.
@immutable
class CoresFixas extends ThemeExtension<CoresFixas> {
  const CoresFixas({
    required this.prazoFundo,
    required this.prazoTexto,
    required this.cartao,
    required this.borda,
  });

  /// Selo de prazo e audiência (âmbar). 5,4:1 no tema claro.
  final Color prazoFundo;
  final Color prazoTexto;
  final Color cartao;
  final Color borda;

  static const claro = CoresFixas(
    prazoFundo: Color(0xFFFFF4DC),
    prazoTexto: Color(0xFF8A5A00),
    cartao: Colors.white,
    borda: Color(0xFFE4E0D6),
  );
  static const escuro = CoresFixas(
    prazoFundo: Color(0xFF4A3500),
    prazoTexto: Color(0xFFFFDDA0),
    cartao: Color(0xFF1F2227),
    borda: Color(0xFF3A3E46),
  );

  static CoresFixas de(BuildContext context) =>
      Theme.of(context).extension<CoresFixas>() ?? claro;

  @override
  CoresFixas copyWith({
    Color? prazoFundo,
    Color? prazoTexto,
    Color? cartao,
    Color? borda,
  }) => CoresFixas(
    prazoFundo: prazoFundo ?? this.prazoFundo,
    prazoTexto: prazoTexto ?? this.prazoTexto,
    cartao: cartao ?? this.cartao,
    borda: borda ?? this.borda,
  );

  @override
  CoresFixas lerp(CoresFixas? other, double t) {
    if (other == null) return this;
    return CoresFixas(
      prazoFundo: Color.lerp(prazoFundo, other.prazoFundo, t)!,
      prazoTexto: Color.lerp(prazoTexto, other.prazoTexto, t)!,
      cartao: Color.lerp(cartao, other.cartao, t)!,
      borda: Color.lerp(borda, other.borda, t)!,
    );
  }
}

TextStyle? _titulo(TextStyle? s) => s?.copyWith(fontWeight: FontWeight.w700);

ThemeData _tema(Estagiario e, Brightness b) {
  final claro = b == Brightness.light;
  var cores = ColorScheme.fromSeed(seedColor: e.cor, brightness: b);
  if (claro) {
    cores = cores.copyWith(
      primary: e.cor,
      onPrimary: Colors.white,
      primaryContainer: e.tom,
      onPrimaryContainer: const Color(0xFF1B2A4A),
      surface: const Color(0xFFF7F5F0),
      onSurface: const Color(0xFF1B2A4A),
      onSurfaceVariant: const Color(0xFF5B6475),
      outlineVariant: CoresFixas.claro.borda,
      surfaceContainerLowest: Colors.white,
    );
  }
  final fixas = claro ? CoresFixas.claro : CoresFixas.escuro;
  final base = ThemeData(
    colorScheme: cores,
    useMaterial3: true,
    fontFamily: fonteApp,
  );
  final t = base.textTheme;
  return base.copyWith(
    visualDensity: VisualDensity.standard,
    scaffoldBackgroundColor: cores.surface,
    extensions: [fixas],
    textTheme: t.copyWith(
      headlineLarge: _titulo(t.headlineLarge),
      headlineMedium: _titulo(t.headlineMedium),
      headlineSmall: _titulo(t.headlineSmall),
      titleLarge: _titulo(t.titleLarge),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: cores.surface,
      scrolledUnderElevation: 1,
      titleTextStyle: _titulo(t.titleLarge)?.copyWith(color: cores.onSurface),
    ),
    cardTheme: CardThemeData(
      color: fixas.cartao,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: fixas.borda),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: fixas.cartao,
      indicatorColor: cores.primaryContainer,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: fixas.cartao,
      indicatorColor: cores.primaryContainer,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    inputDecorationTheme: InputDecorationTheme(
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: fixas.cartao,
      // Exemplo bem mais claro que o texto digitado, para não parecer preenchido.
      hintStyle: TextStyle(
        color: cores.onSurfaceVariant.withValues(alpha: 0.5),
        fontStyle: FontStyle.italic,
      ),
    ),
  );
}
