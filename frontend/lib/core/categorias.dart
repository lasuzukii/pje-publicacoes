import 'package:material_ui/material_ui.dart';

import 'texto.dart';

/// Categoria obrigatória de toda publicação, vinda do tipo de comunicação do
/// PJe (docs/API.md, campo `categoria`). Diferente das pastas, que são do
/// usuário.
enum Categoria {
  intimacao('intimacao', 'Intimação', Color(0xFF1E5AA8)),
  citacao('citacao', 'Citação', Color(0xFFB45309)),
  notificacao('notificacao', 'Notificação', Color(0xFF2E7D4F)),
  edital('edital', 'Edital', Color(0xFF7B3FA0)),
  listaDistribuicao('lista_distribuicao', 'Distribuição', Color(0xFF546E7A)),
  pauta('pauta', 'Pauta', Color(0xFF8A4B08)),
  outros('outros', 'Outros', Color(0xFF5B6475));

  const Categoria(this.id, this.nome, this.cor);

  /// Valor no JSON e no filtro `categoria=`.
  final String id;
  final String nome;
  final Color cor;

  static Categoria porId(String id) =>
      values.firstWhere((c) => c.id == id, orElse: () => outros);

  /// Mesma regra do servidor, para quando o campo não vem (servidor antigo,
  /// cache velho): pelo tipo de comunicação, sem acento.
  static Categoria doTipo(String tipoComunicacao) {
    final t = normalizar(tipoComunicacao);
    if (t.contains('intimac')) return intimacao;
    if (t.contains('citac')) return citacao;
    if (t.contains('notific')) return notificacao;
    if (t.contains('edital')) return edital;
    if (t.contains('distribui')) return listaDistribuicao;
    if (t.contains('pauta')) return pauta;
    return outros;
  }
}
