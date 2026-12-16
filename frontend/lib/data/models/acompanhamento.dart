import '../../core/formatos.dart';
import '../../core/texto.dart';
import 'publicacao.dart';

/// Processo acompanhado (aba Salvas > Processos): junta todas as publicações
/// do mesmo processo que o servidor conhece, sejam ou não do advogado.
class ProcessoAcompanhado {
  const ProcessoAcompanhado({
    required this.numeroProcesso,
    this.numeroProcessoMascara = '',
    this.tribunal = '',
    this.classe = '',
    this.orgao = '',
    this.partes = const [],
    this.total = 0,
    this.ultimaData,
    this.criadoEm,
    this.acompanhado = true,
  });

  /// Só dígitos.
  final String numeroProcesso;
  final String numeroProcessoMascara;
  final String tribunal;
  final String classe;
  final String orgao;
  final List<String> partes;

  /// Quantas publicações deste processo o servidor conhece.
  final int total;
  final DateTime? ultimaData;
  final DateTime? criadoEm;

  /// Na lista de processos de um cliente: se já está em Processos.
  final bool acompanhado;

  String get processo => numeroProcessoMascara.isNotEmpty
      ? numeroProcessoMascara
      : mascaraProcesso(numeroProcesso);

  factory ProcessoAcompanhado.fromJson(Map<String, dynamic> j) =>
      ProcessoAcompanhado(
        numeroProcesso: j['numero_processo'] as String? ?? '',
        numeroProcessoMascara: j['numero_processo_mascara'] as String? ?? '',
        tribunal: j['tribunal'] as String? ?? '',
        classe: j['classe'] as String? ?? '',
        orgao: j['orgao'] as String? ?? '',
        partes: [
          for (final x in (j['partes'] as List? ?? const [])) x as String,
        ],
        total: j['total'] as int? ?? 0,
        ultimaData: j['ultima_data'] is String
            ? lerDataApi(j['ultima_data'] as String)
            : null,
        criadoEm: lerDataHora(j['criado_em']),
        acompanhado: j['acompanhado'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
    'numero_processo': numeroProcesso,
    'numero_processo_mascara': numeroProcessoMascara,
    'tribunal': tribunal,
    'classe': classe,
    'orgao': orgao,
    'partes': partes,
    'total': total,
    'ultima_data': ultimaData == null ? null : dataApi(ultimaData!),
    'criado_em': criadoEm?.toIso8601String(),
    'acompanhado': acompanhado,
  };

  /// Monta a partir das publicações conhecidas (modo demonstração e offline).
  factory ProcessoAcompanhado.dasPublicacoes(
    String numero,
    Iterable<Publicacao> pubs, {
    DateTime? criadoEm,
    bool acompanhado = true,
  }) {
    final doProcesso = [
      for (final p in pubs)
        if (p.numeroProcesso == numero) p,
    ]..sort((a, b) => b.dataDisponibilizacao.compareTo(a.dataDisponibilizacao));
    final ultima = doProcesso.firstOrNull;
    return ProcessoAcompanhado(
      numeroProcesso: numero,
      numeroProcessoMascara:
          ultima?.numeroProcessoMascara ?? mascaraProcesso(numero),
      tribunal: ultima?.tribunal ?? '',
      classe: ultima?.classe ?? '',
      orgao: ultima?.orgao ?? '',
      partes: [for (final d in ultima?.destinatarios ?? const []) d.nome],
      total: doProcesso.length,
      ultimaData: ultima?.dataDisponibilizacao,
      criadoEm: criadoEm,
      acompanhado: acompanhado,
    );
  }
}

/// Cliente acompanhado (aba Salvas > Clientes): a parte e os processos em que
/// ela aparece nas publicações.
class ClienteAcompanhado {
  const ClienteAcompanhado({
    required this.id,
    required this.nome,
    this.processos = const [],
    this.total = 0,
    this.ultimaData,
    this.criadoEm,
  });

  final int id;
  final String nome;
  final List<ProcessoAcompanhado> processos;

  /// Publicações em que o cliente aparece.
  final int total;
  final DateTime? ultimaData;
  final DateTime? criadoEm;

  /// O nome do cliente aparece entre as partes da publicação (sem diferenciar
  /// acento nem maiúsculas), como o servidor compara.
  bool aparecemEm(Publicacao p) => p.destinatarios.any(
    (d) => normalizarNome(d.nome).contains(normalizarNome(nome)),
  );

  static String normalizarNome(String nome) =>
      normalizar(nome)
          .split(RegExp(r'\s+'))
          .where((x) => x.isNotEmpty)
          .join(' ');

