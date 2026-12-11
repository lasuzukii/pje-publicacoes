import 'package:material_ui/material_ui.dart';

/// Azul-marinho sóbrio, tom de escritório de advocacia.
const _semente = Color(0xFF1F3A68);

ThemeData temaClaro() => _tema(Brightness.light);
ThemeData temaEscuro() => _tema(Brightness.dark);

ThemeData _tema(Brightness b) {
  final cores = ColorScheme.fromSeed(seedColor: _semente, brightness: b);
  return ThemeData(
    colorScheme: cores,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: cores.surface,
      scrolledUnderElevation: 1,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
  );
}
