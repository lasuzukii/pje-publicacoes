import 'dart:typed_data';

import '../../core/api_client.dart';
import '../../core/formatos.dart';
import '../../core/texto.dart';
import '../models/filtros.dart';
import '../models/acompanhamento.dart';
import '../models/processo_datajud.dart';
import '../models/pasta.dart';
import '../models/perfil.dart';
import '../models/publicacao.dart';
import '../models/respostas.dart';
import 'pje_repository.dart';

/// Implementação real: segue o contrato de docs/API.md.
class HttpPjeRepository implements PjeRepository {
  HttpPjeRepository(this._api);

  final ApiClient _api;

  /// Sincronizar e criar perfil consultam o PJe e podem demorar.
  static const _tempoLongo = Duration(minutes: 3);

  Map<String, dynamic> _mapa(dynamic j) => j as Map<String, dynamic>;

  @override
  Future<Saude> saude({bool verificarPje = false}) async => Saude.fromJson(
    _mapa(
      await _api.get(
        '/saude',
        parametros: {if (verificarPje) 'verificar_pje': 1},
      ),
    ),
  );

  @override
  Future<List<Perfil>> listarPerfis() async => [
    for (final p in (await _api.get('/perfis') as List))
      Perfil.fromJson(_mapa(p)),
  ];

  @override
  Future<Perfil> obterPerfil(int id) async =>
      Perfil.fromJson(_mapa(await _api.get('/perfis/$id')));

  @override
  Future<Perfil> criarPerfil(
    PerfilEntrada entrada, {
    bool sincronizar = true,
  }) async => Perfil.fromJson(
    _mapa(
      await _api.post(
        '/perfis',
        parametros: {'sincronizar': sincronizar},
        corpo: entrada.toJson(),
        tempoLimite: _tempoLongo,
      ),
    ),
  );

  @override
  Future<Perfil> atualizarPerfil(int id, PerfilEntrada entrada) async =>
      Perfil.fromJson(
        _mapa(await _api.put('/perfis/$id', corpo: entrada.toJson())),
      );

  @override
  Future<void> excluirPerfil(int id) => _api.delete('/perfis/$id');

  @override
  Future<Sincronizacao> sincronizar(
    int perfilId, {
    int dias = 30,
    bool desdeAviso = false,
  }) async => Sincronizacao.fromJson(
    _mapa(
      await _api.post(
        '/perfis/$perfilId/sincronizar',
        parametros: {'dias': dias, if (desdeAviso) 'desde_aviso': true},
        tempoLimite: _tempoLongo,
      ),
    ),
  );

  @override
  Future<Pagina> listarPublicacoes(
    int perfilId,
    FiltroPublicacoes filtro, {
    int pagina = 1,
    int itensPorPagina = 20,
  }) async => Pagina.fromJson(
    _mapa(
      await _api.get(
        '/perfis/$perfilId/publicacoes',
        parametros: {
          ...filtro.paraParametros(),
          'pagina': pagina,
          'itens_por_pagina': itensPorPagina,
        },
      ),
    ),
  );

  @override
  Future<Publicacao> obterPublicacao(int perfilId, int publicacaoId) async =>
      Publicacao.fromJson(
        _mapa(await _api.get('/perfis/$perfilId/publicacoes/$publicacaoId')),
      );

  @override
  Future<Publicacao> atualizarPublicacao(
    int perfilId,
    int publicacaoId, {
    bool? lida,
    bool? favorita,
    String? nota,
  }) async => Publicacao.fromJson(
    _mapa(
      await _api.patch(
        '/perfis/$perfilId/publicacoes/$publicacaoId',
        corpo: {'lida': ?lida, 'favorita': ?favorita, 'nota': ?nota},
      ),
    ),
  );

  @override
  Future<Publicacao> salvarPublicacao(int perfilId, int publicacaoId) async =>
      Publicacao.fromJson(
        _mapa(
          await _api.post('/perfis/$perfilId/publicacoes/$publicacaoId/salvar'),
        ),
      );

  @override
  Future<OabEncontrada?> nomePelaOab(String numero, String uf) async {
    final r = _mapa(
      await _api.get(
        '/advogados/nome',
        parametros: {'oab': numero, if (uf.isNotEmpty) 'uf': uf},
      ),
    );
    final nome = r['nome'] as String?;
    if (nome == null || nome.isEmpty) return null;
    return (nome: nome, uf: (r['uf'] as String?) ?? uf);
  }

  @override
  Future<Perfil> mudarFotoDoPerfil(int id, String? foto) async =>
      Perfil.fromJson(
        _mapa(await _api.put('/perfis/$id/foto', corpo: {'foto': foto})),
      );

