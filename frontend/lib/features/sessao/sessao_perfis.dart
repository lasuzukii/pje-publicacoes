part of 'sessao_controller.dart';

// Início da sessão, conexão, perfis (criar, editar, excluir) e contadores.
// ignore_for_file: invalid_use_of_protected_member

extension SessaoPerfis on SessaoController {
  Future<void> carregarPastas() async {
    final p = _perfil;
    if (p == null || _repo == null) return;
    try {
      definirPastas(await repo.listarPastas(p.id));
    } on ApiException {
      // só informativo
    }
  }

  void definirPastas(List<Pasta> pastas) {
    _pastas = List.unmodifiable(pastas);
    notifyListeners();
  }

  bool get podeVoltarDaConfiguracao => _repo != null && _perfil != null;

  void _ir(EtapaSessao e) {
    _etapa = e;
    notifyListeners();
  }

  /// Decide a primeira tela.
  Future<void> iniciar() async {
    _erro = null;
    _ir(EtapaSessao.iniciando);
    _cfgLogin = _config.login;
    _tokens = _config.tokens;
    try {
      if (_config.modoDemo) {
        _modoDemo = true;
        _usar(_criarDemo());
      } else if (_config.servidor == null) {
        // 1º uso: se o servidor padrão tem login, já mostra a entrada
        if (await _procurarLogin(Constantes.servidorSugerido())) return;
        _ir(EtapaSessao.configuracao);
        return;
      } else if (_tokens != null && _cfgLogin != null) {
        await _abrirConta();
      } else {
        // acesso por chave: pergunta do login junto com os perfis (sem atrasar)
        _modoDemo = false;
        _usar(_montar(_config.servidor!, _config.chave));
        final sondagem = _sondarLogin(_config.servidor!);
        final pedido = repo.listarPerfis()
          ..ignore(); // o erro, se houver, é lido logo abaixo
        if (await _mostrarEntradaSeTiverLogin(await sondagem)) return;
        await _carregarPerfis(pedido);
        return;
      }
      await _carregarPerfis();
    } on ApiException catch (e) {
      _erro = e;
      _ir(
        e.sessaoExpirada
            ? EtapaSessao.entrar
            : e.chaveInvalida
            ? EtapaSessao.configuracao
            : EtapaSessao.erroConexao,
      );
    }
  }

  /// Pergunta ao servidor se ele tem login (null = não tem ou sem internet).
  Future<ConfigLogin?> _sondarLogin(String s) async {
    try {
      return (await (_criarRepositorio?.call(s, '') ??
                  HttpPjeRepository(ApiClient(servidor: s, chave: '')))
              .saude())
          .login;
    } on ApiException {
      return null; // sem internet: segue com o que tem (modo offline)
    }
  }

  Future<bool> _procurarLogin(String s) async {
    final cfg = await _sondarLogin(s);
    if (cfg != null) await _config.salvarServidor(s);
    return _mostrarEntradaSeTiverLogin(cfg);
  }

  /// Servidor com login: vai para a entrada (a chave antiga, se houver, fica
  /// guardada para importar os perfis depois do login).
  Future<bool> _mostrarEntradaSeTiverLogin(ConfigLogin? cfg) async {
    if (cfg == null) return false;
    _cfgLogin = cfg;
    final seguro = cfg.servidor;
    if (seguro != null && seguro.startsWith('https://') && seguro != servidor) {
      await _config.salvarServidor(ApiClient.normalizarServidor(seguro));
    }
    await _config.salvarLogin(cfg, null);
    _ir(EtapaSessao.entrar);
    return true;
  }

