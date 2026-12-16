import 'dart:math';
import 'dart:typed_data';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../core/texto.dart';
import '../../core/prazos.dart';
import '../filtro_local.dart';
import '../models/filtros.dart';
import '../models/acompanhamento.dart';
import '../models/processo_datajud.dart';
import '../models/pasta.dart';
import '../models/perfil.dart';
import '../models/publicacao.dart';
import '../models/respostas.dart';
import 'dados_demo.dart';
import 'pje_repository.dart';

export 'dados_demo.dart' show pdfDeExemplo;

class _Vinculo {
  bool lida = false;
  bool favorita = false;
  String nota = '';
  DateTime? prazoData;
  AutorAnotacao? prazoDefinidoPor;
  DateTime? prazoDefinidoEm;
  DateTime? prazoConfirmadoData;
  AutorAnotacao? prazoConfirmadoPor;
  DateTime? prazoConfirmadoEm;
  final Set<int> pastas = {};
  final List<(Anexo, Uint8List)> anexos = [];
  final List<_AnotacaoFake> anotacoes = [];
}

class _AnotacaoFake {
  _AnotacaoFake(this.id, this.texto, this.autor, this.criadoEm);
  final int id;
  String texto;
  final AutorAnotacao? autor;
  final DateTime? criadoEm;
  DateTime? editadoEm;
  final Set<int> anexos = {};
}

class _PerfilFake {
  _PerfilFake(this.dados);
  Perfil dados;
  final Map<int, _Vinculo> vinculos = {};
  final Map<String, DateTime> resumosEnviados = {};
  final Map<int, Pasta> pastas = {};

  /// Processos acompanhados (só dígitos) → quando começou.
  final Map<String, DateTime> processos = {};

  /// Clientes acompanhados: id → (nome, quando começou).
  final Map<int, (String, DateTime)> clientes = {};

  bool acompanha(Publicacao pub) =>
      processos.containsKey(pub.numeroProcesso) ||
      clientes.values.any(
        (c) => ClienteAcompanhado(id: 0, nome: c.$1).aparecemEm(pub),
      );
}

/// Repositório em memória que imita o backend (mesmas regras e erros do
/// contrato). Usado no **modo demonstração** e nos **testes**.
///
/// - [atraso]: espera artificial em cada chamada (deixa a demonstração
///   realista; nos testes fica zero).
/// - [simularErro]: devolve um erro para a operação informada (ex.:
///   `'listarPublicacoes'`), para testar telas de erro.
class FakePjeRepository implements PjeRepository {
  FakePjeRepository({
    DateTime? hoje,
    this.atraso = Duration.zero,
    bool comPerfil = true,
    this.simularErro,
    this.servidorAntigo = false,
  }) : hoje = soData(hoje ?? DateTime.now()) {
    _gerarUniverso();
    if (comPerfil) {
      final p = _novoPerfil(
        const PerfilEntrada(
          nome: 'Maria Souza',
          oabNumero: '123456',
          oabUf: 'SP',
          email: 'maria@exemplo.com',
        ),
      );
      // Tudo dos últimos 30 dias já está salvo, menos as que "chegaram
      // atrasadas" (aparecem ao tocar em Atualizar).
      _vincular(p, dias: 30, exceto: _atrasadas);
      final rnd = Random(3);
      for (final e in p.vinculos.entries) {
        final pub = _universo[e.key]!;
        if (soData(pub.dataDisponibilizacao) != this.hoje) {
          e.value.lida = rnd.nextDouble() < 0.7;
        }
      }
      // Nada vem salvo: só as pastas prontas, vazias.
      final primeira = p.vinculos.entries.firstWhere(
        (e) => soData(_universo[e.key]!.dataDisponibilizacao) == this.hoje,
      );
      primeira.value.lida = true;
      p.dados = p.dados.copyWith(
        ultimaSincronizacao: this.hoje.add(const Duration(hours: 7)),
      );
    }
  }

  final DateTime hoje;
  final Duration atraso;
  ApiException? Function(String operacao)? simularErro;

  /// Imita servidor de antes das anotações múltiplas: só `nota`, sem
  /// `anotacoes`, e as rotas novas dão 404.
  final bool servidorAntigo;

  /// Autor das anotações novas. Sem login, usa o nome do perfil.
  AutorAnotacao? autor;

  /// Menções com @ recebidas nas anotações (ids de conta), para os testes.
  final List<String> mencoes = [];

  /// Perfil do escritório (diferente de [perfilId]) que tem a publicação.
  _PerfilFake? _colegaCom(int perfilId, int publicacaoId) {
    for (final p in _perfis.values) {
      if (p.dados.id != perfilId && p.vinculos.containsKey(publicacaoId)) {
        return p;
      }
    }
    return null;
  }

  /// Ids dos perfis (todos os do repositório = um escritório) que têm a
  /// publicação.
  List<int> _donos(int publicacaoId) => [
    for (final p in _perfis.values)
      if (p.vinculos.containsKey(publicacaoId)) p.dados.id,
  ]..sort();

  /// A publicação vista por [perfilId]: com as marcas dele, ou (se for só de
  /// um colega) sem marcas e com as anotações do colega.
  Publicacao _vistaDoEscritorio(Publicacao pub, int perfilId) {
    final p = _perfil(perfilId);
    if (p.vinculos.containsKey(pub.id)) {
      return _comVinculo(pub, p).copyWith(perfisEscritorio: _donos(pub.id));
    }
    final colega = _colegaCom(perfilId, pub.id);
    if (colega == null) return pub.copyWith(salva: false);
    final dela = _comVinculo(pub, colega);
    return dela.copyWith(
      lida: false,
      favorita: false,
      salva: false,
      pastas: const [],
      perfisEscritorio: _donos(pub.id),
    );
  }

  /// Vínculo onde mexer numa anotação: o do perfil, ou o do colega que tem
  /// a publicação (as anotações são do escritório).
  _Vinculo _vinculoDaAnotacao(int perfilId, int publicacaoId) {
    final v = _perfil(perfilId).vinculos[publicacaoId];
    if (v != null) return v;
    final colega = _colegaCom(perfilId, publicacaoId);
    return _vinculoOu404(colega ?? _perfil(perfilId), publicacaoId);
  }

