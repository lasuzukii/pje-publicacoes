import '../../core/categorias.dart';
import '../../core/formatos.dart';
import '../../core/texto.dart';

class Destinatario {
  const Destinatario({required this.nome, this.polo = ''});
  final String nome;

  /// "A" ativo, "P" passivo ou vazio.
  final String polo;

  String get poloDescricao => switch (polo) {
    'A' => 'Polo ativo',
    'P' => 'Polo passivo',
    _ => '',
  };

  factory Destinatario.fromJson(Map<String, dynamic> j) => Destinatario(
    nome: corrigirCaixa(j['nome'] as String? ?? ''),
    polo: j['polo'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {'nome': nome, 'polo': polo};
}

class AdvogadoPublicacao {
  const AdvogadoPublicacao({
    required this.nome,
    this.numeroOab = '',
    this.ufOab = '',
  });
  final String nome;
  final String numeroOab;
  final String ufOab;

  String get oab => numeroOab.isEmpty ? '' : 'OAB $numeroOab/$ufOab';

  factory AdvogadoPublicacao.fromJson(Map<String, dynamic> j) =>
      AdvogadoPublicacao(
        nome: corrigirCaixa(j['nome'] as String? ?? ''),
        numeroOab: j['numero_oab'] as String? ?? '',
        ufOab: j['uf_oab'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    'nome': nome,
    'numero_oab': numeroOab,
    'uf_oab': ufOab,
  };
}

/// Quem escreveu a anotação (conta logada, docs/API.md "Anotações").
class AutorAnotacao {
  const AutorAnotacao({required this.id, required this.nome});
  final String id;
  final String nome;

  factory AutorAnotacao.fromJson(Map<String, dynamic> j) =>
      AutorAnotacao(id: '${j['id'] ?? ''}', nome: j['nome'] as String? ?? '');

  Map<String, dynamic> toJson() => {'id': id, 'nome': nome};
}

/// Uma anotação da publicação, com data, autor e anexos próprios.
class Anotacao {
  const Anotacao({
    required this.id,
    required this.texto,
    this.autor,
    this.criadoEm,
    this.editadoEm,
    this.anexos = const [],
  });

  /// 0 = a anotação única de servidor antigo (campo `nota`).
  final int id;
  final String texto;
  final AutorAnotacao? autor;
  final DateTime? criadoEm;
  final DateTime? editadoEm;
  final List<Anexo> anexos;

  bool get antiga => id == 0;

  factory Anotacao.fromJson(Map<String, dynamic> j) => Anotacao(
    id: j['id'] as int,
    texto: j['texto'] as String? ?? '',
    autor: j['autor'] is Map<String, dynamic>
        ? AutorAnotacao.fromJson(j['autor'] as Map<String, dynamic>)
        : null,
    criadoEm: j['criado_em'] == null
        ? null
        : DateTime.tryParse(j['criado_em'] as String),
    editadoEm: j['editado_em'] == null
        ? null
        : DateTime.tryParse(j['editado_em'] as String),
    anexos: [
      for (final a in (j['anexos'] as List? ?? const []))
        Anexo.fromJson(a as Map<String, dynamic>),
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'texto': texto,
    'autor': autor?.toJson(),
    'criado_em': criadoEm?.toIso8601String(),
    'editado_em': editadoEm?.toIso8601String(),
    'anexos': [for (final a in anexos) a.toJson()],
  };

  Anotacao copyWith({String? texto, List<Anexo>? anexos}) => Anotacao(
    id: id,
    texto: texto ?? this.texto,
    autor: autor,
    criadoEm: criadoEm,
    editadoEm: editadoEm,
    anexos: anexos ?? this.anexos,
  );
}

/// Arquivo (foto ou documento) anexado à anotação da publicação.
class Anexo {
  const Anexo({
    required this.id,
    required this.nome,
    this.tipo = '',
    this.tamanho = 0,
    this.criadoEm,
  });

  final int id;
  final String nome;

  /// Tipo MIME, ex.: "image/jpeg", "application/pdf".
  final String tipo;

  /// Em bytes.
  final int tamanho;
  final DateTime? criadoEm;

  bool get imagem => tipo.startsWith('image/');

  /// "230 KB", "1,4 MB".
  String get tamanhoLegivel {
    if (tamanho < 1024) return '$tamanho B';
    if (tamanho < 1024 * 1024) return '${(tamanho / 1024).round()} KB';
    return '${(tamanho / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
  }

  factory Anexo.fromJson(Map<String, dynamic> j) => Anexo(
    id: j['id'] as int,
    nome: j['nome'] as String? ?? 'arquivo',
    tipo: j['tipo'] as String? ?? '',
    tamanho: j['tamanho'] as int? ?? 0,
    criadoEm: lerDataHora(j['criado_em']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nome': nome,
    'tipo': tipo,
    'tamanho': tamanho,
    'criado_em': criadoEm?.toIso8601String(),
  };
}

/// Prazo ou audiência encontrado no texto, com data (docs/API.md,
/// "Destaques de prazo e audiência"). Para prazo em dias a data é estimada.
class PrazoPublicacao {
  const PrazoPublicacao({
    required this.tipo,
    required this.rotulo,
    required this.data,
    this.estimada = true,
    this.editada = false,
    this.dataCalculada,
    this.regra = '',
    this.emDobro = false,
    this.definidoPor,
    this.definidoEm,
    this.confirmado = false,
    this.confirmadoPor,
    this.confirmadoEm,
  });

  /// "audiencia" ou "prazo".
  final String tipo;
  final String rotulo;
  final DateTime data;
  final bool estimada;

  /// A pessoa corrigiu a data final (feriado etc.). O prazo em dias continua
  /// o do texto; [dataCalculada] é a que o app tinha estimado.
  final bool editada;
  final DateTime? dataCalculada;

  /// Como a data foi contada (tipo de processo, dias úteis ou corridos,
  /// recesso, feriados). Vazio em audiência.
  final String regra;

  /// Prazo contado em dobro (Fazenda Pública, MP, Defensoria ou o texto diz).
  final bool emDobro;

  /// Quem definiu a data final no calendário (com [editada]). Nulo com
  /// [editada] = foi a própria pessoa sem login (ou servidor antigo).
  final AutorAnotacao? definidoPor;
  final DateTime? definidoEm;

  /// Alguém conferiu e marcou que esta data está certa (bolinha verde).
  final bool confirmado;
  final AutorAnotacao? confirmadoPor;
  final DateTime? confirmadoEm;

  bool get audiencia => tipo == 'audiencia';

  factory PrazoPublicacao.fromJson(Map<String, dynamic> j) => PrazoPublicacao(
    tipo: j['tipo'] as String? ?? 'prazo',
    rotulo: j['rotulo'] as String? ?? '',
    data: lerDataApi(j['data'] as String),
    estimada: j['estimada'] as bool? ?? true,
    editada: j['editada'] as bool? ?? false,
    dataCalculada: j['data_calculada'] is String
        ? lerDataApi(j['data_calculada'] as String)
        : null,
    regra: j['regra'] as String? ?? '',
    emDobro: j['em_dobro'] as bool? ?? false,
    definidoPor: j['definido_por'] is Map<String, dynamic>
        ? AutorAnotacao.fromJson(j['definido_por'] as Map<String, dynamic>)
        : null,
    definidoEm: lerDataHora(j['definido_em']),
    confirmado: j['confirmado'] as bool? ?? false,
    confirmadoPor: j['confirmado_por'] is Map<String, dynamic>
        ? AutorAnotacao.fromJson(j['confirmado_por'] as Map<String, dynamic>)
        : null,
    confirmadoEm: lerDataHora(j['confirmado_em']),
  );

  Map<String, dynamic> toJson() => {
    'tipo': tipo,
    'rotulo': rotulo,
    'data': dataApi(data),
    'estimada': estimada,
    'editada': editada,
    if (dataCalculada case final d?) 'data_calculada': dataApi(d),
    if (!audiencia) 'regra': regra,
    if (!audiencia) 'em_dobro': emDobro,
    if (definidoPor case final q?) 'definido_por': q.toJson(),
    if (definidoEm case final d?) 'definido_em': d.toIso8601String(),
    'confirmado': confirmado,
    if (confirmadoPor case final q?) 'confirmado_por': q.toJson(),
    if (confirmadoEm case final d?) 'confirmado_em': d.toIso8601String(),
  };
}

class Publicacao {
  const Publicacao({
    required this.id,
    required this.dataDisponibilizacao,
    this.tribunal = '',
    this.tipoComunicacao = '',
    this.orgao = '',
    this.numeroProcesso = '',
    this.numeroProcessoMascara = '',
    this.classe = '',
    this.tipoDocumento = '',
    this.link = '',
    this.texto = '',
    this.textoHtml = '',
    this.destinatarios = const [],
    this.advogados = const [],
    this.lida = false,
    this.favorita = false,
    this.nota = '',
    this.salva = false,
    this.pastas = const [],
    this.prazo,
    this.anexos = const [],
    this.codigoCategoria = '',
    this.perfisEscritorio = const [],
    this.perfilId,
    List<Anotacao>? anotacoes,
    // Parâmetro nomeado não pode ser privado.
    // ignore: prefer_initializing_formals
  }) : _anotacoes = anotacoes;

  final int id;
  final DateTime dataDisponibilizacao;
  final String tribunal;
  final String tipoComunicacao;
  final String orgao;
  final String numeroProcesso;
  final String numeroProcessoMascara;
  final String classe;
  final String tipoDocumento;
  final String link;
  final String texto;
  final String textoHtml;
  final List<Destinatario> destinatarios;
  final List<AdvogadoPublicacao> advogados;
  final bool lida;
  final bool favorita;
  final String nota;
  final bool salva;

  /// Ids das pastas onde está (docs/API.md). Na interface, [favorita]
  /// aparece como "Salva".
  final List<int> pastas;

  /// Prazo/audiência com data (null se o texto não tem). Pode vir do servidor
  /// ou ser estimado no app (core/prazos.dart).
  final PrazoPublicacao? prazo;

  /// Fotos e documentos anexados à anotação.
  final List<Anexo> anexos;

  /// `categoria` como veio da API (vazio em servidor antigo).
  final String codigoCategoria;

  /// Perfis do escritório (ids) que têm esta publicação: mostra de qual
  /// advogado ela é na pesquisa do escritório.
  final List<int> perfisEscritorio;

  /// Advogado (perfil) da conta a que o item pertence, na lista "Todos os
  /// advogados" (`todos_meus`). Nas outras listas vem nulo.
  final int? perfilId;

  final List<Anotacao>? _anotacoes;

  /// O servidor já manda `anotacoes` (várias, com autor e data). Servidor
  /// antigo só tem a [nota] única.
  bool get temAnotacoes => _anotacoes != null;

  /// Da mais nova para a mais antiga. Em servidor antigo, a [nota] e os
  /// [anexos] viram uma anotação só (id 0).
  List<Anotacao> get anotacoes =>
      _anotacoes ??
      [
        if (nota.trim().isNotEmpty || anexos.isNotEmpty)
          Anotacao(id: 0, texto: nota.trim(), anexos: anexos),
      ];

  /// Categoria obrigatória (Intimação, Citação...). Sem o campo, deduz do
  /// tipo de comunicação, com a mesma regra do servidor.
  Categoria get categoria => codigoCategoria.isNotEmpty
      ? Categoria.porId(codigoCategoria)
      : Categoria.doTipo(tipoComunicacao);

  String get processo => numeroProcessoMascara.isNotEmpty
      ? numeroProcessoMascara
      : mascaraProcesso(numeroProcesso);

  /// Título curto para listas: "Intimação · Despacho".
  String get titulo =>
      [tipoComunicacao, tipoDocumento].where((s) => s.isNotEmpty).join(' · ');

  factory Publicacao.fromJson(Map<String, dynamic> j) => Publicacao(
    id: j['id'] as int,
    dataDisponibilizacao: lerDataApi(j['data_disponibilizacao'] as String),
    tribunal: j['tribunal'] as String? ?? '',
    tipoComunicacao: corrigirCaixa(j['tipo_comunicacao'] as String? ?? ''),
    orgao: corrigirCaixa(j['orgao'] as String? ?? ''),
    numeroProcesso: j['numero_processo'] as String? ?? '',
    numeroProcessoMascara: j['numero_processo_mascara'] as String? ?? '',
    classe: corrigirCaixa(j['classe'] as String? ?? ''),
    tipoDocumento: corrigirCaixa(j['tipo_documento'] as String? ?? ''),
    link: j['link'] as String? ?? '',
    texto: corrigirCaixa(j['texto'] as String? ?? ''),
    textoHtml: j['texto_html'] as String? ?? '',
    destinatarios: [
      for (final d in (j['destinatarios'] as List? ?? const []))
        Destinatario.fromJson(d as Map<String, dynamic>),
    ],
    advogados: [
      for (final a in (j['advogados'] as List? ?? const []))
        AdvogadoPublicacao.fromJson(a as Map<String, dynamic>),
    ],
    lida: j['lida'] as bool? ?? false,
    favorita: j['favorita'] as bool? ?? false,
    nota: j['nota'] as String? ?? '',
    salva: j['salva'] as bool? ?? false,
    pastas: [for (final x in (j['pastas'] as List? ?? const [])) x as int],
    prazo: j['prazo'] is Map<String, dynamic>
        ? PrazoPublicacao.fromJson(j['prazo'] as Map<String, dynamic>)
        : null,
    anexos: [
      for (final a in (j['anexos'] as List? ?? const []))
        Anexo.fromJson(a as Map<String, dynamic>),
    ],
    codigoCategoria: j['categoria'] as String? ?? '',
    perfisEscritorio: [
      for (final x in (j['perfis_escritorio'] as List? ?? const []))
        (x as num).toInt(),
    ],
    perfilId: (j['perfil_id'] as num?)?.toInt(),
    anotacoes: j['anotacoes'] is List
        ? [
            for (final a in j['anotacoes'] as List)
              Anotacao.fromJson(a as Map<String, dynamic>),
          ]
        : null,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'data_disponibilizacao': dataApi(dataDisponibilizacao),
    'tribunal': tribunal,
    'tipo_comunicacao': tipoComunicacao,
    'orgao': orgao,
    'numero_processo': numeroProcesso,
    'numero_processo_mascara': numeroProcessoMascara,
    'classe': classe,
    'tipo_documento': tipoDocumento,
    'link': link,
    'texto': texto,
    'texto_html': textoHtml,
    'destinatarios': [for (final d in destinatarios) d.toJson()],
    'advogados': [for (final a in advogados) a.toJson()],
    'lida': lida,
    'favorita': favorita,
    'nota': nota,
    'salva': salva,
    'pastas': pastas,
    'prazo': prazo?.toJson(),
    'anexos': [for (final a in anexos) a.toJson()],
    'categoria': categoria.id,
    'perfis_escritorio': perfisEscritorio,
    'perfil_id': ?perfilId,
    if (_anotacoes case final l?) 'anotacoes': [for (final a in l) a.toJson()],
  };

  Publicacao copyWith({
    bool? lida,
    bool? favorita,
    String? nota,
    bool? salva,
    List<int>? pastas,
    PrazoPublicacao? Function()? prazo,
    List<Anexo>? anexos,
    List<Anotacao>? anotacoes,
    List<int>? perfisEscritorio,
  }) => Publicacao(
    id: id,
    dataDisponibilizacao: dataDisponibilizacao,
    tribunal: tribunal,
    tipoComunicacao: tipoComunicacao,
    orgao: orgao,
    numeroProcesso: numeroProcesso,
    numeroProcessoMascara: numeroProcessoMascara,
    classe: classe,
    tipoDocumento: tipoDocumento,
    link: link,
    texto: texto,
    textoHtml: textoHtml,
    destinatarios: destinatarios,
    advogados: advogados,
    lida: lida ?? this.lida,
    favorita: favorita ?? this.favorita,
    nota: nota ?? this.nota,
    salva: salva ?? this.salva,
    pastas: pastas ?? this.pastas,
    prazo: prazo != null ? prazo() : this.prazo,
    anexos: anexos ?? this.anexos,
    codigoCategoria: codigoCategoria,
    perfisEscritorio: perfisEscritorio ?? this.perfisEscritorio,
    perfilId: perfilId,
    anotacoes: anotacoes ?? _anotacoes,
  );
}