  Future<void> _carregarPerfis([Future<List<Perfil>>? pedido]) async {
    final lista = await (pedido ?? repo.listarPerfis());
    _perfis = lista;
    final conta = _conta;
    final novoModelo = lista.any((p) => p.meu != null);
    // Com login, abre sempre num advogado desta conta. Sem nenhum: "Monitorar
    // advogado". (Servidor antigo: sem a OAB da pessoa, cadastra ou diz
    // qual perfil do escritório é o seu.)
    final semAdvogado = conta == null
        ? lista.isEmpty
        : novoModelo
        ? perfisMonitorados.isEmpty
        : !lista.any((p) => p.id == conta.perfilId);
    if (semAdvogado) {
      _perfil = null;
      _ir(EtapaSessao.novoPerfil);
      return;
    }
    // abre no último advogado escolhido (se ainda puder); senão, com login,
    // na OAB da pessoa
    final salvo = _config.perfilId;
    final padrao = conta?.perfilId;
    final meus = perfisMonitorados;
    _perfil =
        meus.where((p) => p.id == salvo).firstOrNull ??
        meus.where((p) => p.id == padrao).firstOrNull ??
        meus.firstOrNull ??
        lista.first;
    _versaoDados++;
    _ir(EtapaSessao.pronto);
    _preCarregar();
    unawaited(carregarPastas());
    unawaited(lerDiarioSozinho());
  }

  /// "Testar e conectar": valida servidor e chave. Lança [ApiException].
  Future<void> conectar(String servidor, String chave) async {
    final s = ApiClient.normalizarServidor(servidor);
    if (s.isEmpty) {
      throw const ApiException(
        CodigosErro.enderecoInvalido,
        'Informe o endereço do servidor.',
      );
    }
    final novo = _montar(s, chave.trim());
    await novo.saude();
    await novo.listarPerfis(); // valida a chave
    await _config.salvarConexao(s, chave.trim());
    _usar(novo);
    _modoDemo = false;
    _erro = null;
    await _carregarPerfis();
  }

  Future<void> entrarModoDemo() async {
    await _config.salvarModoDemo(true);
    _modoDemo = true;
    _usar(_criarDemo());
    _erro = null;
    await _carregarPerfis();
  }

  void abrirConfiguracao() => _ir(EtapaSessao.configuracao);

  void voltarDaConfiguracao() {
    if (podeVoltarDaConfiguracao) _ir(EtapaSessao.pronto);
  }

  /// Foto do advogado (enviada ou a da conta Google); nula tira.
  Future<void> mudarFotoDoPerfil(Perfil alvo, String? foto) async {
    final p = await repo.mudarFotoDoPerfil(alvo.id, foto);
    _perfis = [for (final x in _perfis) x.id == p.id ? p : x];
    if (_perfil?.id == p.id) _perfil = p;
    notifyListeners();
    // a lista de advogados do escritório mostra a foto também
    if (logado) unawaited(recarregarConta().catchError((_) {}));
  }

  bool get todosOsAdvogados =>
      _todosOsAdvogados && perfisMonitorados.length > 1;

  void verTodosOsAdvogados(bool sim) {
    if (sim == _todosOsAdvogados) return;
    _todosOsAdvogados = sim;
    _versaoDados++;
    notifyListeners();
  }

  /// Nome do advogado de um item da lista "Todos os advogados".
  String? advogadoDoItem(Publicacao p) {
    if (p.perfilId == null || perfisMonitorados.length < 2) return null;
    for (final x in _perfis) {
      if (x.id == p.perfilId) return x.nome;
    }
    return null;
  }

  Future<void> escolherPerfil(Perfil p) async {
    _todosOsAdvogados = false;
    _perfil = p;
    await _config.salvarPerfil(p.id);
    _versaoDados++;
    _pastas = const [];
    _ir(EtapaSessao.pronto);
    _preCarregar();
    unawaited(carregarPastas());
    unawaited(lerDiarioSozinho());
  }

  /// Guarda no aparelho o histórico recente do perfil (para o modo offline).
  void _preCarregar() {
    final r = _repo;
    final p = _perfil;
    if (r is CachePjeRepository && p != null && !r.offline) {
      unawaited(r.preCarregar(p.id));
    }
  }