  int _proximaAnotacao = 1;

  /// Quantas vezes cada operação foi chamada (útil nos testes).
  final Map<String, int> chamadas = {};

  final Map<int, Publicacao> _universo = {};
  final Set<int> _atrasadas = {};
  final Map<int, _PerfilFake> _perfis = {};
  int _proximoPerfil = 1;
  int _proximaPasta = 1;
  int _proximoCliente = 1;
  int _proximoAnexo = 1;

  /// E-mails encaminhados (para os testes): (para, id da publicação).
  final List<(String, int)> encaminhados = [];

  void _gerarUniverso() {
    final rnd = Random(42);
    var id = 456789000;
    Publicacao gerar(DateTime data, AdvogadoPublicacao adv, {int? modelo}) {
      final trib = tribunaisDemo.keys.elementAt(
        rnd.nextInt(tribunaisDemo.length),
      );
      final (segmento, orgaos) = tribunaisDemo[trib]!;
      final (tipo, doc, base) =
          modelosDemo[modelo ?? rnd.nextInt(modelosDemo.length)];
      final a = partesDemo[rnd.nextInt(partesDemo.length)];
      var b = partesDemo[rnd.nextInt(partesDemo.length)];
      if (b == a) {
        b = partesDemo[(partesDemo.indexOf(a) + 1) % partesDemo.length];
      }
      final texto = base
          .replaceAll('{A}', a)
          .replaceAll('{B}', b)
          .replaceAll(
            '{D}',
            dataCurta(data.add(Duration(days: 20 + rnd.nextInt(30)))),
          );
      final seq = (1000000 + rnd.nextInt(8999999)).toString();
      final dv = (10 + rnd.nextInt(89)).toString();
      final ano = (data.year - rnd.nextInt(3)).toString();
      final origem = (100 + rnd.nextInt(899)).toString().padLeft(4, '0');
      final numero = '$seq$dv$ano${segmento.replaceAll('.', '')}$origem';
      id++;
      return Publicacao(
        id: id,
        dataDisponibilizacao: data,
        tribunal: trib,
        tipoComunicacao: tipo,
        orgao: orgaos[rnd.nextInt(orgaos.length)],
        numeroProcesso: numero,
        numeroProcessoMascara: mascaraProcesso(numero),
        classe: classesDemo[rnd.nextInt(classesDemo.length)],
        tipoDocumento: doc,
        link: 'https://comunica.pje.jus.br/consulta?numeroProcesso=$numero',
        texto: texto,
        textoHtml: '<p>$texto</p>',
        destinatarios: [
          Destinatario(nome: a, polo: 'A'),
          Destinatario(nome: b, polo: 'P'),
        ],
        advogados: [adv],
      );
    }

    void add(Publicacao p) => _universo[p.id] = p;

    // Hoje: 3 já salvas + 2 que entram ao atualizar.
    for (var i = 0; i < 3; i++) {
      add(gerar(hoje, advogadaDemo, modelo: i + 1));
    }
    for (var i = 0; i < 2; i++) {
      final p = gerar(hoje, advogadaDemo, modelo: 7 + i);
      add(p);
      _atrasadas.add(p.id);
    }
    // Últimos 40 dias (dias úteis): ~1,5 por dia para a advogada da demo.
    for (var d = 1; d <= 40; d++) {
      final data = hoje.subtract(Duration(days: d));
      if (data.weekday >= DateTime.saturday) continue;
      final n = rnd.nextInt(3);
      for (var i = 0; i < n; i++) {
        add(gerar(data, advogadaDemo));
      }
      if (rnd.nextBool()) {
        add(
          gerar(
            data,
            outrosAdvogadosDemo[rnd.nextInt(outrosAdvogadosDemo.length)],
          ),
        );
      }
    }
  }

  _PerfilFake _novoPerfil(PerfilEntrada e) {
    final id = _proximoPerfil++;
    final p = _PerfilFake(
      Perfil(
        id: id,
        nome: e.nome.trim(),
        oabNumero: e.oabNumero,
        oabUf: e.oabNumero.isEmpty ? '' : e.oabUf,
        email: e.email.trim(),
        receberEmail: e.receberEmail,
        estagiario: e.estagiario,
        resumoHora: e.resumoHora,
        tratamento: e.tratamento ?? Tratamento.doutor,
        criadoEm: DateTime.now(),
      ),
    );
    _perfis[id] = p;
    return p;
  }

  bool _ehDoPerfil(Perfil perfil, Publicacao pub) {
    final nome = normalizar(perfil.nome);
    return pub.advogados.any(
      (a) =>
          (perfil.oabNumero.isNotEmpty &&
              a.numeroOab == perfil.oabNumero &&
              a.ufOab == perfil.oabUf) ||
          normalizar(a.nome) == nome,
    );
  }

  /// Processos em que o advogado do perfil atua (alguma publicação no perfil
  /// ou com ele entre os advogados). Cliente acompanhado só mostra estes.
  Set<String> _processosDoAdvogado(_PerfilFake p) => {
    for (final pub in _universo.values)
      if (pub.numeroProcesso.isNotEmpty &&
          (p.vinculos.containsKey(pub.id) || _ehDoPerfil(p.dados, pub)))
        pub.numeroProcesso,
  };

  int _vincular(
    _PerfilFake p, {
    required int dias,
    Set<int> exceto = const {},
  }) {
    final inicio = hoje.subtract(Duration(days: dias - 1));
    var novas = 0;
    for (final pub in _universo.values) {
      if (exceto.contains(pub.id)) continue;
      if (pub.dataDisponibilizacao.isBefore(inicio)) continue;
      if (!_ehDoPerfil(p.dados, pub)) continue;
      if (p.vinculos.containsKey(pub.id)) continue;
      p.vinculos[pub.id] = _Vinculo();
      novas++;
    }
    return novas;
  }