  factory ClienteAcompanhado.fromJson(Map<String, dynamic> j) =>
      ClienteAcompanhado(
        id: j['id'] as int,
        nome: j['nome'] as String? ?? '',
        processos: [
          for (final x in (j['processos'] as List? ?? const []))
            ProcessoAcompanhado.fromJson(Map<String, dynamic>.from(x as Map)),
        ],
        total: j['total'] as int? ?? 0,
        ultimaData: j['ultima_data'] is String
            ? lerDataApi(j['ultima_data'] as String)
            : null,
        criadoEm: lerDataHora(j['criado_em']),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nome': nome,
    'processos': [for (final p in processos) p.toJson()],
    'total': total,
    'ultima_data': ultimaData == null ? null : dataApi(ultimaData!),
    'criado_em': criadoEm?.toIso8601String(),
  };

  /// Monta a partir das publicações conhecidas (modo demonstração e offline).
  factory ClienteAcompanhado.dasPublicacoes(
    int id,
    String nome,
    Iterable<Publicacao> pubs, {
    DateTime? criadoEm,
    Set<String> acompanhados = const {},
  }) {
    final base = ClienteAcompanhado(id: id, nome: nome);
    final dele = [
      for (final p in pubs)
        if (p.numeroProcesso.isNotEmpty && base.aparecemEm(p)) p,
    ]..sort((a, b) => b.dataDisponibilizacao.compareTo(a.dataDisponibilizacao));
    final numeros = <String>[];
    for (final p in dele) {
      if (!numeros.contains(p.numeroProcesso)) numeros.add(p.numeroProcesso);
    }
    return ClienteAcompanhado(
      id: id,
      nome: nome,
      processos: [
        for (final n in numeros)
          ProcessoAcompanhado.dasPublicacoes(
            n,
            dele,
            acompanhado: acompanhados.contains(n),
          ),
      ],
      total: dele.length,
      ultimaData: dele.firstOrNull?.dataDisponibilizacao,
      criadoEm: criadoEm,
    );
  }
}

/// Situação do processo na ficha do detalhe (docs/API.md, v1.10): status,
/// fase, decisão e encerramento, definidos por alguém do escritório. Vale
/// para todas as publicações do processo e para todo o escritório.
class SituacaoProcesso {
  const SituacaoProcesso({
    required this.numeroProcesso,
    this.status = '',
    this.fase = '',
    this.decisao = '',
    this.encerramento,
    this.definidoPor,
    this.definidoEm,
  });

  /// Só dígitos.
  final String numeroProcesso;
  final String status;
  final String fase;
  final String decisao;
  final DateTime? encerramento;
  final AutorAnotacao? definidoPor;
  final DateTime? definidoEm;

  bool get vazia =>
      status.isEmpty && fase.isEmpty && decisao.isEmpty && encerramento == null;

  /// Sugestões das telas; a pessoa pode digitar outra.
  static const statusSugeridos = [
    'Ativo',
    'Suspenso',
    'Arquivado',
    'Encerrado',
  ];
  static const fasesSugeridas = [
    'Aguardando citação',
    'Conhecimento',
    'Instrução',
    'Sentença',
    'Recurso',
    'Cumprimento de sentença',
    'Execução',
  ];
  static const decisoesSugeridas = [
    'Nenhuma',
    'Procedente',
    'Parcialmente procedente',
    'Improcedente',
    'Acordo',
    'Extinto sem mérito',
  ];

  factory SituacaoProcesso.fromJson(Map<String, dynamic> j) => SituacaoProcesso(
    numeroProcesso: j['numero_processo'] as String? ?? '',
    status: j['status'] as String? ?? '',
    fase: j['fase'] as String? ?? '',
    decisao: j['decisao'] as String? ?? '',
    encerramento: j['encerramento'] is String
        ? lerDataApi(j['encerramento'] as String)
        : null,
    definidoPor: j['definido_por'] is Map<String, dynamic>
        ? AutorAnotacao.fromJson(j['definido_por'] as Map<String, dynamic>)
        : null,
    definidoEm: lerDataHora(j['definido_em']),
  );

  /// Corpo do PUT (sem quem/quando, que o servidor põe).
  Map<String, dynamic> paraEnviar() => {
    'status': status,
    'fase': fase,
    'decisao': decisao,
    'encerramento': encerramento == null ? null : dataApi(encerramento!),
  };

  Map<String, dynamic> toJson() => {
    'numero_processo': numeroProcesso,
    ...paraEnviar(),
    'definido_por': definidoPor?.toJson(),
    'definido_em': definidoEm?.toIso8601String(),
  };
}
