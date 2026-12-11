import '../models/publicacao.dart';

/// Alteração feita offline (lida, favorita, nota) esperando para ser enviada.
class AlteracaoPendente {
  AlteracaoPendente(
    this.perfilId,
    this.publicacaoId, {
    this.lida,
    this.favorita,
    this.nota,
    this.pastas,
  });
  final int perfilId;
  final int publicacaoId;
  bool? lida;
  bool? favorita;
  String? nota;
  List<int>? pastas;

  Map<String, dynamic> toJson() => {
    'perfil_id': perfilId,
    'publicacao_id': publicacaoId,
    'lida': ?lida,
    'favorita': ?favorita,
    'nota': ?nota,
    'pastas': ?pastas,
  };

  factory AlteracaoPendente.fromJson(Map<String, dynamic> j) =>
      AlteracaoPendente(
        j['perfil_id'] as int,
        j['publicacao_id'] as int,
        lida: j['lida'] as bool?,
        favorita: j['favorita'] as bool?,
        nota: j['nota'] as String?,
        pastas: (j['pastas'] as List?)?.cast<int>(),
      );

  Publicacao aplicar(Publicacao p) => p.copyWith(
    lida: lida,
    favorita: favorita,
    nota: nota,
    pastas: pastas ?? (favorita == false ? const [] : null),
  );
}