  _PerfilFake _perfil(int id) =>
      _perfis[id] ??
      (throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      ));

  Perfil _comContagem(_PerfilFake p) => p.dados.copyWith(
    total: p.vinculos.length,
    naoLidas: p.vinculos.values.where((v) => !v.lida).length,
    salvas: p.vinculos.values.where((v) => v.favorita).length,
  );

  Publicacao _comVinculo(Publicacao pub, _PerfilFake? p) {
    final v = p?.vinculos[pub.id];
    if (v == null) return pub.copyWith(salva: false);
    // sem prazo do servidor, o da estimativa do app (como `prazoDe`)
    if (prazoDe(pub) case final pr?
        when v.prazoData != null || v.prazoConfirmadoData != null) {
      final data = v.prazoData ?? pr.data;
      final confirmado = v.prazoConfirmadoData == data;
      pub = pub.copyWith(
        prazo: () => PrazoPublicacao(
          tipo: pr.tipo,
          rotulo: pr.rotulo,
          data: data,
          estimada: v.prazoData == null && pr.estimada,
          editada: v.prazoData != null,
          dataCalculada: pr.data,
          regra: pr.regra,
          emDobro: pr.emDobro,
          definidoPor: v.prazoData == null ? null : v.prazoDefinidoPor,
          definidoEm: v.prazoData == null ? null : v.prazoDefinidoEm,
          confirmado: confirmado,
          confirmadoPor: confirmado ? v.prazoConfirmadoPor : null,
          confirmadoEm: confirmado ? v.prazoConfirmadoEm : null,
        ),
      );
    }
    final anexos = [for (final (a, _) in v.anexos) a];
    if (servidorAntigo) {
      return pub.copyWith(
        lida: v.lida,
        favorita: v.favorita,
        nota: v.nota,
        salva: true,
        pastas: v.pastas.toList()..sort(),
        anexos: anexos,
      );
    }
    _migrarNota(v);
    return pub.copyWith(
      lida: v.lida,
      favorita: v.favorita,
      nota: v.anotacoes.map((a) => a.texto).join('\n\n'),
      salva: true,
      pastas: v.pastas.toList()..sort(),
      anexos: anexos,
      anotacoes: [for (final a in v.anotacoes.reversed) _anotacao(a, anexos)],
    );
  }

  /// Como a migração do servidor: a nota antiga (e os anexos soltos) viram
  /// a 1ª anotação, sem autor.
  void _migrarNota(_Vinculo v) {
    if (v.anotacoes.isNotEmpty) return;
    if (v.nota.trim().isEmpty && v.anexos.isEmpty) return;
    final a = _AnotacaoFake(_proximaAnotacao++, v.nota.trim(), null, null);
    a.anexos.addAll(v.anexos.map((x) => x.$1.id));
    v.anotacoes.add(a);
  }

  Anotacao _anotacao(_AnotacaoFake a, List<Anexo> anexos) => Anotacao(
    id: a.id,
    texto: a.texto,
    autor: a.autor,
    criadoEm: a.criadoEm,
    editadoEm: a.editadoEm,
    anexos: [
      for (final x in anexos)
        if (a.anexos.contains(x.id)) x,
    ],
  );

  _AnotacaoFake _anotacaoOu404(_Vinculo v, int anotacaoId) {
    if (servidorAntigo) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    _migrarNota(v);
    return v.anotacoes.firstWhere(
      (a) => a.id == anotacaoId,
      orElse: () => throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      ),
    );
  }

  @override
  Future<Anotacao> criarAnotacao(
    int perfilId,
    int publicacaoId,
    String texto, {
    List<String> mencoes = const [],
  }) => _executar('criarAnotacao', () {
    final p = _perfil(perfilId);
    if (servidorAntigo || _universo[publicacaoId] == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    this.mencoes.addAll(mencoes);
    final v =
        p.vinculos[publicacaoId] ??
        _colegaCom(perfilId, publicacaoId)?.vinculos[publicacaoId] ??
        p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
    _migrarNota(v);
    final a = _AnotacaoFake(
      _proximaAnotacao++,
      texto.trim(),
      autor ?? AutorAnotacao(id: 'p${p.dados.id}', nome: p.dados.nome),
      DateTime.now(),
    );
    v.anotacoes.add(a);
    return _anotacao(a, const []);
  });

  @override
  Future<Anotacao> editarAnotacao(
    int perfilId,
    int publicacaoId,
    int anotacaoId,
    String texto, {
    List<String> mencoes = const [],
  }) => _executar('editarAnotacao', () {
    this.mencoes.addAll(mencoes);
    final v = _vinculoDaAnotacao(perfilId, publicacaoId);
    final a = _anotacaoOu404(v, anotacaoId);
    a
      ..texto = texto.trim()
      ..editadoEm = DateTime.now();
    return _anotacao(a, [for (final (x, _) in v.anexos) x]);
  });

  @override
  Future<void> excluirAnotacao(
    int perfilId,
    int publicacaoId,
    int anotacaoId,
  ) => _executar('excluirAnotacao', () {
    final v = _vinculoDaAnotacao(perfilId, publicacaoId);
    final a = _anotacaoOu404(v, anotacaoId);
    v.anexos.removeWhere((x) => a.anexos.contains(x.$1.id));
    v.anotacoes.remove(a);
    v.nota = '';
  });

  static ApiException _invalido(String msg) =>
      ApiException(CodigosErro.parametrosInvalidos, msg, status: 422);

  Future<T> _executar<T>(String op, T Function() acao) async {
    chamadas[op] = (chamadas[op] ?? 0) + 1;
    if (atraso > Duration.zero) await Future<void>.delayed(atraso);
    final erro = simularErro?.call(op);
    if (erro != null) throw erro;
    return acao();
  }

  // ------------------------------------------------------------ contrato

  @override
  Future<Saude> saude({bool verificarPje = false}) => _executar(
    'saude',
    () => Saude(
      versao: '1.5.0 (demonstração)',
      horaServidor: DateTime.now(),
      fuso: 'America/Sao_Paulo',
      emailAtivo: true,
      pjeAlcancavel: verificarPje ? true : null,
      pjeMensagem: verificarPje ? 'OK' : null,
    ),
  );

  @override
  Future<List<Perfil>> listarPerfis() => _executar(
    'listarPerfis',
    () => [for (final p in _perfis.values) _comContagem(p)],
  );

  @override
  Future<Perfil> obterPerfil(int id) =>
      _executar('obterPerfil', () => _comContagem(_perfil(id)));

  @override
  Future<Perfil> criarPerfil(
    PerfilEntrada entrada, {
    bool sincronizar = true,
  }) => _executar('criarPerfil', () {
    final erro = entrada.validar();
    if (erro != null) throw _invalido(erro);
    final p = _novoPerfil(entrada);
    if (sincronizar) {
      _vincular(p, dias: 30);
      p.dados = p.dados.copyWith(ultimaSincronizacao: DateTime.now());
    }
    return _comContagem(p);
  });

  @override
  Future<Perfil> atualizarPerfil(int id, PerfilEntrada entrada) =>
      _executar('atualizarPerfil', () {
        final erro = entrada.validar();
        if (erro != null) throw _invalido(erro);
        final p = _perfil(id);
        p.dados = p.dados.copyWith(
          nome: entrada.nome.trim(),
          oabNumero: entrada.oabNumero,
          oabUf: entrada.oabNumero.isEmpty ? '' : entrada.oabUf,
          email: entrada.email.trim(),
          receberEmail: entrada.receberEmail,
          estagiario: entrada.estagiario,
          resumoHora: entrada.resumoHora,
          tratamento: entrada.tratamento,
        );
        return _comContagem(p);
      });

  @override
  Future<void> excluirPerfil(int id) => _executar('excluirPerfil', () {
    _perfil(id);
    _perfis.remove(id);
  });

  @override
  Future<Sincronizacao> sincronizar(
    int perfilId, {
    int dias = 30,
    bool desdeAviso = false,
  }) => _executar('sincronizar', () {
    // desde o aviso de ontem: a véspera dele até hoje (como o servidor)
    if (desdeAviso) dias = 3;
    if (dias < 1 || dias > 90) {
      throw _invalido('O período deve ser de 1 a 90 dias.');
    }
    final p = _perfil(perfilId);
    final antes = p.vinculos.length;
    final novas = _vincular(p, dias: dias);
    final agora = DateTime.now();
    p.dados = p.dados.copyWith(ultimaSincronizacao: agora);
    final inicio = hoje.subtract(Duration(days: dias - 1));
    final encontradas = p.vinculos.keys
        .where((id) => !_universo[id]!.dataDisponibilizacao.isBefore(inicio))
        .length;
    assert(p.vinculos.length == antes + novas);
    return Sincronizacao(
      encontradas: encontradas,
      novas: novas,
      inicio: inicio,
      fim: hoje,
      atualizadoEm: desdeAviso ? agora : null,
    );
  });

  @override
  Future<Pagina> listarPublicacoes(
    int perfilId,
    FiltroPublicacoes f, {
    int pagina = 1,
    int itensPorPagina = 20,
  }) => _executar('listarPublicacoes', () {
    if (f.inicio != null && f.fim != null && f.inicio!.isAfter(f.fim!)) {
      throw _invalido('A data inicial deve ser antes da final.');
    }
    final p = _perfil(perfilId);
    if (f.processo.isNotEmpty || f.clienteNome.isNotEmpty) {
      // Processo ou cliente acompanhado: tudo o que se conhece, do perfil ou
      // não. Cliente: só nos processos em que o advogado atua.
      final doAdvogado = f.clienteNome.isEmpty ? null : _processosDoAdvogado(p);
      return filtrarEPaginar(
        [
          for (final pub in _universo.values)
            if (doAdvogado == null || doAdvogado.contains(pub.numeroProcesso))
              _comVinculo(pub, p),
        ],
        f,
        pagina: pagina,
        itensPorPagina: itensPorPagina,
      );
    }
    if (f.escritorio || f.advogados.isNotEmpty) {
      final alvo = f.advogados.isEmpty ? _perfis.keys.toSet() : f.advogados;
      final ids = <int>{
        for (final x in _perfis.values)
          if (alvo.contains(x.dados.id)) ...x.vinculos.keys,
      };
      return filtrarEPaginar(
        [for (final id in ids) _vistaDoEscritorio(_universo[id]!, perfilId)],
        f,
        pagina: pagina,
        itensPorPagina: itensPorPagina,
      );
    }
    return filtrarEPaginar(
      [for (final id in p.vinculos.keys) _comVinculo(_universo[id]!, p)],
      f,
      pagina: pagina,
      itensPorPagina: itensPorPagina,
    );
  });

  @override
  Future<Publicacao> obterPublicacao(int perfilId, int publicacaoId) =>
      _executar('obterPublicacao', () {
        final p = _perfil(perfilId);
        final pub = _universo[publicacaoId];
        if (pub != null &&
            !p.vinculos.containsKey(publicacaoId) &&
            p.acompanha(pub)) {
          return _comVinculo(pub, p);
        }
        if (pub == null ||
            (!p.vinculos.containsKey(publicacaoId) &&
                _colegaCom(perfilId, publicacaoId) == null)) {
          throw const ApiException(
            CodigosErro.naoEncontrado,
            MensagensErro.naoEncontrado,
            status: 404,
          );
        }
        return _vistaDoEscritorio(pub, perfilId);
      });

  @override
  Future<OabEncontrada?> nomePelaOab(String numero, String uf) =>
      _executar('nomePelaOab', () {
        final achados = <OabEncontrada>[];
        for (final pub in _universo.values) {
          for (final a in pub.advogados) {
            final ufA = a.ufOab.toUpperCase();
            if (a.numeroOab == numero && (uf.isEmpty || ufA == uf)) {
              achados.add((nome: a.nome, uf: ufA));
            }
          }
        }
        if (achados.isEmpty) return null;
        if (achados.map((a) => a.uf).toSet().length > 1) return null;
        return achados.first;
      });

  @override
  Future<Perfil> mudarFotoDoPerfil(int id, String? foto) =>
      _executar('mudarFotoDoPerfil', () {
        final p = _perfil(id);
        p.dados = p.dados.copyWith(foto: () => foto);
        return _comContagem(p);
      });

  @override
  Future<Publicacao> editarDataDoPrazo(
    int perfilId,
    int publicacaoId,
    DateTime? data,
  ) => _executar('editarDataDoPrazo', () {
    final p = _perfil(perfilId);
    final v = p.vinculos[publicacaoId];
    final pub = _universo[publicacaoId];
    if (v == null || pub == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    v.prazoData = data;
    v.prazoDefinidoPor = data == null ? null : autor;
    v.prazoDefinidoEm = data == null ? null : DateTime.now();
    v.prazoConfirmadoData = null; // data nova: a confirmação não vale mais
    return _comVinculo(pub, p);
  });

  @override
  Future<Publicacao> confirmarPrazo(
    int perfilId,
    int publicacaoId,
    bool confirmado,
  ) => _executar('confirmarPrazo', () {
    final p = _perfil(perfilId);
    final v = p.vinculos[publicacaoId];
    final pub = _universo[publicacaoId];
    if (v == null || pub == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    final data = v.prazoData ?? prazoDe(pub)?.data;
    v.prazoConfirmadoData = confirmado ? data : null;
    v.prazoConfirmadoPor = confirmado ? autor : null;
    v.prazoConfirmadoEm = confirmado ? DateTime.now() : null;
    return _comVinculo(pub, p);
  });

  @override
  Future<Publicacao> atualizarPublicacao(
    int perfilId,
    int publicacaoId, {
    bool? lida,
    bool? favorita,
    String? nota,
  }) => _executar('atualizarPublicacao', () {
    final p = _perfil(perfilId);
    final v = p.vinculos[publicacaoId];
    if (v == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    if (lida != null) v.lida = lida;
    if (favorita != null) v.favorita = favorita;
    if (favorita == false) v.pastas.clear();
    if (nota != null) {
      // Compatível com app antigo: `nota` mexe na anotação sem autor.
      v.nota = nota;
      final semAutor = v.anotacoes.where((a) => a.autor == null).toList();
      if (semAutor.isNotEmpty) {
        if (nota.trim().isEmpty && semAutor.first.anexos.isEmpty) {
          v.anotacoes.remove(semAutor.first);
        } else {
          semAutor.first.texto = nota.trim();
        }
      }
    }
    return _comVinculo(_universo[publicacaoId]!, p);
  });

  @override
  Future<Publicacao> salvarPublicacao(int perfilId, int publicacaoId) =>
      _executar('salvarPublicacao', () {
        final p = _perfil(perfilId);
        final pub = _universo[publicacaoId];
        if (pub == null) {
          throw const ApiException(
            CodigosErro.naoEncontrado,
            MensagensErro.naoEncontrado,
            status: 404,
          );
        }
        p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
        return _comVinculo(pub, p);
      });

  @override
  Future<int> marcarTodasLidas(int perfilId, {DateTime? data}) =>
      _executar('marcarTodasLidas', () {
        final p = _perfil(perfilId);
        var n = 0;
        for (final e in p.vinculos.entries) {
          if (data != null &&
              soData(_universo[e.key]!.dataDisponibilizacao) != soData(data)) {
            continue;
          }
          if (!e.value.lida) {
            e.value.lida = true;
            n++;
          }
        }
        return n;
      });

  Pasta _comTotal(_PerfilFake p, Pasta x) => x.copyWith(
    total: p.vinculos.values.where((v) => v.pastas.contains(x.id)).length,
  );

  void _validarNomePasta(_PerfilFake p, String nome, {int? exceto}) {
    if (nome.trim().isEmpty) throw _invalido('Informe o nome da pasta.');
    final n = normalizar(nome.trim());
    if (p.pastas.values.any((x) => x.id != exceto && normalizar(x.nome) == n)) {
      throw _invalido('Já existe uma pasta com esse nome.');
    }
  }

  Pasta _pasta(_PerfilFake p, int id) =>
      p.pastas[id] ??
      (throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      ));

  @override
  Future<Publicacao> definirPastas(
    int perfilId,
    int publicacaoId,
    List<int> pastas,
  ) => _executar('definirPastas', () {
    final p = _perfil(perfilId);
    final pub = _universo[publicacaoId];
    if (pub == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    for (final id in pastas) {
      _pasta(p, id);
    }
    final v = p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
    v.pastas
      ..clear()
      ..addAll(pastas);
    if (pastas.isNotEmpty) v.favorita = true;
    return _comVinculo(pub, p);
  });

  @override
  Future<List<Pasta>> listarPastas(int perfilId) =>
      _executar('listarPastas', () {
        final p = _perfil(perfilId);
        return [for (final x in p.pastas.values) _comTotal(p, x)]
          ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
      });

  @override
  Future<Pasta> criarPasta(int perfilId, String nome, {String cor = ''}) =>
      _executar('criarPasta', () {
        final p = _perfil(perfilId);
        _validarNomePasta(p, nome);
        final x = Pasta(
          id: _proximaPasta++,
          nome: nome.trim(),
          cor: cor,
          criadoEm: DateTime.now(),
        );
        p.pastas[x.id] = x;
        return x;
      });

  @override
  Future<Pasta> atualizarPasta(
    int perfilId,
    int pastaId, {
    required String nome,
    String cor = '',
  }) => _executar('atualizarPasta', () {
    final p = _perfil(perfilId);
    final x = _pasta(p, pastaId);
    _validarNomePasta(p, nome, exceto: pastaId);
    return _comTotal(
      p,
      p.pastas[pastaId] = x.copyWith(nome: nome.trim(), cor: cor),
    );
  });

  @override
  Future<void> excluirPasta(int perfilId, int pastaId) =>
      _executar('excluirPasta', () {
        final p = _perfil(perfilId);
        _pasta(p, pastaId);
        p.pastas.remove(pastaId);
        for (final v in p.vinculos.values) {
          v.pastas.remove(pastaId);
        }
      });

  /// E-mails "enviados" pelo teste (para os testes conferirem).
  final List<String> emailsDeTeste = [];

  ClienteAcompanhado _cliente(_PerfilFake p, int id) {
    final (nome, criado) = p.clientes[id]!;
    final doAdvogado = _processosDoAdvogado(p);
    return ClienteAcompanhado.dasPublicacoes(
      id,
      nome,
      _universo.values.where((x) => doAdvogado.contains(x.numeroProcesso)),
      criadoEm: criado,
      acompanhados: p.processos.keys.toSet(),
    );
  }

  @override
  Future<List<ProcessoAcompanhado>> listarProcessos(
    int perfilId,
  ) => _executar('listarProcessos', () {
    final p = _perfil(perfilId);
    final l = [
      for (final MapEntry(key: n, value: d) in p.processos.entries)
        ProcessoAcompanhado.dasPublicacoes(n, _universo.values, criadoEm: d),
    ];
    l.sort(
      (a, b) =>
          (b.ultimaData ?? DateTime(0)).compareTo(a.ultimaData ?? DateTime(0)),
    );
    return l;
  });

  @override
  Future<ProcessoAcompanhado> acompanharProcesso(int perfilId, String numero) =>
      _executar('acompanharProcesso', () {
        final p = _perfil(perfilId);
        final n = somenteDigitos(numero);
        if (n.length != 20) {
          throw _invalido(
            'Número do processo inválido (são 20 dígitos, ex.: '
            '0001234-56.2026.8.26.0100).',
          );
        }
        final d = p.processos.putIfAbsent(n, DateTime.now);
        return ProcessoAcompanhado.dasPublicacoes(
          n,
          _universo.values,
          criadoEm: d,
        );
      });

  /// Situação dos processos: no fake vale para todos os perfis (como um
  /// escritório só).
  final Map<String, SituacaoProcesso> _situacoes = {};

  String _numeroValido(String numero) {
    final n = somenteDigitos(numero);
    if (n.length != 20) {
      throw _invalido(
        'Número do processo inválido (são 20 dígitos, ex.: '
        '0001234-56.2026.8.26.0100).',
      );
    }
    return n;
  }

  @override
  Future<SituacaoProcesso> situacaoDoProcesso(int perfilId, String numero) =>
      _executar('situacaoDoProcesso', () {
        _perfil(perfilId);
        final n = _numeroValido(numero);
        return _situacoes[n] ?? SituacaoProcesso(numeroProcesso: n);
      });

  /// Quantas vezes o DataJud responde "buscando" antes de achar (para testar
  /// a espera). Na demonstração responde na hora.
  int datajudRespostasBuscando = 0;
  final Map<String, int> _datajudPerguntas = {};

  @override
  Future<ProcessoDatajud> processoNoDatajud(
    String numero, {
    bool atualizar = false,
  }) => _executar('processoNoDatajud', () {
    final n = _numeroValido(numero);
    final vezes = _datajudPerguntas[n] = (_datajudPerguntas[n] ?? 0) + 1;
    if (vezes <= datajudRespostasBuscando) {
      return ProcessoDatajud(
        numeroProcesso: n,
        situacao: 'buscando',
        atualizando: true,
        mensagem: 'Consultando o DataJud...',
      );
    }
    final pubs = [
      for (final x in _universo.values)
        if (x.numeroProcesso == n) x,
    ]..sort((a, b) => a.dataDisponibilizacao.compareTo(b.dataDisponibilizacao));
    if (pubs.isEmpty) {
      return ProcessoDatajud(
        numeroProcesso: n,
        situacao: 'nao_encontrado',
        mensagem: 'O DataJud não tem este processo.',
      );
    }
    return _datajudDemo(n, pubs);
  });

  /// Dados de demonstração coerentes com as publicações do processo.
  ProcessoDatajud _datajudDemo(String n, List<Publicacao> pubs) {
    final ultima = pubs.last;
    final primeira = pubs.first.dataDisponibilizacao;
    // Ano do número CNJ (NNNNNNN-DD.AAAA...), antes da primeira publicação.
    final ano = int.parse(n.substring(9, 13));
    var distribuicao = DateTime(
      ano,
      1 + int.parse(n.substring(3, 5)) % 12,
      1 + int.parse(n.substring(5, 7)) % 28,
    );
    if (!distribuicao.isBefore(primeira)) {
      distribuicao = primeira.subtract(const Duration(days: 60));
    }
    final classe = ultima.classe.toLowerCase();
    final assuntos = switch (classe) {
      _ when classe.contains('trabalh') => [
        'Verbas Rescisórias',
        'Horas Extras',
      ],
      _ when classe.contains('execu') => ['Cheque', 'Correção Monetária'],
      _ when classe.contains('divórcio') || classe.contains('divorcio') => [
        'Dissolução',
        'Partilha',
      ],
      _ when classe.contains('famil') || classe.contains('alimentos') => [
        'Alimentos',
      ],
      _ => ['Indenização por Dano Moral', 'Indenização por Dano Material'],
    };
    final sigilo = ultima.texto.toLowerCase().contains('segredo de justiça')
        ? 1
        : 0;
    final orgao = ultima.orgao;
    DateTime as(DateTime d, int h) => DateTime(d.year, d.month, d.day, h);
    final movimentos = <MovimentoDatajud>[
      for (final (i, x) in pubs.reversed.indexed) ...[
        MovimentoDatajud(
          descricao: i.isEven
              ? 'Expedição de documento (Intimação)'
              : 'Publicação (Diário de Justiça Eletrônico)',
          dataHora: as(x.dataDisponibilizacao, 9),
          orgaoJulgador: orgao,
        ),
        MovimentoDatajud(
          descricao: i.isEven ? 'Mero expediente' : 'Decisão (Outras decisões)',
          dataHora: as(
            x.dataDisponibilizacao.subtract(const Duration(days: 3)),
            15,
          ),
          orgaoJulgador: orgao,
        ),
      ],
      MovimentoDatajud(
        descricao: 'Juntada de Petição (Contestação)',
        dataHora: as(distribuicao.add(const Duration(days: 35)), 16),
        orgaoJulgador: orgao,
      ),
      MovimentoDatajud(
        descricao: 'Citação (Eletrônica)',
        dataHora: as(distribuicao.add(const Duration(days: 18)), 14),
        orgaoJulgador: orgao,
      ),
      MovimentoDatajud(
        descricao: 'Conclusão (para despacho)',
        dataHora: as(distribuicao.add(const Duration(days: 12)), 11),
        orgaoJulgador: orgao,
      ),
      MovimentoDatajud(
        descricao: 'Distribuição (sorteio)',
        dataHora: as(distribuicao, 10),
        orgaoJulgador: orgao,
      ),
    ];
    final segundoGrau = RegExp(
      r'c[âa]mara|turma|tribunal|gabinete|desembarg',
      caseSensitive: false,
    ).hasMatch(orgao);
    return ProcessoDatajud(
      numeroProcesso: n,
      situacao: 'ok',
      consultadoEm: DateTime.now().subtract(const Duration(minutes: 12)),
      tribunal: ultima.tribunal,
      dataAjuizamento: distribuicao,
      classe: ultima.classe,
      assuntos: assuntos,
      orgaoJulgador: orgao,
      grau: segundoGrau ? 'G2' : 'G1',
      grauDescricao: segundoGrau ? '2º grau' : '1º grau',
      nivelSigilo: sigilo,
      sigiloDescricao: sigilo == 0 ? 'Público' : 'Segredo de justiça (nível 1)',
      sistema: ultima.tribunal.startsWith('TJSP') ? 'SAJ' : 'PJe',
      formato: 'Eletrônico',
      ultimaAtualizacaoTribunal: as(ultima.dataDisponibilizacao, 9),
      totalMovimentos: movimentos.length,
      movimentos: movimentos,
    );
  }

  @override
  Future<SituacaoProcesso> definirSituacao(
    int perfilId,
    SituacaoProcesso situacao,
  ) => _executar('definirSituacao', () {
    final p = _perfil(perfilId);
    final n = _numeroValido(situacao.numeroProcesso);
    final limpa = SituacaoProcesso(
      numeroProcesso: n,
      status: situacao.status.trim(),
      fase: situacao.fase.trim(),
      decisao: situacao.decisao.trim(),
      encerramento: situacao.encerramento,
    );
    if (limpa.vazia) {
      _situacoes.remove(n);
      return SituacaoProcesso(numeroProcesso: n);
    }
    return _situacoes[n] = SituacaoProcesso(
      numeroProcesso: n,
      status: limpa.status,
      fase: limpa.fase,
      decisao: limpa.decisao,
      encerramento: limpa.encerramento,
      definidoPor:
          autor ?? AutorAnotacao(id: 'p${p.dados.id}', nome: p.dados.nome),
      definidoEm: DateTime.now(),
    );
  });

  @override
  Future<void> deixarDeAcompanharProcesso(int perfilId, String numero) =>
      _executar('deixarDeAcompanharProcesso', () {
        final p = _perfil(perfilId);
        if (p.processos.remove(somenteDigitos(numero)) == null) {
          throw const ApiException(
            CodigosErro.naoEncontrado,
            MensagensErro.naoEncontrado,
            status: 404,
          );
        }
      });

  @override
  Future<List<ClienteAcompanhado>> listarClientes(int perfilId) =>
      _executar('listarClientes', () {
        final p = _perfil(perfilId);
        return [for (final id in p.clientes.keys) _cliente(p, id)]..sort(
          (a, b) =>
              ClienteAcompanhado.normalizarNome(a.nome)
                  .compareTo(ClienteAcompanhado.normalizarNome(b.nome)),
        );
      });

  @override
  Future<ClienteAcompanhado> acompanharCliente(int perfilId, String nome) =>
      _executar('acompanharCliente', () {
        final p = _perfil(perfilId);
        final limpo = nome.trim().split(RegExp(r'\s+')).join(' ');
        if (limpo.replaceAll(RegExp(r'\W'), '').length < 3) {
          throw _invalido('Escreva o nome do cliente (pelo menos 3 letras).');
        }
        final chave = ClienteAcompanhado.normalizarNome(limpo);
        for (final MapEntry(key: id, value: (n, _)) in p.clientes.entries) {
          if (ClienteAcompanhado.normalizarNome(n) == chave) {
            return _cliente(p, id);
          }
        }
        final id = _proximoCliente++;
        p.clientes[id] = (limpo, DateTime.now());
        return _cliente(p, id);
      });

  @override
  Future<void> deixarDeAcompanharCliente(int perfilId, int clienteId) =>
      _executar('deixarDeAcompanharCliente', () {
        final p = _perfil(perfilId);
        if (p.clientes.remove(clienteId) == null) {
          throw const ApiException(
            CodigosErro.naoEncontrado,
            MensagensErro.naoEncontrado,
            status: 404,
          );
        }
      });

  @override
  Future<void> enviarEmailTeste(String para) =>
      _executar('enviarEmailTeste', () {
        if (!para.contains('@')) throw _invalido('E-mail inválido.');
        emailsDeTeste.add(para);
      });

  Resumo _montarResumo(_PerfilFake p, DateTime? data) {
    final dia = soData(data ?? hoje);
    final pubs = [
      for (final id in p.vinculos.keys)
        if (soData(_universo[id]!.dataDisponibilizacao) == dia)
          _comVinculo(_universo[id]!, p),
    ]..sort(ordenarPublicacoes);
    return Resumo(
      perfilId: p.dados.id,
      data: dia,
      total: pubs.length,
      novas: pubs.where((x) => !x.lida).length,
      geradoEm: dia.add(const Duration(hours: 7)),
      enviadoEmailEm: p.resumosEnviados[dataApi(dia)],
      atualizadoEm: data == null ? p.dados.ultimaSincronizacao : null,
      ultimoAviso: data == null ? dia.add(const Duration(hours: 7)) : null,
      publicacoes: pubs,
    );
  }

  @override
  Future<Resumo> resumo(
    int perfilId, {
    DateTime? data,
    bool todosMeus = false,
  }) => _executar('resumo', () => _montarResumo(_perfil(perfilId), data));

  @override
  Future<Resumo> enviarResumo(
    int perfilId, {
    DateTime? data,
    bool todosMeus = false,
  }) => _executar('enviarResumo', () {
    final p = _perfil(perfilId);
    if (p.dados.email.isEmpty) {
      throw _invalido('Cadastre um e-mail no perfil para receber o resumo.');
    }
    p.resumosEnviados[dataApi(soData(data ?? hoje))] = DateTime.now();
    return _montarResumo(p, data);
  });

  @override
  Future<Pagina> buscarNoPje(FiltroBusca f, {int? perfilId, int pagina = 1}) =>
      _executar('buscarNoPje', () {
        final erro = f.validar();
        if (erro != null) throw _invalido(erro);
        final p = perfilId == null ? null : _perfil(perfilId);
        // Mesmos padrões do servidor (app/services/busca.py).
        var inicio = f.inicio == null ? null : soData(f.inicio!);
        var fim = f.fim == null ? null : soData(f.fim!);
        if (inicio == null && fim == null) {
          fim = hoje;
          inicio = hoje.subtract(const Duration(days: 29));
        } else if (fim == null) {
          final limite = inicio!.add(
            const Duration(days: FiltroBusca.maxDiasSemFiltro - 1),
          );
          fim = limite.isAfter(hoje) ? hoje : limite;
        } else {
          inicio ??= fim.subtract(const Duration(days: 29));
        }
        final de = inicio, ate = fim;
        final nome = normalizar(f.nome.trim());
        final parte = normalizar(f.parte.trim());
        final processo = somenteDigitos(f.processo);
        final texto = normalizar(f.texto.trim());
        final lista =
            _universo.values
                .where((pub) {
                  if (pub.dataDisponibilizacao.isBefore(de) ||
                      pub.dataDisponibilizacao.isAfter(ate)) {
                    return false;
                  }
                  if (nome.isNotEmpty &&
                      !pub.advogados.any(
                        (a) => normalizar(a.nome).contains(nome),
                      )) {
                    return false;
                  }
                  if (f.oab.trim().isNotEmpty &&
                      !pub.advogados.any(
                        (a) =>
                            a.numeroOab == somenteDigitos(f.oab) &&
                            (f.uf.isEmpty || a.ufOab == f.uf),
                      )) {
                    return false;
                  }
                  if (parte.isNotEmpty &&
                      !pub.destinatarios.any(
                        (d) => normalizar(d.nome).contains(parte),
                      )) {
                    return false;
                  }
                  if (processo.isNotEmpty &&
                      !pub.numeroProcesso.contains(processo)) {
                    return false;
                  }
                  if (f.tribunal.isNotEmpty &&
                      pub.tribunal.toUpperCase() != f.tribunal.toUpperCase()) {
                    return false;
                  }
                  if (texto.isNotEmpty &&
                      !normalizar(pub.texto).contains(texto)) {
                    return false;
                  }
                  return true;
                })
                .map((pub) => _comVinculo(pub, p))
                .toList()
              ..sort(ordenarPublicacoes);
        // Só período: o PJe devolve no máximo 5 por página.
        return paginar(lista, pagina, f.temFiltro ? 100 : 5);
      });

  static const tamanhoMaximoAnexo = 10 * 1024 * 1024;

  _Vinculo _vinculoOu404(_PerfilFake p, int publicacaoId) {
    final v = p.vinculos[publicacaoId];
    if (v == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    return v;
  }

  @override
  Future<void> encaminharPorEmail(
    int perfilId,
    int publicacaoId, {
    required String para,
    String mensagem = '',
    bool incluirAnexos = true,
  }) => _executar('encaminharPorEmail', () {
    final p = _perfil(perfilId);
    if (_universo[publicacaoId] == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(para.trim())) {
      throw _invalido('E-mail inválido.');
    }
    p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
    encaminhados.add((para.trim(), publicacaoId));
  });

  @override
  Future<Anexo> anexar(
    int perfilId,
    int publicacaoId, {
    required String nome,
    required List<int> bytes,
    required String tipo,
    int? anotacaoId,
  }) => _executar('anexar', () {
    final p = _perfil(perfilId);
    if (_universo[publicacaoId] == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    if (bytes.length > tamanhoMaximoAnexo) {
      throw _invalido('O arquivo passa de 10 MB.');
    }
    final v = p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
    final a = Anexo(
      id: _proximoAnexo++,
      nome: nome,
      tipo: tipo,
      tamanho: bytes.length,
      criadoEm: DateTime.now(),
    );
    if (anotacaoId != null && !servidorAntigo) {
      _anotacaoOu404(v, anotacaoId).anexos.add(a.id);
    }
    v.anexos.add((a, Uint8List.fromList(bytes)));
    return a;
  });

  @override
  Future<Uint8List> baixarAnexo(int perfilId, int publicacaoId, int anexoId) =>
      _executar('baixarAnexo', () {
        final v = _vinculoOu404(_perfil(perfilId), publicacaoId);
        for (final (a, b) in v.anexos) {
          if (a.id == anexoId) return b;
        }
        throw const ApiException(
          CodigosErro.naoEncontrado,
          MensagensErro.naoEncontrado,
          status: 404,
        );
      });

  @override
  Future<void> excluirAnexo(int perfilId, int publicacaoId, int anexoId) =>
      _executar('excluirAnexo', () {
        final v = _vinculoOu404(_perfil(perfilId), publicacaoId);
        v.anexos.removeWhere((x) => x.$1.id == anexoId);
      });

  @override
  Future<Uint8List> baixarOriginal(int perfilId, int publicacaoId) =>
      _executar('baixarOriginal', () {
        _vinculoOu404(_perfil(perfilId), publicacaoId);
        // Como no servidor: algumas não têm original (sem hash).
        if (publicacaoId % 5 == 0) {
          throw const ApiException(
            CodigosErro.originalIndisponivel,
            'O documento original não está disponível.',
            status: 404,
          );
        }
        return pdfDeExemplo(
          'Documento original da publicacao $publicacaoId (demonstracao)',
        );
      });
}
