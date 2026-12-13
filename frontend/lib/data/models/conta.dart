/// Pessoa com login (docs/API.md, "Contas e escritório").
class Membro {
  const Membro({
    required this.id,
    required this.nome,
    this.email = '',
    this.fotoUrl,
    this.papel = 'dono',
    this.perfilId,
  });

  /// Texto, ex. "u_12" (o mesmo `autor.id` das anotações).
  final String id;
  final String nome;
  final String email;
  final String? fotoUrl;

  /// "dono" (administra o escritório) ou "membro".
  final String papel;

  /// Perfil (OAB) desta pessoa: o resumo do dia abre nele.
  final int? perfilId;

  bool get dono => papel == 'dono';

  Map<String, Object?> toJson() => {
    'id': id,
    'nome': nome,
    'email': email,
    'foto_url': fotoUrl,
    'papel': papel,
    'perfil_id': perfilId,
  };

  factory Membro.fromJson(Map<String, dynamic> j) => Membro(
    id: j['id'] as String,
    nome: j['nome'] as String? ?? '',
    email: j['email'] as String? ?? '',
    fotoUrl: j['foto_url'] as String?,
    papel: j['papel'] as String? ?? 'membro',
    perfilId: (j['perfil_id'] as num?)?.toInt(),
  );
}

/// Advogado (perfil) que alguém pôs no escritório (v1.5).
class AdvogadoDoEscritorio {
  const AdvogadoDoEscritorio({
    required this.perfilId,
    required this.nome,
    this.oabNumero = '',
    this.oabUf = '',
    this.monitoradoPorId,
    this.monitoradoPorNome = '',
    this.foto,
  });

  /// Foto do advogado (data: URL ou https), como em `Perfil.foto`.
  final String? foto;

  final int perfilId;
  final String nome;
  final String oabNumero;
  final String oabUf;

  /// Quem monitora (id da conta, ex. "u_12"); null em perfil antigo sem dono.
  final String? monitoradoPorId;
  final String monitoradoPorNome;

  String get oab => oabNumero.isEmpty ? '' : '$oabNumero/$oabUf';

  Map<String, Object?> toJson() => {
    'perfil_id': perfilId,
    'nome': nome,
    'oab_numero': oabNumero,
    'oab_uf': oabUf,
    'foto': foto,
    'monitorado_por': monitoradoPorId == null
        ? null
        : {'id': monitoradoPorId, 'nome': monitoradoPorNome},
  };

  factory AdvogadoDoEscritorio.fromJson(Map<String, dynamic> j) {
    final por = j['monitorado_por'] as Map<String, dynamic>?;
    return AdvogadoDoEscritorio(
      perfilId: (j['perfil_id'] as num).toInt(),
      nome: j['nome'] as String? ?? '',
      oabNumero: j['oab_numero'] as String? ?? '',
      oabUf: j['oab_uf'] as String? ?? '',
      monitoradoPorId: por?['id'] as String?,
      monitoradoPorNome: por?['nome'] as String? ?? '',
      foto: j['foto'] as String?,
    );
  }
}

class Escritorio {
  const Escritorio({
    required this.id,
    required this.nome,
    this.tipo = 'individual',
    this.membros = const [],
    this.advogados = const [],
    this.codigo,
  });

  final int id;
  final String nome;

  /// "individual" ou "escritorio".
  final String tipo;

  /// As pessoas (com login) do escritório.
  final List<Membro> membros;

  /// Os advogados monitorados que as pessoas puseram no escritório (v1.5).
  final List<AdvogadoDoEscritorio> advogados;

  /// Código de convite: quem tiver entra no escritório (v1.5).
  final String? codigo;

  bool get individual => tipo == 'individual';

  Map<String, Object?> toJson() => {
    'id': id,
    'nome': nome,
    'tipo': tipo,
    'membros': [for (final m in membros) m.toJson()],
    'advogados': [for (final a in advogados) a.toJson()],
    'codigo': codigo,
  };

