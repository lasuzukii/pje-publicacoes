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

class Escritorio {
  const Escritorio({
    required this.id,
    required this.nome,
    this.tipo = 'individual',
    this.membros = const [],
  });

  final int id;
  final String nome;

  /// "individual" ou "escritorio".
  final String tipo;
  final List<Membro> membros;

  bool get individual => tipo == 'individual';

  Map<String, Object?> toJson() => {
    'id': id,
    'nome': nome,
    'tipo': tipo,
    'membros': [for (final m in membros) m.toJson()],
  };

  factory Escritorio.fromJson(Map<String, dynamic> j) => Escritorio(
    id: (j['id'] as num).toInt(),
    nome: j['nome'] as String? ?? '',
    tipo: j['tipo'] as String? ?? 'individual',
    membros: [
      for (final m in (j['membros'] as List? ?? const []))
        Membro.fromJson(m as Map<String, dynamic>),
    ],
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

/// A conta de quem está usando o app: a pessoa, o escritório dela e os
/// convites que ela recebeu.
class Conta {
  const Conta({
    required this.eu,
    required this.escritorio,
    this.convitesRecebidos = const [],
  });

  final Membro eu;
  final Escritorio escritorio;
  final List<Convite> convitesRecebidos;

  String get id => eu.id;
  String get nome => eu.nome;
  int? get perfilId => eu.perfilId;
  bool get dono => eu.dono;

  /// Guardada no aparelho para abrir sem internet.
  Map<String, Object?> toJson() => {
    ...eu.toJson(),
    'escritorio': escritorio.toJson(),
  };

  factory Conta.fromJson(Map<String, dynamic> j) => Conta(
    eu: Membro.fromJson(j),
    escritorio: Escritorio.fromJson(j['escritorio'] as Map<String, dynamic>),
    convitesRecebidos: [
      for (final c in (j['convites_recebidos'] as List? ?? const []))
        Convite.fromJson(c as Map<String, dynamic>),
    ],
  );
}
