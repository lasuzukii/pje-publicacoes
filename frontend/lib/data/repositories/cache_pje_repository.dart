import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/armazenamento_local.dart';
import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../core/texto.dart';
import '../filtro_local.dart';
import '../models/filtros.dart';
import '../models/acompanhamento.dart';
import '../models/processo_datajud.dart';
import '../models/pasta.dart';
import '../models/perfil.dart';
import '../models/publicacao.dart';
import '../models/respostas.dart';
import 'alteracao_pendente.dart';
import 'pje_repository.dart';

/// Estado da conexão, para as telas mostrarem o aviso de offline.
abstract interface class EstadoConexao implements Listenable {
  /// A última tentativa de falar com o servidor falhou por falta de rede.
  bool get offline;

  /// Quando os dados guardados no aparelho foram atualizados pela última vez.
  DateTime? get salvoEm;

  /// Alterações feitas sem internet esperando para ir ao servidor.
  int get pendentes;

  /// Alterações da fila que o servidor recusou (contagem desde que o app
  /// abriu). O app avisa a pessoa quando muda.
  int get recusadas;

  /// Testa a conexão; se voltou, envia as alterações pendentes.
  Future<bool> tentarReconectar();
}

const _naoGuardada = ApiException(
  CodigosErro.semInternet,
  'Sem conexão, e esta publicação não está guardada no aparelho.',
);