  factory Escritorio.fromJson(Map<String, dynamic> j) => Escritorio(
    id: (j['id'] as num).toInt(),
    nome: j['nome'] as String? ?? '',
    tipo: j['tipo'] as String? ?? 'individual',
    membros: [
      for (final m in (j['membros'] as List? ?? const []))
        Membro.fromJson(m as Map<String, dynamic>),
    ],
    advogados: [
      for (final a in (j['advogados'] as List? ?? const []))
        AdvogadoDoEscritorio.fromJson(a as Map<String, dynamic>),
    ],
    codigo: j['codigo'] as String?,
  );
}

class Convite {
  const Convite({
    required this.id,
    required this.email,
    required this.codigo,
    this.escritorio = '',
    this.emailEnviado = false,
  });

  final int id;
  final String email;
  final String codigo;

  /// Nome do escritório (só nos convites recebidos).
  final String escritorio;
  final bool emailEnviado;

  factory Convite.fromJson(Map<String, dynamic> j) => Convite(
    id: (j['id'] as num).toInt(),
    email: j['email'] as String? ?? '',
    codigo: j['codigo'] as String? ?? '',
    escritorio: j['escritorio'] as String? ?? '',
    emailEnviado: j['email_enviado'] as bool? ?? false,
  );
}

/// Um dos escritórios da pessoa (ela pode estar em mais de um; um fica
/// aberto por vez).
class EscritorioDaConta {
  const EscritorioDaConta({
    required this.id,
    required this.nome,
    this.tipo = 'escritorio',
    this.papel = 'membro',
    this.aberto = false,
    this.notificacoesNaoLidas = 0,
  });

  final int id;
  final String nome;
  final String tipo;
  final String papel;
  final bool aberto;

  /// Avisos não lidos deste escritório (cada escritório tem os seus).
  final int notificacoesNaoLidas;

  bool get individual => tipo == 'individual';
  bool get dono => papel == 'dono';

  Map<String, Object?> toJson() => {
    'id': id,
    'nome': nome,
    'tipo': tipo,
    'papel': papel,
    'aberto': aberto,
    'notificacoes_nao_lidas': notificacoesNaoLidas,
  };

  factory EscritorioDaConta.fromJson(Map<String, dynamic> j) =>
      EscritorioDaConta(
        id: (j['id'] as num).toInt(),
        nome: j['nome'] as String? ?? '',
        tipo: j['tipo'] as String? ?? 'escritorio',
        papel: j['papel'] as String? ?? 'membro',
        aberto: j['aberto'] as bool? ?? false,
        notificacoesNaoLidas:
            (j['notificacoes_nao_lidas'] as num?)?.toInt() ?? 0,
      );
}

/// A conta de quem está usando o app: a pessoa, o escritório dela e os
/// convites que ela recebeu.
class Conta {
  const Conta({
    required this.eu,
    required this.escritorio,
    this.convitesRecebidos = const [],
    this.notificacoesNaoLidas = 0,
    this.escritorios = const [],
  });

  final Membro eu;

  /// O escritório aberto agora.
  final Escritorio escritorio;

  /// Todos os escritórios da pessoa (inclui o aberto). Servidor antigo: vazio.
  final List<EscritorioDaConta> escritorios;

  /// Só os escritórios de verdade (sem a conta individual).
  List<EscritorioDaConta> get escritoriosDeVerdade {
    final l = [
      for (final e in escritorios)
        if (!e.individual) e,
    ];
    if (l.isEmpty && !escritorio.individual) {
      return [
        EscritorioDaConta(
          id: escritorio.id,
          nome: escritorio.nome,
          tipo: escritorio.tipo,
          papel: eu.papel,
          aberto: true,
        ),
      ];
    }
    return l;
  }

  final List<Convite> convitesRecebidos;

  /// Menções com @ ainda não vistas (aba Notificações).
  final int notificacoesNaoLidas;

  /// Os outros advogados do escritório (para mencionar com @).
  List<Membro> get colegas => [
    for (final m in escritorio.membros)
      if (m.id != eu.id) m,
  ];