  @override
  Future<Publicacao> editarDataDoPrazo(
    int perfilId,
    int publicacaoId,
    DateTime? data,
  ) async => Publicacao.fromJson(
    _mapa(
      await _api.patch(
        '/perfis/$perfilId/publicacoes/$publicacaoId',
        corpo: {'prazo_data': data == null ? null : dataApi(data)},
      ),
    ),
  );

  @override
  Future<Publicacao> confirmarPrazo(
    int perfilId,
    int publicacaoId,
    bool confirmado,
  ) async => Publicacao.fromJson(
    _mapa(
      await _api.patch(
        '/perfis/$perfilId/publicacoes/$publicacaoId',
        corpo: {'prazo_confirmado': confirmado},
      ),
    ),
  );

  @override
  Future<int> marcarTodasLidas(int perfilId, {DateTime? data}) async {
    final r = _mapa(
      await _api.post(
        '/perfis/$perfilId/publicacoes/marcar-todas-lidas',
        parametros: {'data': data},
      ),
    );
    return r['atualizadas'] as int? ?? 0;
  }

  @override
  Future<Publicacao> definirPastas(
    int perfilId,
    int publicacaoId,
    List<int> pastas,
  ) async => Publicacao.fromJson(
    _mapa(
      await _api.put(
        '/perfis/$perfilId/publicacoes/$publicacaoId/pastas',
        corpo: {'pastas': pastas},
      ),
    ),
  );

  @override
  Future<List<Pasta>> listarPastas(int perfilId) async => [
    for (final p in (await _api.get('/perfis/$perfilId/pastas') as List))
      Pasta.fromJson(_mapa(p)),
  ];

  @override
  Future<Pasta> criarPasta(
    int perfilId,
    String nome, {
    String cor = '',
  }) async => Pasta.fromJson(
    _mapa(
      await _api.post(
        '/perfis/$perfilId/pastas',
        corpo: {'nome': nome, 'cor': cor},
      ),
    ),
  );

  @override
  Future<Pasta> atualizarPasta(
    int perfilId,
    int pastaId, {
    required String nome,
    String cor = '',
  }) async => Pasta.fromJson(
    _mapa(
      await _api.put(
        '/perfis/$perfilId/pastas/$pastaId',
        corpo: {'nome': nome, 'cor': cor},
      ),
    ),
  );

  @override
  Future<void> excluirPasta(int perfilId, int pastaId) =>
      _api.delete('/perfis/$perfilId/pastas/$pastaId');

  @override
  Future<List<ProcessoAcompanhado>> listarProcessos(int perfilId) async => [
    for (final p in (await _api.get('/perfis/$perfilId/processos') as List))
      ProcessoAcompanhado.fromJson(_mapa(p)),
  ];

  @override
  Future<ProcessoAcompanhado> acompanharProcesso(
    int perfilId,
    String numero,
  ) async => ProcessoAcompanhado.fromJson(
    _mapa(
      await _api.post(
        '/perfis/$perfilId/processos',
        corpo: {'numero_processo': somenteDigitos(numero)},
        tempoLimite: const Duration(minutes: 2),
      ),
    ),
  );

  @override
  Future<SituacaoProcesso> situacaoDoProcesso(
    int perfilId,
    String numero,
  ) async => SituacaoProcesso.fromJson(
    _mapa(
      await _api.get(
        '/perfis/$perfilId/processos/${somenteDigitos(numero)}/situacao',
      ),
    ),
  );

  @override
  Future<ProcessoDatajud> processoNoDatajud(
    String numero, {
    bool atualizar = false,
  }) async => ProcessoDatajud.fromJson(
    _mapa(
      await _api.get(
        '/processos/${somenteDigitos(numero)}/datajud',
        parametros: {if (atualizar) 'atualizar': true},
        // O servidor espera até 8 s pelo DataJud e responde "buscando".
        tempoLimite: const Duration(seconds: 30),
      ),
    ),
  );

  @override
  Future<SituacaoProcesso> definirSituacao(
    int perfilId,
    SituacaoProcesso situacao,
  ) async => SituacaoProcesso.fromJson(
    _mapa(
      await _api.put(
        '/perfis/$perfilId/processos/${situacao.numeroProcesso}/situacao',
        corpo: situacao.paraEnviar(),
      ),
    ),
  );

  @override
  Future<void> deixarDeAcompanharProcesso(int perfilId, String numero) =>
      _api.delete('/perfis/$perfilId/processos/${somenteDigitos(numero)}');

  @override
  Future<List<ClienteAcompanhado>> listarClientes(int perfilId) async => [
    for (final c in (await _api.get('/perfis/$perfilId/clientes') as List))
      ClienteAcompanhado.fromJson(_mapa(c)),
  ];

  @override
  Future<ClienteAcompanhado> acompanharCliente(
    int perfilId,
    String nome,
  ) async => ClienteAcompanhado.fromJson(
    _mapa(
      await _api.post(
        '/perfis/$perfilId/clientes',
        corpo: {'nome': nome},
        tempoLimite: const Duration(minutes: 2),
      ),
    ),
  );

