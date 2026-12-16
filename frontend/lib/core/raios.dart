import 'package:material_ui/material_ui.dart';

/// Raios de borda do app: poucos valores, centralizados aqui para que a
/// aparência seja séria e uniforme. Avatares e fotos de pessoas continuam
/// circulares (CircleAvatar) e não usam estes valores.
abstract final class Raios {
  /// Selos, etiquetas e detalhes pequenos.
  static const pequeno = 4.0;

  /// Botões, campos, chips, abas e itens de lista.
  static const medio = 6.0;

  /// Cartões, painéis e caixas maiores.
  static const grande = 8.0;

  /// Balões de fala e folhas (bottom sheets).
  static const balao = 10.0;

  /// Diálogos.
  static const dialogo = 16.0;

  static BorderRadius get bPequeno => BorderRadius.circular(pequeno);
  static BorderRadius get bMedio => BorderRadius.circular(medio);
  static BorderRadius get bGrande => BorderRadius.circular(grande);
  static BorderRadius get bBalao => BorderRadius.circular(balao);
  static BorderRadius get bDialogo => BorderRadius.circular(dialogo);
}
