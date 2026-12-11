import '../data/models/publicacao.dart';
import 'prazos.dart';
import 'texto.dart';

/// Rótulos por tipo de publicação (docs/API.md, "Rótulos"). Cada publicação
/// tem cada rótulo no máximo uma vez, nesta ordem.
enum RotuloPublicacao {
  audiencia('Audiência'),
  citacao('Citação'),
  intimacao('Intimação'),
  notificacao('Notificação'),
  edital('Edital'),
  sentenca('Sentença'),
  decisao('Decisão'),
  despacho('Despacho');

  const RotuloPublicacao(this.nome);
  final String nome;

  /// Valor na API (`rotulos`, filtro `rotulo`).
  String get id => name;

  static RotuloPublicacao? porId(String id) {
    for (final r in values) {
      if (r.id == id) return r;
    }
    return null;
  }
}

/// Mesma regra do servidor, para quando ele não manda `rotulos`.
List<RotuloPublicacao> calcularRotulos(Publicacao p) {
  final tipo = normalizar(p.tipoComunicacao);
  final doc = normalizar(p.tipoDocumento);
  final texto = normalizar(p.texto);
  final audiencia = encontrarDestaque(p.texto)?.tipo == TipoDestaque.audiencia;
  return [
    if (audiencia) RotuloPublicacao.audiencia,
    if (tipo.contains('citac') || texto.contains('cite-se')) RotuloPublicacao.citacao,
    if (tipo.contains('intimac')) RotuloPublicacao.intimacao,
    if (tipo.contains('notific')) RotuloPublicacao.notificacao,
    if (tipo.contains('edital') || doc.contains('edital')) RotuloPublicacao.edital,
    if (doc.contains('sentenc')) RotuloPublicacao.sentenca,
    if (doc.contains('decis')) RotuloPublicacao.decisao,
    if (doc.contains('despach')) RotuloPublicacao.despacho,
  ];
}

/// Rótulos da publicação: os do servidor ou, se não vieram, os calculados.
List<RotuloPublicacao> rotulosDe(Publicacao p) {
  if (p.rotulos.isNotEmpty) {
    return [
      for (final id in p.rotulos) ?RotuloPublicacao.porId(id)
    ];
  }
  return calcularRotulos(p);
}
