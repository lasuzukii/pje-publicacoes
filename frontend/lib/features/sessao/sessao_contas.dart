part of 'sessao_controller.dart';

// Login, contas guardadas no aparelho, escritórios e sair.
// ignore_for_file: invalid_use_of_protected_member

extension SessaoContas on SessaoController {
  // ---------------------------------------------------------------- login

  /// Servidor com login (Google ou e-mail): mostra a tela de entrada.
  bool get loginDisponivel => _cfgLogin != null;

  /// Pessoa logada (null no acesso só com chave ou no modo demonstração).
  Conta? get conta => _conta;
  bool get logado => _conta != null;
  ContaRepository get contaRepo => _contaRepo!;

  /// Entrega o token para o [ApiClient], renovando quando vence.
  Future<String?> _fonteToken({bool renovar = false}) async {
    final t = _tokens;
    final cfg = _cfgLogin;
    if (t == null || cfg == null) return null;
    if (!renovar && !t.vencido) return t.idToken;
    return _renovando ??= () async {
      try {
        final novo = await _login.renovar(cfg, t);
        _tokens = novo;
        await _config.salvarLogin(cfg, novo);
        return novo.idToken;
      } on ApiException catch (e) {
        if (e.sessaoExpirada) {
          scheduleMicrotask(() => _sessaoTerminou(e));
        }
        rethrow;
      } finally {
        _renovando = null;
      }
    }();
  }

  Future<void> _sessaoTerminou(ApiException e) async {
    _tokens = null;
    _conta = null;
    await _config.salvarLogin(_cfgLogin, null);
    _erro = e;
    _ir(EtapaSessao.entrar);
  }

  /// "Entrar com Google" / "Entrar com e-mail". Lança [LoginCancelado] ou
  /// [ApiException].
  Future<void> entrar(ProvedorLogin provedor) async {
    final cfg = _cfgLogin;
    if (cfg == null) {
      throw const ApiException(
        CodigosErro.erroServidor,
        'Este servidor ainda não tem login. Use a chave de acesso.',
      );
    }
    final t = await _login.entrar(cfg, provedor);
    await _abrirComTokens(t);
  }

  /// Abre a conta destes tokens (login novo ou troca de conta).
  Future<void> _abrirComTokens(Tokens t, {int? perfilId}) async {
    _tokens = t;
    _conta = null;
    _contaRepo = null;
    _perfil = null;
    _perfis = const [];
    _pastas = const [];
    _naoLidasNotificacoes = 0;
    await _config.salvarLogin(_cfgLogin, t);
    await _config.salvarPerfil(perfilId);
    _erro = null;
    _ir(EtapaSessao.iniciando);
    try {
      await _abrirConta();
      // a conta aberta não fica na lista das outras
      final id = _conta?.id;
      final outras = _config.outrasContas;
      if (outras.any((m) => _idDaGuardada(m) == id)) {
        await _config.salvarOutrasContas([
          for (final m in outras)
            if (_idDaGuardada(m) != id) m,
        ]);
      }
      await _carregarPerfis();
    } on ApiException catch (e) {
      _erro = e;
      _ir(e.sessaoExpirada ? EtapaSessao.entrar : EtapaSessao.erroConexao);
    }
  }

  // ------------------------------------------- várias contas no aparelho

  static String? _idDaGuardada(Map<String, dynamic> m) =>
      (m['conta'] as Map?)?['id'] as String?;

  /// Outras contas que entraram neste aparelho (troca rápida, cada pessoa
  /// com o seu e-mail).
  List<Conta> get outrasContas => [
    for (final m in _config.outrasContas)
      if (m['conta'] case final Map<String, dynamic> c) Conta.fromJson(c),
  ];

  /// Guarda a conta aberta na lista das outras (antes de trocar).
  Future<void> _guardarContaAtual() async {
    final conta = _conta;
    final t = _tokens;
    if (conta == null || t == null) return;
    await _config.salvarOutrasContas([
      for (final m in _config.outrasContas)
        if (_idDaGuardada(m) != conta.id) m,
      {'tokens': t.toJson(), 'conta': conta.toJson(), 'perfil_id': _perfil?.id},
    ]);
  }

  /// "Entrar com outra conta": a atual continua guardada para trocar depois.
  /// Lança [LoginCancelado] (nada muda) ou [ApiException].
  Future<void> entrarComOutraConta(ProvedorLogin provedor) async {
    final cfg = _cfgLogin;
    if (cfg == null) {
      throw const ApiException(
        CodigosErro.erroServidor,
        'Este servidor ainda não tem login.',
      );
    }
    final t = await _login.entrar(cfg, provedor, outraConta: true);
    await _guardarContaAtual();
    await _abrirComTokens(t);
  }

