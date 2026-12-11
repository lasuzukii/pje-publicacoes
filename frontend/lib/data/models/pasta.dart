import 'package:flutter/painting.dart';

import '../../core/formatos.dart';

/// Pasta para organizar as publicações salvas.
class Pasta {
  const Pasta({
    required this.id,
    required this.nome,
    this.cor = '',
    this.total = 0,
    this.criadoEm,
  });

  final int id;
  final String nome;

  /// `#RRGGBB` ou vazio.
  final String cor;
  final int total;
  final DateTime? criadoEm;

  Color? get corComoColor {
    if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(cor)) return null;
    return Color(int.parse('FF${cor.substring(1)}', radix: 16));
  }

  factory Pasta.fromJson(Map<String, dynamic> j) => Pasta(
        id: j['id'] as int,
        nome: j['nome'] as String? ?? '',
        cor: j['cor'] as String? ?? '',
        total: j['total'] as int? ?? 0,
        criadoEm: lerDataHora(j['criado_em']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'cor': cor,
        'total': total,
        'criado_em': criadoEm?.toIso8601String(),
      };

  Pasta copyWith({String? nome, String? cor, int? total}) => Pasta(
        id: id,
        nome: nome ?? this.nome,
        cor: cor ?? this.cor,
        total: total ?? this.total,
        criadoEm: criadoEm,
      );

  /// Cores sugeridas ao criar uma pasta.
  static const cores = [
    '#E53935', '#FB8C00', '#FDD835', '#43A047', //
    '#1E88E5', '#8E24AA', '#6D4C41', '#546E7A',
  ];
}
