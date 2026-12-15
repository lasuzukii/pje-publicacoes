import '../../core/login.dart';
import '../../core/formatos.dart';
import 'publicacao.dart';

/// Lista paginada de publicações.
class Pagina {
  const Pagina({
    required this.itens,
    this.pagina = 1,
    this.itensPorPagina = 20,
    this.total = 0,
    this.temMais = false,
  });

  final List<Publicacao> itens;
  final int pagina;
  final int itensPorPagina;
  final int total;
  final bool temMais;

  factory Pagina.fromJson(Map<String, dynamic> j) => Pagina(
        itens: [
          for (final i in (j['itens'] as List? ?? const []))
            Publicacao.fromJson(i as Map<String, dynamic>)
        ],
        pagina: j['pagina'] as int? ?? 1,
        itensPorPagina: j['itens_por_pagina'] as int? ?? 20,
        total: j['total'] as int? ?? 0,
        temMais: j['tem_mais'] as bool? ?? false,
      );
}

class Resumo {
  const Resumo({
    required this.perfilId,
    required this.data,
    this.total = 0,
    this.novas = 0,
    this.geradoEm,
    this.enviadoEmailEm,
    this.atualizadoEm,
    this.ultimoAviso,
    this.publicacoes = const [],
  });

  final int perfilId;
  final DateTime data;
  final int total;
  final int novas;
  final DateTime? geradoEm;
  final DateTime? enviadoEmailEm;

  /// Últimas 24h: quando o Diário foi lido pela última vez para este
  /// advogado (com "Todos", a leitura mais antiga entre eles).
  final DateTime? atualizadoEm;

  /// Últimas 24h: quando saiu o último aviso diário (o botão de atualizar
  /// lê tudo o que saiu desde ele).
  final DateTime? ultimoAviso;
  final List<Publicacao> publicacoes;

  Map<String, dynamic> toJson() => {
        'perfil_id': perfilId,
        'data': dataApi(data),
        'total': total,
        'novas': novas,
        'gerado_em': geradoEm?.toIso8601String(),
        'enviado_email_em': enviadoEmailEm?.toIso8601String(),
        'atualizado_em': atualizadoEm?.toIso8601String(),
        'ultimo_aviso': ultimoAviso?.toIso8601String(),
        'publicacoes': [for (final p in publicacoes) p.toJson()],
      };

  Resumo copyWith({List<Publicacao>? publicacoes}) {
    final pubs = publicacoes ?? this.publicacoes;
    return Resumo(
      perfilId: perfilId,
      data: data,
      total: pubs.length,
      novas: pubs.where((p) => !p.lida).length,
      geradoEm: geradoEm,
      enviadoEmailEm: enviadoEmailEm,
      atualizadoEm: atualizadoEm,
      ultimoAviso: ultimoAviso,
      publicacoes: pubs,
    );
  }

  factory Resumo.fromJson(Map<String, dynamic> j) => Resumo(
        perfilId: j['perfil_id'] as int,
        data: lerDataApi(j['data'] as String),
        total: j['total'] as int? ?? 0,
        novas: j['novas'] as int? ?? 0,
        geradoEm: lerDataHora(j['gerado_em']),
        enviadoEmailEm: lerDataHora(j['enviado_email_em']),
        atualizadoEm: lerDataHora(j['atualizado_em']),
        ultimoAviso: lerDataHora(j['ultimo_aviso']),
        publicacoes: [
          for (final p in (j['publicacoes'] as List? ?? const []))
            Publicacao.fromJson(p as Map<String, dynamic>)
        ],
      );
}

class Sincronizacao {
  const Sincronizacao(
      {this.encontradas = 0,
      this.novas = 0,
      this.inicio,
      this.fim,
      this.atualizadoEm});
  final int encontradas;
  final int novas;
  final DateTime? inicio;
  final DateTime? fim;

  /// Com `desdeAviso`: a hora desta leitura do Diário.
  final DateTime? atualizadoEm;

  factory Sincronizacao.fromJson(Map<String, dynamic> j) => Sincronizacao(
        encontradas: j['encontradas'] as int? ?? 0,
        novas: j['novas'] as int? ?? 0,
        inicio: j['inicio'] is String ? lerDataApi(j['inicio'] as String) : null,
        fim: j['fim'] is String ? lerDataApi(j['fim'] as String) : null,
        atualizadoEm: lerDataHora(j['atualizado_em']),
      );

  String get descricao => novas == 0
      ? 'Nenhuma publicação nova.'
      : novas == 1
          ? '1 publicação nova encontrada.'
          : '$novas publicações novas encontradas.';
}

class Saude {
  const Saude({
    this.status = 'ok',
    this.versao = '',
    this.horaServidor,
    this.fuso = '',
    this.resumoHora = '07:00',
    this.emailAtivo = false,
    this.pjeAlcancavel,
    this.pjeMensagem,
    this.login,
  });

  /// Tela de entrada do Cognito; null = servidor só com chave de acesso.
  final ConfigLogin? login;

  final String status;
  final String versao;
  final DateTime? horaServidor;
  final String fuso;
  final String resumoHora;
  final bool emailAtivo;
  final bool? pjeAlcancavel;
  final String? pjeMensagem;

  factory Saude.fromJson(Map<String, dynamic> j) {
    final pje = j['pje'];
    return Saude(
      status: j['status'] as String? ?? '',
      versao: j['versao'] as String? ?? '',
      horaServidor: lerDataHora(j['hora_servidor']),
      fuso: j['fuso'] as String? ?? '',
      resumoHora: j['resumo_hora'] as String? ?? '07:00',
      emailAtivo: j['email_ativo'] as bool? ?? false,
      pjeAlcancavel: pje is Map ? pje['alcancavel'] as bool? : null,
      pjeMensagem: pje is Map ? pje['mensagem'] as String? : null,
      login: ConfigLogin.fromJson(j['login']),
    );
  }
}
