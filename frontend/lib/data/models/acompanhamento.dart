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
