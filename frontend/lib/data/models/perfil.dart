import '../../core/constantes.dart';
import '../../core/estagiarios.dart';
import '../../core/formatos.dart';

/// "123456/SP", "123.456-SP", "SP 123456", "OAB/SP 123456" → ("123456", "SP").
/// Só número → ("123456", ""). Formato inválido → ("", "").
(String, String) separarOab(String texto) {
  var t = texto.trim().toUpperCase();
  if (t.isEmpty) return ('', '');
  t = t.replaceFirst(RegExp(r'^OAB\s*[/\-:]?\s*'), '').replaceAll('.', '');
  final m =
      RegExp(r'^(\d+)\s*[/\-\s]?\s*([A-Z]{2})?$').firstMatch(t) ??
      RegExp(r'^([A-Z]{2})\s*[/\-\s]?\s*(\d+)$').firstMatch(t);
  if (m == null) return ('', '');
  final ufPrimeiro = RegExp(r'^[A-Z]').hasMatch(t);
  final numero = ufPrimeiro ? m.group(2)! : m.group(1)!;
  final uf = (ufPrimeiro ? m.group(1) : m.group(2)) ?? '';
  if (uf.isNotEmpty && !Constantes.ufs.contains(uf)) return (numero, '');
  return (numero, uf);
}

/// Nome e UF achados no Diário pelo número da OAB.
typedef OabEncontrada = ({String nome, String uf});

/// Como o estagiário chama o advogado.
enum Tratamento {
  doutor,
  doutora;

  static Tratamento daApi(String? v) =>
      v == 'doutora' ? Tratamento.doutora : Tratamento.doutor;
}

class Perfil {
  const Perfil({
    required this.id,
    required this.nome,
    this.oabNumero = '',
    this.oabUf = '',
    this.email = '',
    this.receberEmail = false,
    this.estagiario = Estagiario.padrao,
    this.resumoHora = horaPadrao,
    this.criadoEm,
    this.ultimaSincronizacao,
    this.total = 0,
    this.naoLidas = 0,
    this.salvas = 0,
    this.tratamento = Tratamento.doutor,
    this.usuarioId,
    this.meu,
    this.foto,
  });

  /// Foto do advogado: "data:image/...;base64,..." (enviada) ou "https://..."
  /// (a da conta Google). Nula: aparece a balança.
  final String? foto;

  /// Conta que monitora este advogado (número de "u_12"); null em servidor
  /// antigo, sem login ou em perfil antigo sem dono.
  final int? usuarioId;

  /// Na lista de perfis com login: o advogado é desta conta (true) ou de um
  /// colega do escritório (false). Null em servidor antigo.
  final bool? meu;

  final int id;
  final String nome;
  final String oabNumero;
  final String oabUf;
  final String email;
  final bool receberEmail;

  /// Estagiário que o usuário escolheu (desenho e cor; o nome é fixo).
  final Estagiario estagiario;

  /// Hora do e-mail diário, "HH:MM" (horário de Brasília).
  final String resumoHora;
  static const horaPadrao = '07:00';
  final DateTime? criadoEm;
  final DateTime? ultimaSincronizacao;

  /// Todas as publicações guardadas no perfil (achadas pelo estagiário).
  final int total;
  final int naoLidas;

  /// Quantas a pessoa marcou como salvas (aba Salvas).
  final int salvas;

  /// "doutor" ou "doutora" (saudação e falas do estagiário).
  final Tratamento tratamento;

  /// "123456/SP" ou "" se não tiver OAB.
  String get oab => oabNumero.isEmpty ? '' : '$oabNumero/$oabUf';

  String get primeiroNome => nome.trim().split(RegExp(r'\s+')).first;