  String get id => eu.id;
  String get nome => eu.nome;
  int? get perfilId => eu.perfilId;
  bool get dono => eu.dono;

  /// Guardada no aparelho para abrir sem internet.
  Map<String, Object?> toJson() => {
    ...eu.toJson(),
    'escritorio': escritorio.toJson(),
    'escritorios': [for (final e in escritorios) e.toJson()],
  };

  factory Conta.fromJson(Map<String, dynamic> j) => Conta(
    eu: Membro.fromJson(j),
    escritorio: Escritorio.fromJson(j['escritorio'] as Map<String, dynamic>),
    convitesRecebidos: [
      for (final c in (j['convites_recebidos'] as List? ?? const []))
        Convite.fromJson(c as Map<String, dynamic>),
    ],
    notificacoesNaoLidas: (j['notificacoes_nao_lidas'] as num?)?.toInt() ?? 0,
    escritorios: [
      for (final e in (j['escritorios'] as List? ?? const []))
        EscritorioDaConta.fromJson(e as Map<String, dynamic>),
    ],
  );
}

/// Aviso para a pessoa: hoje, um colega a mencionou com @ numa anotação
/// (docs/API.md, "Notificações").
class Notificacao {
  const Notificacao({
    required this.id,
    required this.publicacaoId,
    this.tipo = 'mencao',
    this.criadaEm,
    this.lida = false,
    this.autorNome = '',
    this.autorId,
    this.perfilId,
    this.anotacaoId,
    this.texto = '',
    this.titulo = '',
  });

  final int id;
  final String tipo;
  final DateTime? criadaEm;
  final bool lida;
  final String autorNome;
  final String? autorId;

  /// Perfil onde está a anotação.
  final int? perfilId;
  final int publicacaoId;
  final int? anotacaoId;

  /// Trecho da anotação.
  final String texto;

  /// "Intimação · TJSP · Processo 0001234-56..."
  final String titulo;

  Notificacao copyWith({bool? lida}) => Notificacao(
    id: id,
    publicacaoId: publicacaoId,
    tipo: tipo,
    criadaEm: criadaEm,
    lida: lida ?? this.lida,
    autorNome: autorNome,
    autorId: autorId,
    perfilId: perfilId,
    anotacaoId: anotacaoId,
    texto: texto,
    titulo: titulo,
  );

  factory Notificacao.fromJson(Map<String, dynamic> j) {
    final autor = j['autor'] as Map<String, dynamic>?;
    return Notificacao(
      id: (j['id'] as num).toInt(),
      tipo: j['tipo'] as String? ?? 'mencao',
      criadaEm: DateTime.tryParse(j['criada_em'] as String? ?? '')?.toLocal(),
      lida: j['lida'] as bool? ?? false,
      autorNome: autor?['nome'] as String? ?? '',
      autorId: autor?['id'] as String?,
      perfilId: (j['perfil_id'] as num?)?.toInt(),
      publicacaoId: (j['publicacao_id'] as num).toInt(),
      anotacaoId: (j['anotacao_id'] as num?)?.toInt(),
      texto: j['texto'] as String? ?? '',
      titulo: j['titulo'] as String? ?? '',
    );
  }
}

/// Página de notificações, com o total de não lidas.
class PaginaNotificacoes {
  const PaginaNotificacoes({
    required this.itens,
    this.naoLidas = 0,
    this.temMais = false,
  });

  final List<Notificacao> itens;
  final int naoLidas;
  final bool temMais;

  factory PaginaNotificacoes.fromJson(Map<String, dynamic> j) =>
      PaginaNotificacoes(
        itens: [
          for (final n in (j['itens'] as List? ?? const []))
            Notificacao.fromJson(n as Map<String, dynamic>),
        ],
        naoLidas: (j['nao_lidas'] as num?)?.toInt() ?? 0,
        temMais: j['tem_mais'] as bool? ?? false,
      );
}
