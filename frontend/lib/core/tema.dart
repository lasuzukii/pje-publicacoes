import 'package:material_ui/material_ui.dart';

import 'estagiarios.dart';
import 'raios.dart';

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

/// Escala de tipografia do app: só três tamanhos. O destaque vem do peso
/// (negrito) e da cor (mais fraca para o que é de apoio), não de tamanhos
/// novos. As telas usam os estilos do `TextTheme` e não definem `fontSize`.
abstract final class TamanhoFonte {
  /// Títulos de tela, de diálogo e de seção grande.
  static const titulo = 20.0;

  /// Texto corrido, títulos de cartão (em negrito), botões e menus.
  static const corpo = 15.0;

  /// Legendas, datas, selos, rótulos da barra de navegação.
  static const apoio = 12.0;
}

TextStyle? _estilo(
  TextStyle? s,
  double tamanho,
  FontWeight peso, {
  double altura = 1.35,
  double espaco = 0,
}) => s?.copyWith(
  fontSize: tamanho,
  fontWeight: peso,
  height: altura,
  letterSpacing: espaco,
);

/// Encaixa os 15 estilos do Material 3 nos três tamanhos de [TamanhoFonte].
TextTheme _escala(TextTheme t) {
  const titulo = TamanhoFonte.titulo;
  const corpo = TamanhoFonte.corpo;
  const apoio = TamanhoFonte.apoio;
  const negrito = FontWeight.w700;
  const medio = FontWeight.w600;
  const normal = FontWeight.w400;
  return t.copyWith(
    displayLarge: _estilo(t.displayLarge, titulo, negrito, altura: 1.25),
    displayMedium: _estilo(t.displayMedium, titulo, negrito, altura: 1.25),
    displaySmall: _estilo(t.displaySmall, titulo, negrito, altura: 1.25),
    headlineLarge: _estilo(t.headlineLarge, titulo, negrito, altura: 1.25),
    headlineMedium: _estilo(t.headlineMedium, titulo, negrito, altura: 1.25),
    headlineSmall: _estilo(t.headlineSmall, titulo, negrito, altura: 1.25),
    titleLarge: _estilo(t.titleLarge, titulo, negrito, altura: 1.25),
    titleMedium: _estilo(t.titleMedium, corpo, negrito),
    titleSmall: _estilo(t.titleSmall, corpo, medio),
    bodyLarge: _estilo(t.bodyLarge, corpo, normal, altura: 1.45),
    bodyMedium: _estilo(t.bodyMedium, corpo, normal, altura: 1.4),
    bodySmall: _estilo(t.bodySmall, apoio, normal, espaco: 0.2),
    labelLarge: _estilo(t.labelLarge, corpo, medio),
    labelMedium: _estilo(t.labelMedium, apoio, medio, espaco: 0.2),
    labelSmall: _estilo(t.labelSmall, apoio, medio, espaco: 0.2),
  );
}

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
  final t = _escala(base.textTheme);
  return base.copyWith(
    visualDensity: VisualDensity.standard,
    scaffoldBackgroundColor: cores.surface,
    extensions: [fixas],
    textTheme: t,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: cores.surface,
      scrolledUnderElevation: 1,
      titleTextStyle: t.titleLarge?.copyWith(color: cores.onSurface),
    ),
    cardTheme: CardThemeData(
      color: fixas.cartao,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: Raios.bGrande,
        side: BorderSide(color: fixas.borda),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: fixas.cartao,
      indicatorShape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
      indicatorColor: cores.primaryContainer,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: fixas.cartao,
      indicatorShape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
      indicatorColor: cores.primaryContainer,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: Raios.bDialogo),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Raios.balao)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: Raios.bMedio),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: Raios.bMedio),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: RoundedRectangleBorder(borderRadius: Raios.bGrande),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: cores.inverseSurface,
        borderRadius: Raios.bPequeno,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: Raios.bMedio),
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

/// "#RRGGBB" (sem transparência), como o `web/index.html` lê.
String hexDeCor(Color c) {
  String dois(double v) =>
      (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${dois(c.r)}${dois(c.g)}${dois(c.b)}'.toUpperCase();
}

/// Lê "#RRGGBB"; nulo se vier vazio ou fora do formato.
Color? corDeHex(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
}