  factory Perfil.fromJson(Map<String, dynamic> j) => Perfil(
    id: j['id'] as int,
    nome: j['nome'] as String? ?? '',
    oabNumero: j['oab_numero'] as String? ?? '',
    oabUf: j['oab_uf'] as String? ?? '',
    email: j['email'] as String? ?? '',
    receberEmail: j['receber_email'] as bool? ?? false,
    estagiario: Estagiario.daApi(
      icone: j['estagiario_icone'] as String?,
      cor: j['estagiario_cor'] as String?,
    ),
    resumoHora: j['resumo_hora'] as String? ?? horaPadrao,
    criadoEm: lerDataHora(j['criado_em']),
    ultimaSincronizacao: lerDataHora(j['ultima_sincronizacao']),
    total: j['total'] as int? ?? 0,
    naoLidas: j['nao_lidas'] as int? ?? 0,
    salvas: j['salvas'] as int? ?? 0,
    tratamento: Tratamento.daApi(j['tratamento'] as String?),
    usuarioId: (j['usuario_id'] as num?)?.toInt(),
    meu: j['meu'] as bool?,
    foto: j['foto'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nome': nome,
    'oab_numero': oabNumero,
    'oab_uf': oabUf,
    'email': email,
    'receber_email': receberEmail,
    'estagiario_nome': estagiario.nome,
    'estagiario_icone': estagiario.icone.id,
    'estagiario_cor': estagiario.corPrincipal.id,
    'resumo_hora': resumoHora,
    'criado_em': criadoEm?.toIso8601String(),
    'ultima_sincronizacao': ultimaSincronizacao?.toIso8601String(),
    'total': total,
    'nao_lidas': naoLidas,
    'salvas': salvas,
    'tratamento': tratamento.name,
    'usuario_id': usuarioId,
    'meu': meu,
    'foto': foto,
  };

  Perfil copyWith({
    String? nome,
    String? oabNumero,
    String? oabUf,
    String? email,
    bool? receberEmail,
    Estagiario? estagiario,
    String? resumoHora,
    DateTime? ultimaSincronizacao,
    int? total,
    int? naoLidas,
    int? salvas,
    Tratamento? tratamento,
    String? Function()? foto,
  }) => Perfil(
    id: id,
    nome: nome ?? this.nome,
    oabNumero: oabNumero ?? this.oabNumero,
    oabUf: oabUf ?? this.oabUf,
    email: email ?? this.email,
    receberEmail: receberEmail ?? this.receberEmail,
    estagiario: estagiario ?? this.estagiario,
    resumoHora: resumoHora ?? this.resumoHora,
    criadoEm: criadoEm,
    ultimaSincronizacao: ultimaSincronizacao ?? this.ultimaSincronizacao,
    total: total ?? this.total,
    naoLidas: naoLidas ?? this.naoLidas,
    salvas: salvas ?? this.salvas,
    tratamento: tratamento ?? this.tratamento,
    usuarioId: usuarioId,
    meu: meu,
    foto: foto != null ? foto() : this.foto,
  );
}

/// Corpo de POST/PUT `/api/perfis`.
class PerfilEntrada {
  const PerfilEntrada({
    required this.nome,
    this.oabNumero = '',
    this.oabUf = '',
    this.email = '',
    this.receberEmail = true,
    this.estagiario = Estagiario.padrao,
    this.resumoHora = Perfil.horaPadrao,
    this.tratamento,
  });

  final String nome;
  final String oabNumero;
  final String oabUf;
  final String email;
  final bool receberEmail;
  final Estagiario estagiario;
  final String resumoHora;

  /// Ausente = o servidor mantém o atual (padrão "doutor").
  final Tratamento? tratamento;

  Map<String, dynamic> toJson() => {
    'nome': nome,
    'oab_numero': oabNumero,
    'oab_uf': oabUf,
    'email': email,
    'receber_email': receberEmail,
    'estagiario_nome': estagiario.nome,
    'estagiario_icone': estagiario.icone.id,
    'estagiario_cor': estagiario.corPrincipal.id,
    'resumo_hora': resumoHora,
    if (tratamento != null) 'tratamento': tratamento!.name,
  };

  /// Mesmas regras do servidor (docs/API.md). Devolve a mensagem do 1º erro.
  String? validar() {
    final letras = nome.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
    if (letras.length < 3) return 'Informe o nome (pelo menos 3 letras).';
    if (oabNumero.isNotEmpty && !RegExp(r'^\d+$').hasMatch(oabNumero)) {
      return 'O número da OAB deve ter só números.';
    }
    if (oabNumero.isNotEmpty && !RegExp(r'^[A-Z]{2}$').hasMatch(oabUf)) {
      return 'Escolha a UF da OAB.';
    }
    if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(resumoHora)) {
      return 'Horário do e-mail inválido.';
    }
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'E-mail inválido.';
    }
    return null;
  }
}
