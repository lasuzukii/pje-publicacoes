import '../../core/api_client.dart';
import '../models/filtros.dart';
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
      _mapa(await _api.get('/saude',
          parametros: {if (verificarPje) 'verificar_pje': 1})));

  @override
  Future<List<Perfil>> listarPerfis() async => [
        for (final p in (await _api.get('/perfis') as List))
          Perfil.fromJson(_mapa(p))
      ];

  @override
  Future<Perfil> obterPerfil(int id) async =>
      Perfil.fromJson(_mapa(await _api.get('/perfis/$id')));

  @override
  Future<Perfil> criarPerfil(PerfilEntrada entrada,
          {bool sincronizar = true}) async =>
      Perfil.fromJson(_mapa(await _api.post('/perfis',
          parametros: {'sincronizar': sincronizar},
          corpo: entrada.toJson(),
          tempoLimite: _tempoLongo)));

  @override
  Future<Perfil> atualizarPerfil(int id, PerfilEntrada entrada) async =>
      Perfil.fromJson(
          _mapa(await _api.put('/perfis/$id', corpo: entrada.toJson())));

  @override
  Future<void> excluirPerfil(int id) => _api.delete('/perfis/$id');

  @override
  Future<Sincronizacao> sincronizar(int perfilId, {int dias = 30}) async =>
      Sincronizacao.fromJson(_mapa(await _api.post(
          '/perfis/$perfilId/sincronizar',
          parametros: {'dias': dias},
          tempoLimite: _tempoLongo)));

  @override
  Future<Pagina> listarPublicacoes(int perfilId, FiltroPublicacoes filtro,
          {int pagina = 1, int itensPorPagina = 20}) async =>
      Pagina.fromJson(_mapa(await _api.get('/perfis/$perfilId/publicacoes',
          parametros: {
            ...filtro.paraParametros(),
            'pagina': pagina,
            'itens_por_pagina': itensPorPagina,
          })));

  @override
  Future<Publicacao> obterPublicacao(int perfilId, int publicacaoId) async =>
      Publicacao.fromJson(_mapa(
          await _api.get('/perfis/$perfilId/publicacoes/$publicacaoId')));

  @override
  Future<Publicacao> atualizarPublicacao(int perfilId, int publicacaoId,
          {bool? lida, bool? favorita, String? nota}) async =>
      Publicacao.fromJson(_mapa(await _api.patch(
          '/perfis/$perfilId/publicacoes/$publicacaoId',
          corpo: {
            'lida': ?lida,
            'favorita': ?favorita,
            'nota': ?nota,
          })));

  @override
  Future<Publicacao> salvarPublicacao(int perfilId, int publicacaoId) async =>
      Publicacao.fromJson(_mapa(await _api
          .post('/perfis/$perfilId/publicacoes/$publicacaoId/salvar')));

  @override
  Future<int> marcarTodasLidas(int perfilId, {DateTime? data}) async {
    final r = _mapa(await _api.post(
        '/perfis/$perfilId/publicacoes/marcar-todas-lidas',
        parametros: {'data': data}));
    return r['atualizadas'] as int? ?? 0;
  }

  @override
  Future<Resumo> resumo(int perfilId, {DateTime? data}) async =>
      Resumo.fromJson(_mapa(await _api
          .get('/perfis/$perfilId/resumo', parametros: {'data': data})));

  @override
  Future<Resumo> enviarResumo(int perfilId, {DateTime? data}) async =>
      Resumo.fromJson(_mapa(await _api.post('/perfis/$perfilId/resumo/enviar',
          parametros: {'data': data}, tempoLimite: _tempoLongo)));

  @override
  Future<Pagina> buscarNoPje(FiltroBusca filtro,
          {int? perfilId, int pagina = 1}) async =>
      Pagina.fromJson(_mapa(await _api.get('/busca',
          parametros: {
            ...filtro.paraParametros(),
            'perfil_id': perfilId,
            'pagina': pagina,
          },
          tempoLimite: _tempoLongo)));
}