/// Envolve o repositório do servidor e guarda no aparelho o que vem dele
/// (perfis, resumos e publicações). Sem conexão, responde com os dados
/// guardados, faz a busca localmente e põe lida/favorita/nota numa fila que
/// é enviada quando a conexão voltar. O que só existe no servidor (busca ao
/// vivo, sincronizar, salvar, perfis) dá erro claro offline.
///
/// No aparelho ficam só as publicações dos últimos [diasGuardados] dias e as
/// favoritas de qualquer data (docs/ARQUITETURA.md, 6.2).
class CachePjeRepository extends ChangeNotifier
    implements PjeRepository, EstadoConexao {
  CachePjeRepository(
    this._remoto,
    this._local, {
    String espaco = '',
    DateTime Function()? agora,
  }) : _prefixo = espaco.isEmpty ? '' : '$espaco|',
       _agora = agora ?? DateTime.now;

  final PjeRepository _remoto;
  final ArmazenamentoLocal _local;
  final String _prefixo;
  final DateTime Function() _agora;

  static const diasGuardados = 60; // igual à limpeza do servidor

  bool _offline = false;
  DateTime? _salvoEm;
  List<AlteracaoPendente> _pendentes = [];
  bool _carregado = false;
  bool _enviando = false;
  List<Perfil>? _perfis;
  final Map<int, Map<int, Publicacao>> _pubs = {};

  @override
  bool get offline => _offline;
  @override
  DateTime? get salvoEm => _salvoEm;
  @override
  int get pendentes => _pendentes.length;
  int _recusadas = 0;
  @override
  int get recusadas => _recusadas;

  // ------------------------------------------------------------ armazenamento

  String _k(String nome) => '$_prefixo$nome';

  Future<void> _garantirCarregado() async {
    if (_carregado) return;
    _carregado = true;
    final salvo = await _local.ler(_k('salvo_em'));
    _salvoEm = salvo == null ? null : DateTime.tryParse(salvo);
    final pend = await _local.ler(_k('pendentes'));
    if (pend != null) {
      _pendentes = [
        for (final j in jsonDecode(pend) as List)
          AlteracaoPendente.fromJson(j as Map<String, dynamic>),
      ];
    }
  }

  Future<Map<int, Publicacao>> _pubsDo(int perfilId) async {
    final mem = _pubs[perfilId];
    if (mem != null) return mem;
    final texto = await _local.ler(_k('pubs:$perfilId'));
    final mapa = <int, Publicacao>{};
    if (texto != null) {
      for (final j in jsonDecode(texto) as List) {
        final p = Publicacao.fromJson(j as Map<String, dynamic>);
        mapa[p.id] = p;
      }
    }
    return _pubs[perfilId] = mapa;
  }

  Future<void> _gravarPubs(int perfilId) async {
    final mapa = await _pubsDo(perfilId);
    final limite = soData(_agora())
        .subtract(const Duration(days: diasGuardados - 1));
    mapa.removeWhere(
      (_, p) => p.dataDisponibilizacao.isBefore(limite) && !p.favorita,
    );
    await _local.gravar(
      _k('pubs:$perfilId'),
      jsonEncode([for (final p in mapa.values) p.toJson()]),
    );
  }

  Future<void> _marcarSalvo() async {
    _salvoEm = _agora();
    await _local.gravar(_k('salvo_em'), _salvoEm!.toIso8601String());
  }

  Future<void> _guardarPubs(int perfilId, Iterable<Publicacao> pubs) async {
    final mapa = await _pubsDo(perfilId);
    var mudou = false;
    for (final p in pubs) {
      if (!p.salva) continue;
      mapa[p.id] = p;
      mudou = true;
    }
    if (mudou) await _gravarPubs(perfilId);
    await _marcarSalvo();
  }

  Future<List<Perfil>> _perfisGuardados() async {
    if (_perfis != null) return _perfis!;
    final texto = await _local.ler(_k('perfis'));
    if (texto == null) return const [];
    return _perfis = [
      for (final j in jsonDecode(texto) as List)
        Perfil.fromJson(j as Map<String, dynamic>),
    ];
  }

  Future<void> _guardarPerfis(List<Perfil> perfis) async {
    _perfis = perfis;
    await _local.gravar(
      _k('perfis'),
      jsonEncode([for (final p in perfis) p.toJson()]),
    );
  }

  Future<void> _guardarPerfil(Perfil p) async {
    final lista = [...await _perfisGuardados()];
    final i = lista.indexWhere((x) => x.id == p.id);
    if (i >= 0) {
      lista[i] = p;
    } else {
      lista.add(p);
    }
    await _guardarPerfis(lista);
  }

  /// Perfil com contadores refeitos a partir das publicações guardadas.
  Future<Perfil> _comContagemLocal(Perfil p) async {
    final pubs = await _pubsDo(p.id);
    if (pubs.isEmpty) return p;
    return p.copyWith(
      naoLidas: pubs.values.where((x) => !x.lida).length,
      total: p.total < pubs.length ? pubs.length : p.total,
      salvas: pubs.values.where((x) => x.favorita).length,
    );
  }

  Future<void> _gravarPendentes() => _local.gravar(
    _k('pendentes'),
    jsonEncode([for (final p in _pendentes) p.toJson()]),
  );

  Publicacao _comPendentes(int perfilId, Publicacao p) {
    var r = p;
    for (final x in _pendentes) {
      if (x.perfilId == perfilId && x.publicacaoId == p.id) r = x.aplicar(r);
    }
    return r;
  }

  // ------------------------------------------------------------ conexão

  void _mudarOffline(bool valor) {
    if (_offline == valor) return;
    _offline = valor;
    notifyListeners();
  }

  /// Executa no servidor. Falha de rede → marca offline e usa [local]
  /// (ou dá erro "precisa de internet" se não houver alternativa local).
  Future<T> _executar<T>(
    Future<T> Function() remoto, {
    Future<T> Function()? local,
    bool precisaInternet = false,
  }) async {
    await _garantirCarregado();
    try {
      final r = await remoto();
      _mudarOffline(false);
      if (_pendentes.isNotEmpty) unawaited(_enviarPendentes());
      return r;
    } on ApiException catch (e) {
      if (!e.faltaDeConexao) rethrow;
      _mudarOffline(true);
      if (local != null) return local();
      if (precisaInternet) {
        throw ApiException.precisaInternet;
      }
      rethrow;
    }
  }

  Future<void> _enviarPendentes() async {
    if (_enviando) return;
    _enviando = true;
    try {
      while (_pendentes.isNotEmpty) {
        final p = _pendentes.first;
        try {
          var r = p.pastas == null
              ? null
              : await _remoto.definirPastas(
                  p.perfilId,
                  p.publicacaoId,
                  p.pastas!,
                );
          if (p.lida != null || p.favorita != null || p.nota != null) {
            r = await _remoto.atualizarPublicacao(
              p.perfilId,
              p.publicacaoId,
              lida: p.lida,
              favorita: p.favorita,
              nota: p.nota,
            );
          }
          if (r != null) (await _pubsDo(p.perfilId))[r.id] = r;
        } on ApiException catch (e) {
          if (e.faltaDeConexao) {
            _mudarOffline(true);
            return;
          }
          // Servidor com problema: tenta de novo mais tarde.
          if ((e.status ?? 0) >= 500) return;
          // Recusada (publicação apagada, dado inválido): descarta e avisa.
          _recusadas++;
        }
        _pendentes.removeAt(0);
        await _gravarPendentes();
        await _gravarPubs(p.perfilId);
        notifyListeners();
      }
    } finally {
      _enviando = false;
    }
  }

  @override
  Future<bool> tentarReconectar() async {
    await _garantirCarregado();
    try {
      await _remoto.listarPerfis();
      _mudarOffline(false);
      await _enviarPendentes();
      return !_offline;
    } on ApiException catch (e) {
      if (e.faltaDeConexao) _mudarOffline(true);
      return false;
    }
  }

  /// Guarda no aparelho as publicações do perfil (até [maxPaginas] × 100),
  /// para a busca offline ter o histórico recente. Erros são ignorados.
  Future<void> preCarregar(int perfilId, {int maxPaginas = 10}) async {
    final limite = soData(_agora())
        .subtract(const Duration(days: diasGuardados - 1));
    try {
      for (var pagina = 1; pagina <= maxPaginas; pagina++) {
        final pag = await listarPublicacoes(
          perfilId,
          FiltroPublicacoes(inicio: limite),
          pagina: pagina,
          itensPorPagina: 100,
        );
        if (!pag.temMais || _offline) break;
      }
      // As salvas ficam todas, de qualquer data.
      for (var pagina = 1; pagina <= 50; pagina++) {
        final pag = await listarPublicacoes(
          perfilId,
          const FiltroPublicacoes(somenteFavoritas: true),
          pagina: pagina,
          itensPorPagina: 100,
        );
        if (!pag.temMais || _offline) break;
      }
      await listarPastas(perfilId);
    } catch (_) {}
  }

  // ------------------------------------------------------------ contrato

  @override
  Future<Saude> saude({bool verificarPje = false}) =>
      _executar(() => _remoto.saude(verificarPje: verificarPje));

  @override
  Future<List<Perfil>> listarPerfis() => _executar(
    () async {
      final lista = await _remoto.listarPerfis();
      await _guardarPerfis(lista);
      return lista;
    },
    local: () async {
      final lista = await _perfisGuardados();
      if (lista.isEmpty) {
        throw ApiException.servidorForaDoAr;
      }
      return [for (final p in lista) await _comContagemLocal(p)];
    },
  );

  @override
  Future<Perfil> obterPerfil(int id) => _executar(
    () async {
      final p = await _remoto.obterPerfil(id);
      await _guardarPerfil(p);
      return p;
    },
    local: () async {
      final p = (await _perfisGuardados()).where((x) => x.id == id).firstOrNull;
      if (p == null) {
        throw ApiException.precisaInternet;
      }
      return _comContagemLocal(p);
    },
  );

  @override
  Future<Perfil> criarPerfil(
    PerfilEntrada entrada, {
    bool sincronizar = true,
  }) => _executar(() async {
    final p = await _remoto.criarPerfil(entrada, sincronizar: sincronizar);
    await _guardarPerfil(p);
    return p;
  }, precisaInternet: true);

  @override
  Future<Perfil> atualizarPerfil(int id, PerfilEntrada entrada) =>
      _executar(() async {
        final p = await _remoto.atualizarPerfil(id, entrada);
        await _guardarPerfil(p);
        return p;
      }, precisaInternet: true);

  @override
  Future<void> excluirPerfil(int id) => _executar(() async {
    await _remoto.excluirPerfil(id);
    await _guardarPerfis([
      for (final p in await _perfisGuardados())
        if (p.id != id) p,
    ]);
    _pubs.remove(id);
    await _local.apagar(_k('pubs:$id'));
  }, precisaInternet: true);

  @override
  Future<Sincronizacao> sincronizar(
    int perfilId, {
    int dias = 30,
    bool desdeAviso = false,
  }) => _executar(
    () => _remoto.sincronizar(perfilId, dias: dias, desdeAviso: desdeAviso),
    precisaInternet: true,
  );

  @override
  Future<Pagina> listarPublicacoes(
    int perfilId,
    FiltroPublicacoes filtro, {
    int pagina = 1,
    int itensPorPagina = 20,
  }) => _executar(
    () async {
      final pag = await _remoto.listarPublicacoes(
        perfilId,
        filtro,
        pagina: pagina,
        itensPorPagina: itensPorPagina,
      );
      final itens = [for (final p in pag.itens) _comPendentes(perfilId, p)];
      // "Todos os advogados": cada item é de um advogado; guarda só os deste.
      // Processo/cliente acompanhado traz publicações de fora do perfil:
      // essas não entram na cópia do perfil.
      final amplo = filtro.processo.isNotEmpty || filtro.clienteId != null;
      await _guardarPubs(perfilId, [
        for (final p in itens)
          if ((p.perfilId == null || p.perfilId == perfilId) &&
              (!amplo || p.salva))
            p,
      ]);
      return Pagina(
        itens: itens,
        pagina: pag.pagina,
        itensPorPagina: pag.itensPorPagina,
        total: pag.total,
        temMais: pag.temMais,
      );
    },
    // sem internet a pesquisa do escritório mostra só o que está guardado
    // (as publicações do próprio perfil)
    local: () async => filtrarEPaginar(
      filtro.advogados.isNotEmpty && !filtro.advogados.contains(perfilId)
          ? const <Publicacao>[]
          : (await _pubsDo(perfilId)).values,
      filtro,
      pagina: pagina,
      itensPorPagina: itensPorPagina,
    ),
  );

  @override
  Future<Publicacao> obterPublicacao(int perfilId, int publicacaoId) =>
      _executar(
        () async {
          final p = _comPendentes(
            perfilId,
            await _remoto.obterPublicacao(perfilId, publicacaoId),
          );
          await _guardarPubs(perfilId, [p]);
          return p;
        },
        local: () async {
          final p = (await _pubsDo(perfilId))[publicacaoId];
          if (p == null) {
            throw _naoGuardada;
          }
          return p;
        },
      );

  Future<Publicacao> _alterarLocal(
    int perfilId,
    int publicacaoId, {
    bool? lida,
    bool? favorita,
    String? nota,
    List<int>? pastas,
  }) async {
    final mapa = await _pubsDo(perfilId);
    final atual = mapa[publicacaoId];
    if (atual == null) {
      throw _naoGuardada;
    }
    final existente = _pendentes
        .where((x) => x.perfilId == perfilId && x.publicacaoId == publicacaoId)
        .firstOrNull;
    final pend = existente ?? AlteracaoPendente(perfilId, publicacaoId);
    if (lida != null) pend.lida = lida;
    if (favorita != null) pend.favorita = favorita;
    if (nota != null) pend.nota = nota;
    if (pastas != null) {
      pend.pastas = pastas;
      if (pastas.isNotEmpty) pend.favorita = true;
    }
    if (favorita == false) pend.pastas = const [];
    if (existente == null) _pendentes.add(pend);
    final nova = pend.aplicar(atual);
    mapa[publicacaoId] = nova;
    await _gravarPendentes();
    await _gravarPubs(perfilId);
    notifyListeners();
    return nova;
  }

  @override
  Future<Publicacao> atualizarPublicacao(
    int perfilId,
    int publicacaoId, {
    bool? lida,
    bool? favorita,
    String? nota,
  }) => _executar(
    () async {
      final p = await _remoto.atualizarPublicacao(
        perfilId,
        publicacaoId,
        lida: lida,
        favorita: favorita,
        nota: nota,
      );
      await _guardarPubs(perfilId, [p]);
      return p;
    },
    local: () => _alterarLocal(
      perfilId,
      publicacaoId,
      lida: lida,
      favorita: favorita,
      nota: nota,
    ),
  );

  @override
  Future<Publicacao> salvarPublicacao(int perfilId, int publicacaoId) =>
      _executar(() async {
        final p = await _remoto.salvarPublicacao(perfilId, publicacaoId);
        await _guardarPubs(perfilId, [p]);
        return p;
      }, precisaInternet: true);

  @override
  Future<OabEncontrada?> nomePelaOab(String numero, String uf) =>
      _executar(() => _remoto.nomePelaOab(numero, uf), precisaInternet: true);

  @override
  Future<Perfil> mudarFotoDoPerfil(int id, String? foto) => _executar(
    () => _remoto.mudarFotoDoPerfil(id, foto),
    precisaInternet: true,
  );

  @override
  Future<Publicacao> editarDataDoPrazo(
    int perfilId,
    int publicacaoId,
    DateTime? data,
  ) => _executar(() async {
    final p = await _remoto.editarDataDoPrazo(perfilId, publicacaoId, data);
    await _guardarPubs(perfilId, [p]);
    return p;
  }, precisaInternet: true);

  @override
  Future<Publicacao> confirmarPrazo(
    int perfilId,
    int publicacaoId,
    bool confirmado,
  ) => _executar(() async {
    final p = await _remoto.confirmarPrazo(perfilId, publicacaoId, confirmado);
    await _guardarPubs(perfilId, [p]);
    return p;
  }, precisaInternet: true);

  @override
  Future<int> marcarTodasLidas(int perfilId, {DateTime? data}) => _executar(
    () async {
      final n = await _remoto.marcarTodasLidas(perfilId, data: data);
      final mapa = await _pubsDo(perfilId);
      for (final e in mapa.entries.toList()) {
        if (data == null ||
            soData(e.value.dataDisponibilizacao) == soData(data)) {
          mapa[e.key] = e.value.copyWith(lida: true);
        }
      }
      await _gravarPubs(perfilId);
      return n;
    },
    local: () async {
      var n = 0;
      for (final p in (await _pubsDo(perfilId)).values.toList()) {
        if (p.lida) continue;
        if (data != null && soData(p.dataDisponibilizacao) != soData(data)) {
          continue;
        }
        await _alterarLocal(perfilId, p.id, lida: true);
        n++;
      }
      return n;
    },
  );

  @override
  Future<Publicacao> definirPastas(
    int perfilId,
    int publicacaoId,
    List<int> pastas,
  ) => _executar(() async {
    final p = await _remoto.definirPastas(perfilId, publicacaoId, pastas);
    await _guardarPubs(perfilId, [p]);
    return p;
  }, local: () => _alterarLocal(perfilId, publicacaoId, pastas: pastas));

  Future<void> _guardarPastas(int perfilId, List<Pasta> pastas) =>
      _local.gravar(
        _k('pastas:$perfilId'),
        jsonEncode([for (final p in pastas) p.toJson()]),
      );

  Future<List<Pasta>> _pastasGuardadas(int perfilId) async {
    final texto = await _local.ler(_k('pastas:$perfilId'));
    if (texto == null) return const [];
    return [
      for (final j in jsonDecode(texto) as List)
        Pasta.fromJson(j as Map<String, dynamic>),
    ];
  }

  @override
  Future<List<Pasta>> listarPastas(int perfilId) => _executar(
    () async {
      final l = await _remoto.listarPastas(perfilId);
      await _guardarPastas(perfilId, l);
      return l;
    },
    local: () async {
      final pubs = (await _pubsDo(perfilId)).values;
      return [
        for (final x in await _pastasGuardadas(perfilId))
          x.copyWith(total: pubs.where((p) => p.pastas.contains(x.id)).length),
      ];
    },
  );

  @override
  Future<Pasta> criarPasta(int perfilId, String nome, {String cor = ''}) =>
      _executar(() async {
        final x = await _remoto.criarPasta(perfilId, nome, cor: cor);
        await _guardarPastas(perfilId, [
          ...await _pastasGuardadas(perfilId),
          x,
        ]);
        return x;
      }, precisaInternet: true);

  @override
  Future<Pasta> atualizarPasta(
    int perfilId,
    int pastaId, {
    required String nome,
    String cor = '',
  }) => _executar(() async {
    final x = await _remoto.atualizarPasta(
      perfilId,
      pastaId,
      nome: nome,
      cor: cor,
    );
    await _guardarPastas(perfilId, [
      for (final p in await _pastasGuardadas(perfilId)) p.id == pastaId ? x : p,
    ]);
    return x;
  }, precisaInternet: true);

  @override
  Future<void> excluirPasta(int perfilId, int pastaId) => _executar(() async {
    await _remoto.excluirPasta(perfilId, pastaId);
    await _guardarPastas(perfilId, [
      for (final p in await _pastasGuardadas(perfilId))
        if (p.id != pastaId) p,
    ]);
    final mapa = await _pubsDo(perfilId);
    for (final e in mapa.entries.toList()) {
      if (e.value.pastas.contains(pastaId)) {
        mapa[e.key] = e.value.copyWith(
          pastas: [...e.value.pastas]..remove(pastaId),
        );
      }
    }
    await _gravarPubs(perfilId);
  }, precisaInternet: true);

  // ------------------------------------------- processos e clientes

  Future<List<T>> _listaGuardada<T>(
    String chave,
    T Function(Map<String, dynamic>) ler,
  ) async {
    final texto = await _local.ler(_k(chave));
    if (texto == null) return const [];
    return [
      for (final j in jsonDecode(texto) as List) ler(j as Map<String, dynamic>),
    ];
  }

  @override
  Future<List<ProcessoAcompanhado>> listarProcessos(int perfilId) => _executar(
    () async {
      final l = await _remoto.listarProcessos(perfilId);
      await _local.gravar(
        _k('processos:$perfilId'),
        jsonEncode([for (final p in l) p.toJson()]),
      );
      return l;
    },
    local: () =>
        _listaGuardada('processos:$perfilId', ProcessoAcompanhado.fromJson),
  );

  @override
  Future<ProcessoAcompanhado> acompanharProcesso(int perfilId, String numero) =>
      _executar(
        () => _remoto.acompanharProcesso(perfilId, numero),
        precisaInternet: true,
      );

  @override
  Future<SituacaoProcesso> situacaoDoProcesso(int perfilId, String numero) {
    final chave = _k('situacao:$perfilId:${somenteDigitos(numero)}');
    return _executar(
      () async {
        final s = await _remoto.situacaoDoProcesso(perfilId, numero);
        await _local.gravar(chave, jsonEncode(s.toJson()));
        return s;
      },
      local: () async {
        final texto = await _local.ler(chave);
        return texto == null
            ? SituacaoProcesso(numeroProcesso: somenteDigitos(numero))
            : SituacaoProcesso.fromJson(
                jsonDecode(texto) as Map<String, dynamic>,
              );
      },
    );
  }

  /// Guarda a última resposta "ok" para mostrar sem internet.
  @override
  Future<ProcessoDatajud> processoNoDatajud(
    String numero, {
    bool atualizar = false,
  }) {
    final chave = _k('datajud:${somenteDigitos(numero)}');
    return _executar(
      () async {
        final d = await _remoto.processoNoDatajud(numero, atualizar: atualizar);
        if (d.ok) await _local.gravar(chave, jsonEncode(d.toJson()));
        return d;
      },
      local: () async {
        final texto = await _local.ler(chave);
        return texto == null
            ? ProcessoDatajud(
                numeroProcesso: somenteDigitos(numero),
                situacao: 'indisponivel',
              )
            : ProcessoDatajud.fromJson(
                jsonDecode(texto) as Map<String, dynamic>,
              );
      },
    );
  }

  @override
  Future<SituacaoProcesso> definirSituacao(
    int perfilId,
    SituacaoProcesso situacao,
  ) => _executar(() async {
    final s = await _remoto.definirSituacao(perfilId, situacao);
    await _local.gravar(
      _k('situacao:$perfilId:${s.numeroProcesso}'),
      jsonEncode(s.toJson()),
    );
    return s;
  }, precisaInternet: true);

  @override
  Future<void> deixarDeAcompanharProcesso(int perfilId, String numero) =>
      _executar(
        () => _remoto.deixarDeAcompanharProcesso(perfilId, numero),
        precisaInternet: true,
      );

  @override
  Future<List<ClienteAcompanhado>> listarClientes(int perfilId) => _executar(
    () async {
      final l = await _remoto.listarClientes(perfilId);
      await _local.gravar(
        _k('clientes:$perfilId'),
        jsonEncode([for (final c in l) c.toJson()]),
      );
      return l;
    },
    local: () =>
        _listaGuardada('clientes:$perfilId', ClienteAcompanhado.fromJson),
  );

  @override
  Future<ClienteAcompanhado> acompanharCliente(int perfilId, String nome) =>
      _executar(
        () => _remoto.acompanharCliente(perfilId, nome),
        precisaInternet: true,
      );

  @override
  Future<void> deixarDeAcompanharCliente(int perfilId, int clienteId) =>
      _executar(
        () => _remoto.deixarDeAcompanharCliente(perfilId, clienteId),
        precisaInternet: true,
      );

  @override
  Future<void> enviarEmailTeste(String para) =>
      _executar(() => _remoto.enviarEmailTeste(para), precisaInternet: true);

  @override
  Future<Resumo> resumo(
    int perfilId, {
    DateTime? data,
    bool todosMeus = false,
  }) => _executar(
    () async {
      if (todosMeus && data == null) {
        // de vários advogados: não guarda no aparelho (cada um tem o seu)
        return _remoto.resumo(perfilId, todosMeus: true);
      }
      final r = await _remoto.resumo(perfilId, data: data);
      final ajustado = r.copyWith(
        publicacoes: [
          for (final p in r.publicacoes) _comPendentes(perfilId, p),
        ],
      );
      await _guardarPubs(perfilId, ajustado.publicacoes);
      final chave = dataApi(r.data);
      await _local.gravar(
        _k('resumo:$perfilId:$chave'),
        jsonEncode(ajustado.toJson()),
      );
      if (data == null) {
        await _local.gravar(_k('resumo:$perfilId:ultimo'), chave);
      }
      return ajustado;
    },
    local: () async {
      final chave = data != null
          ? dataApi(data)
          : await _local.ler(_k('resumo:$perfilId:ultimo'));
      final texto = chave == null
          ? null
          : await _local.ler(_k('resumo:$perfilId:$chave'));
      if (texto == null) {
        throw const ApiException(
          CodigosErro.semInternet,
          'Sem conexão, e o resumo deste dia não está guardado no aparelho.',
        );
      }
      final r = Resumo.fromJson(jsonDecode(texto) as Map<String, dynamic>);
      final mapa = await _pubsDo(perfilId);
      return r.copyWith(
        publicacoes: [for (final p in r.publicacoes) mapa[p.id] ?? p],
      );
    },
  );

  @override
  Future<Resumo> enviarResumo(
    int perfilId, {
    DateTime? data,
    bool todosMeus = false,
  }) => _executar(
    () => _remoto.enviarResumo(perfilId, data: data, todosMeus: todosMeus),
    precisaInternet: true,
  );

  @override
  Future<Pagina> buscarNoPje(
    FiltroBusca filtro, {
    int? perfilId,
    int pagina = 1,
  }) => _executar(
    () => _remoto.buscarNoPje(filtro, perfilId: perfilId, pagina: pagina),
    precisaInternet: true,
  );

  @override
  Future<void> encaminharPorEmail(
    int perfilId,
    int publicacaoId, {
    required String para,
    String mensagem = '',
    bool incluirAnexos = true,
  }) => _executar(
    () => _remoto.encaminharPorEmail(
      perfilId,
      publicacaoId,
      para: para,
      mensagem: mensagem,
      incluirAnexos: incluirAnexos,
    ),
    precisaInternet: true,
  );

  @override
  Future<Anexo> anexar(
    int perfilId,
    int publicacaoId, {
    required String nome,
    required List<int> bytes,
    required String tipo,
    int? anotacaoId,
  }) => _executar(() async {
    final a = await _remoto.anexar(
      perfilId,
      publicacaoId,
      nome: nome,
      bytes: bytes,
      tipo: tipo,
      anotacaoId: anotacaoId,
    );
    await _reguardar(perfilId, publicacaoId);
    return a;
  }, precisaInternet: true);

  /// Guarda de novo a publicação como está no servidor (depois de mudar
  /// anotações ou anexos).
  Future<void> _reguardar(int perfilId, int publicacaoId) async {
    try {
      await _guardarPubs(perfilId, [
        await _remoto.obterPublicacao(perfilId, publicacaoId),
      ]);
    } on ApiException catch (_) {}
  }

  @override
  Future<Anotacao> criarAnotacao(
    int perfilId,
    int publicacaoId,
    String texto, {
    List<String> mencoes = const [],
  }) => _executar(() async {
    final a = await _remoto.criarAnotacao(
      perfilId,
      publicacaoId,
      texto,
      mencoes: mencoes,
    );
    await _reguardar(perfilId, publicacaoId);
    return a;
  }, precisaInternet: true);

  @override
  Future<Anotacao> editarAnotacao(
    int perfilId,
    int publicacaoId,
    int anotacaoId,
    String texto, {
    List<String> mencoes = const [],
  }) => _executar(() async {
    final a = await _remoto.editarAnotacao(
      perfilId,
      publicacaoId,
      anotacaoId,
      texto,
      mencoes: mencoes,
    );
    await _reguardar(perfilId, publicacaoId);
    return a;
  }, precisaInternet: true);

  @override
  Future<void> excluirAnotacao(
    int perfilId,
    int publicacaoId,
    int anotacaoId,
  ) => _executar(() async {
    await _remoto.excluirAnotacao(perfilId, publicacaoId, anotacaoId);
    await _reguardar(perfilId, publicacaoId);
  }, precisaInternet: true);

  @override
  Future<Uint8List> baixarAnexo(int perfilId, int publicacaoId, int anexoId) =>
      _executar(
        () => _remoto.baixarAnexo(perfilId, publicacaoId, anexoId),
        precisaInternet: true,
      );

  @override
  Future<Uint8List> baixarOriginal(int perfilId, int publicacaoId) => _executar(
    () => _remoto.baixarOriginal(perfilId, publicacaoId),
    precisaInternet: true,
  );

  @override
  Future<void> excluirAnexo(int perfilId, int publicacaoId, int anexoId) =>
      _executar(() async {
        await _remoto.excluirAnexo(perfilId, publicacaoId, anexoId);
        final mapa = await _pubsDo(perfilId);
        final p = mapa[publicacaoId];
        if (p != null) {
          mapa[publicacaoId] = p.copyWith(
            anexos: [
              for (final a in p.anexos)
                if (a.id != anexoId) a,
            ],
          );
          await _gravarPubs(perfilId);
        }
      }, precisaInternet: true);
}