  /// Troca para outra conta já guardada neste aparelho.
  Future<void> trocarConta(String contaId) async {
    final guardada = _config.outrasContas
        .where((m) => _idDaGuardada(m) == contaId)
        .firstOrNull;
    final t = Tokens.fromJson(guardada?['tokens']);
    if (guardada == null || t == null) return;
    await _guardarContaAtual();
    await _abrirComTokens(
      t,
      perfilId: (guardada['perfil_id'] as num?)?.toInt(),
    );
  }

  /// Lê a conta, importa os perfis antigos (se o aparelho tinha a chave) e
  /// monta o repositório desta pessoa.
  Future<void> _abrirConta() async {
    final s = servidor;
    final chave = _config.chave;
    final repoConta = _criarConta(s, chave, _fonteToken);
    Conta conta;
    try {
      conta = await repoConta.obter();
    } on ApiException catch (e) {
      final guardada = _config.contaGuardada;
      if (!e.faltaDeConexao || guardada == null) rethrow;
      // sem internet: abre com a cópia guardada no aparelho
      _conta = Conta.fromJson(guardada);
      _contaRepo = _criarConta(s, '', _fonteToken);
      _modoDemo = false;
      _usar(_montar(s, ''));
      return;
    }
    if (chave.isNotEmpty && conta.dono) {
      try {
        await repoConta.importarPerfisAntigos();
      } on ApiException catch (e) {
        if (e.faltaDeConexao) rethrow;
        // chave antiga errada: segue sem importar
      }
      await _config.apagarChave();
      conta = await repoConta.obter();
    }
    _conta = conta;
    _naoLidasNotificacoes = conta.notificacoesNaoLidas;
    await _config.salvarConta(conta.toJson());
    _contaRepo = _criarConta(s, '', _fonteToken);
    _modoDemo = false;
    _usar(_montar(s, ''));
  }

  /// Relê a conta (depois de convidar, entrar num escritório etc.).
  Future<void> recarregarConta() async {
    final r = _contaRepo;
    if (r == null) return;
    _conta = await r.obter();
    _naoLidasNotificacoes = _conta!.notificacoesNaoLidas;
    await _config.salvarConta(_conta!.toJson());
    notifyListeners();
  }

  /// Troca a conta exibida (resposta de uma rota de `/api/conta`).
  void definirConta(Conta c) {
    _conta = c;
    unawaited(_config.salvarConta(c.toJson()));
    notifyListeners();
  }

  /// Entrou num escritório: os perfis mudam.
  Future<void> contaMudouDeEscritorio(Conta c) async {
    _conta = c;
    // o advogado aberto continua o mesmo (os advogados são da conta)
    await _config.salvarPerfil(_perfil?.id);
    _usar(_montar(servidor, ''));
    await _carregarPerfis();
  }

  /// Abre outro dos escritórios da pessoa (perfis e colegas de lá).
  Future<void> abrirEscritorio(int id) async {
    final r = _contaRepo;
    if (r == null || _conta?.escritorio.id == id) return;
    await contaMudouDeEscritorio(await r.abrirEscritorio(id));
  }

  /// Cria um escritório (a conta individual vira ele) e abre.
  Future<void> criarEscritorio(String nome) async {
    final r = _contaRepo;
    if (r == null) return;
    final antes = _conta?.escritorio.id;
    final c = await r.criarEscritorio(nome);
    if (c.escritorio.id == antes) {
      definirConta(c);
    } else {
      await contaMudouDeEscritorio(c);
    }
  }

  /// Sai da conta neste aparelho e volta para a tela de entrada.
  Future<void> sair() async {
    final cfg = _cfgLogin;
    final t = _tokens;
    _tokens = null;
    _conta = null;
    _contaRepo = null;
    _naoLidasNotificacoes = 0;
    _perfil = null;
    _perfis = const [];
    _pastas = const [];
    await _config.salvarLogin(cfg, null);
    await _config.salvarConta(null);
    await _config.salvarPerfil(null);
    _erro = null;
    if (cfg != null && t != null) unawaited(_login.sair(cfg, t));
    // Outras pessoas deste aparelho: a tela de entrada pergunta "Quem está
    // usando?" (não abre a conta de ninguém sozinha).
    _ir(EtapaSessao.entrar);
  }

  /// "Usar chave de acesso": abre a configuração antiga (servidor + chave).
  void usarChaveDeAcesso() => _ir(EtapaSessao.configuracao);
}
