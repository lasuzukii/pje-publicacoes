import '../../core/formatos.dart';

/// Andamento do processo no DataJud (Tabela Processual Unificada do CNJ).
class MovimentoDatajud {
  const MovimentoDatajud({
    required this.descricao,
    this.dataHora,
    this.orgaoJulgador = '',
    this.grau = '',
  });

  /// Nome com os complementos: "Conclusão (para julgamento)".
  final String descricao;
  final DateTime? dataHora;
  final String orgaoJulgador;
  final String grau;

  factory MovimentoDatajud.fromJson(Map<String, dynamic> j) {
    final nome = j['nome'] as String? ?? '';
    final desc = j['descricao'] as String? ?? '';
    return MovimentoDatajud(
      descricao: desc.isNotEmpty ? desc : nome,
      dataHora: lerDataHora(j['data_hora']),
      orgaoJulgador: j['orgao_julgador'] as String? ?? '',
      grau: j['grau'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'descricao': descricao,
    'data_hora': dataHora?.toIso8601String(),
    'orgao_julgador': orgaoJulgador,
    'grau': grau,
  };
}

/// Dados do processo que o Diário não traz, vindos do DataJud pelo servidor
/// (docs/API.md, v1.11): distribuição, assuntos, órgão, grau, sigilo e
/// andamentos.
class ProcessoDatajud {
  const ProcessoDatajud({
    required this.numeroProcesso,
    required this.situacao,
    this.mensagem = '',
    this.atualizando = false,
    this.consultadoEm,
    this.tribunal = '',
    this.dataAjuizamento,
    this.classe = '',
    this.assuntos = const [],
    this.orgaoJulgador = '',
    this.grau = '',
    this.grauDescricao = '',
    this.nivelSigilo,
    this.sigiloDescricao = '',
    this.sistema = '',
    this.formato = '',
    this.ultimaAtualizacaoTribunal,
    this.totalMovimentos = 0,
    this.movimentos = const [],
  });

  final String numeroProcesso;

  /// `ok`, `buscando`, `nao_encontrado` ou `indisponivel`.
  final String situacao;
  final String mensagem;
  final bool atualizando;
  final DateTime? consultadoEm;
  final String tribunal;
  final DateTime? dataAjuizamento;
  final String classe;
  final List<String> assuntos;
  final String orgaoJulgador;
  final String grau;
  final String grauDescricao;
  final int? nivelSigilo;
  final String sigiloDescricao;
  final String sistema;
  final String formato;
  final DateTime? ultimaAtualizacaoTribunal;
  final int totalMovimentos;
  final List<MovimentoDatajud> movimentos;

  bool get ok => situacao == 'ok';

  /// O servidor ainda está consultando: perguntar de novo daqui a pouco.
  bool get buscando => situacao == 'buscando';

  bool get sigiloso => (nivelSigilo ?? 0) > 0;

  factory ProcessoDatajud.fromJson(Map<String, dynamic> j) => ProcessoDatajud(
    numeroProcesso: j['numero_processo'] as String? ?? '',
    situacao: j['situacao'] as String? ?? 'indisponivel',
    mensagem: j['mensagem'] as String? ?? '',
    atualizando: j['atualizando'] as bool? ?? false,
    consultadoEm: lerDataHora(j['consultado_em']),
    tribunal: j['tribunal'] as String? ?? '',
    dataAjuizamento:
        j['data_ajuizamento'] is String &&
            (j['data_ajuizamento'] as String).isNotEmpty
        ? lerDataApi(j['data_ajuizamento'] as String)
        : null,
    classe: j['classe'] as String? ?? '',
    assuntos: [
      for (final a in j['assuntos'] as List? ?? const [])
        if (a is String && a.trim().isNotEmpty) a.trim(),
    ],
    orgaoJulgador: j['orgao_julgador'] as String? ?? '',
    grau: j['grau'] as String? ?? '',
    grauDescricao: j['grau_descricao'] as String? ?? '',
    nivelSigilo: (j['nivel_sigilo'] as num?)?.toInt(),
    sigiloDescricao: j['sigilo_descricao'] as String? ?? '',
    sistema: j['sistema'] as String? ?? '',
    formato: j['formato'] as String? ?? '',
    ultimaAtualizacaoTribunal: lerDataHora(j['ultima_atualizacao_tribunal']),
    totalMovimentos: (j['total_movimentos'] as num?)?.toInt() ?? 0,
    movimentos: [
      for (final m in j['movimentos'] as List? ?? const [])
        if (m is Map<String, dynamic>) MovimentoDatajud.fromJson(m),
    ],
  );

  Map<String, dynamic> toJson() => {
    'numero_processo': numeroProcesso,
    'situacao': situacao,
    'mensagem': mensagem,
    'atualizando': atualizando,
    'consultado_em': consultadoEm?.toIso8601String(),
    'tribunal': tribunal,
    'data_ajuizamento': dataAjuizamento == null
        ? null
        : dataApi(dataAjuizamento!),
    'classe': classe,
    'assuntos': assuntos,
    'orgao_julgador': orgaoJulgador,
    'grau': grau,
    'grau_descricao': grauDescricao,
    'nivel_sigilo': nivelSigilo,
    'sigilo_descricao': sigiloDescricao,
    'sistema': sistema,
    'formato': formato,
    'ultima_atualizacao_tribunal': ultimaAtualizacaoTribunal?.toIso8601String(),
    'total_movimentos': totalMovimentos,
    'movimentos': [for (final m in movimentos) m.toJson()],
  };
}