  Future<Perfil> criarPerfil(PerfilEntrada entrada) async {
    final igual = advogadoRepetido(entrada);
    if (igual != null) {
      throw ApiException(
        'perfil_repetido',
        'Você já monitora ${igual.nome}${igual.oab.isEmpty ? '' : ' (OAB ${igual.oab})'}.',
      );
    }
    final p = await repo.criarPerfil(entrada);
    _perfis = [..._perfis, p];
    // continua no advogado aberto; só abre o novo se for o primeiro
    if (_perfil == null) {
      await escolherPerfil(p);
    } else {
      notifyListeners();
    }
    if (logado) unawaited(recarregarConta().catchError((_) {}));
    return p;
  }

  Future<void> atualizarPerfil(PerfilEntrada entrada) async {
    final igual = advogadoRepetido(entrada, ignorar: perfil.id);
    if (igual != null) {
      throw ApiException(
        'perfil_repetido',
        'Você já monitora ${igual.nome}${igual.oab.isEmpty ? '' : ' (OAB ${igual.oab})'}.',
      );
    }
    final antes = perfil;
    final p = await repo.atualizarPerfil(perfil.id, entrada);
    _perfis = [for (final x in _perfis) x.id == p.id ? p : x];
    _perfil = p;
    notifyListeners();
    // a cor é de cada advogado; o estagiário e o tratamento são da conta
    final mudouAparencia =
        antes.estagiario.icone.id != p.estagiario.icone.id ||
        antes.tratamento != p.tratamento;
    if (logado && mudouAparencia) await _aparenciaParaAConta(p);
  }

  /// Estagiário, cor e doutor/doutora valem para a conta toda: o servidor
  /// copia para todos os advogados dela (os e-mails saem iguais).
  Future<void> _aparenciaParaAConta(Perfil p) async {
    try {
      await contaRepo.atualizar(
        aparencia: {
          'estagiario_icone': p.estagiario.icone.id,
          'tratamento': p.tratamento.name,
        },
      );
    } on ApiException {
      return; // servidor antigo: fica só neste advogado
    }
    _perfis = [
      for (final x in _perfis)
        eMeu(x)
            ? x.copyWith(
                estagiario: x.estagiario.copyWith(icone: p.estagiario.icone),
                tratamento: p.tratamento,
              )
            : x,
    ];
    notifyListeners();
  }

  /// Para de monitorar o advogado aberto e abre outro da conta; se não
  /// sobrar nenhum, vai para "Monitorar advogado".
  Future<void> excluirPerfilAtual() => excluirPerfil(perfil);

  Future<void> excluirPerfil(Perfil alvo) async {
    await repo.excluirPerfil(alvo.id);
    final eraOAberto = _perfil?.id == alvo.id;
    if (eraOAberto) await _config.salvarPerfil(null);
    if (logado) {
      try {
        await recarregarConta();
      } on ApiException {
        // a lista de advogados do escritório só fica desatualizada
      }
    }
    if (eraOAberto) {
      await _carregarPerfis();
    } else {
      _perfis = [
        for (final p in _perfis)
          if (p.id != alvo.id) p,
      ];
      notifyListeners();
    }
  }

  /// Relê contagens (não lidas, total) do perfil atual. Falhas são ignoradas.
  Future<void> atualizarContadores() async {
    final atual = _perfil;
    if (atual == null) return;
    try {
      final p = await repo.obterPerfil(atual.id);
      if (_perfil?.id != p.id) return;
      _perfil = p;
      _perfis = [for (final x in _perfis) x.id == p.id ? p : x];
      notifyListeners();
    } on ApiException {
      // contador é só informativo
    }
  }

  /// Avisa todas as telas que os dados mudaram (e relê contadores).
  Future<void> dadosAlterados() async {
    _versaoDados++;
    notifyListeners();
    await atualizarContadores();
  }

  Future<void> recarregarPerfis() async {
    final lista = await repo.listarPerfis();
    _perfis = lista;
    notifyListeners();
  }
}