  @override
  Future<void> deixarDeAcompanharCliente(int perfilId, int clienteId) =>
      _api.delete('/perfis/$perfilId/clientes/$clienteId');

  @override
  Future<void> enviarEmailTeste(String para) => _api.post(
    '/email/teste',
    parametros: {'para': para},
    tempoLimite: _tempoLongo,
  );

  @override
  Future<Resumo> resumo(
    int perfilId, {
    DateTime? data,
    bool todosMeus = false,
  }) async =>
      // sem data: as últimas 24 horas, calculadas na hora (docs/API.md)
      Resumo.fromJson(
        _mapa(
          await _api.get(
            '/perfis/$perfilId/resumo',
            parametros: {
              'data': data,
              if (data == null) 'ultimas_24h': true,
              if (data == null && todosMeus) 'todos_meus': true,
            },
          ),
        ),
      );

  @override
  Future<Resumo> enviarResumo(
    int perfilId, {
    DateTime? data,
    bool todosMeus = false,
  }) async => Resumo.fromJson(
    _mapa(
      await _api.post(
        '/perfis/$perfilId/resumo/enviar',
        parametros: {
          'data': data,
          if (data == null) 'desde_aviso': true,
          if (data == null && todosMeus) 'todos_meus': true,
        },
        tempoLimite: _tempoLongo,
      ),
    ),
  );

  @override
  Future<Pagina> buscarNoPje(
    FiltroBusca filtro, {
    int? perfilId,
    int pagina = 1,
  }) async => Pagina.fromJson(
    _mapa(
      await _api.get(
        '/busca',
        parametros: {
          ...filtro.paraParametros(),
          'perfil_id': perfilId,
          'pagina': pagina,
        },
        tempoLimite: _tempoLongo,
      ),
    ),
  );

  String _pub(int perfilId, int publicacaoId) =>
      '/perfis/$perfilId/publicacoes/$publicacaoId';

  @override
  Future<void> encaminharPorEmail(
    int perfilId,
    int publicacaoId, {
    required String para,
    String mensagem = '',
    bool incluirAnexos = true,
  }) => _api.post(
    '${_pub(perfilId, publicacaoId)}/encaminhar',
    corpo: {
      'para': para,
      'mensagem': mensagem,
      'incluir_nota': true,
      'incluir_anexos': incluirAnexos,
    },
    tempoLimite: _tempoLongo,
  );

  @override
  Future<Anexo> anexar(
    int perfilId,
    int publicacaoId, {
    required String nome,
    required List<int> bytes,
    required String tipo,
    int? anotacaoId,
  }) async => Anexo.fromJson(
    _mapa(
      await _api.enviarArquivo(
        '${_pub(perfilId, publicacaoId)}/anexos',
        campo: 'arquivo',
        nome: nome,
        bytes: bytes,
        tipo: tipo,
        campos: {if (anotacaoId != null) 'anotacao_id': '$anotacaoId'},
      ),
    ),
  );

  @override
  Future<Anotacao> criarAnotacao(
    int perfilId,
    int publicacaoId,
    String texto, {
    List<String> mencoes = const [],
  }) async => Anotacao.fromJson(
    _mapa(
      await _api.post(
        '${_pub(perfilId, publicacaoId)}/anotacoes',
        corpo: {'texto': texto, if (mencoes.isNotEmpty) 'mencoes': mencoes},
      ),
    ),
  );

  @override
  Future<Anotacao> editarAnotacao(
    int perfilId,
    int publicacaoId,
    int anotacaoId,
    String texto, {
    List<String> mencoes = const [],
  }) async => Anotacao.fromJson(
    _mapa(
      await _api.patch(
        '${_pub(perfilId, publicacaoId)}/anotacoes/$anotacaoId',
        corpo: {'texto': texto, if (mencoes.isNotEmpty) 'mencoes': mencoes},
      ),
    ),
  );

  @override
  Future<void> excluirAnotacao(
    int perfilId,
    int publicacaoId,
    int anotacaoId,
  ) => _api.delete('${_pub(perfilId, publicacaoId)}/anotacoes/$anotacaoId');

  @override
  Future<Uint8List> baixarAnexo(int perfilId, int publicacaoId, int anexoId) =>
      _api.baixar('${_pub(perfilId, publicacaoId)}/anexos/$anexoId');

  @override
  Future<void> excluirAnexo(int perfilId, int publicacaoId, int anexoId) =>
      _api.delete('${_pub(perfilId, publicacaoId)}/anexos/$anexoId');

  @override
  Future<Uint8List> baixarOriginal(int perfilId, int publicacaoId) =>
      _api.baixar('${_pub(perfilId, publicacaoId)}/original');
}
