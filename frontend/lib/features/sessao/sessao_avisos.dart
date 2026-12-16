part of 'sessao_controller.dart';

// Notificações, pedidos entre telas, estagiário e fundo da abertura.
// ignore_for_file: invalid_use_of_protected_member

extension SessaoAvisos on SessaoController {
  // ------------------------------------------------------- notificações

  /// Menções com @ ainda não vistas (selo da aba Notificações).
  /// Busca o documento original de uma publicação pelo perfil atual (para
  /// os PDFs); null sem perfil.
  Future<Uint8List> Function(Publicacao)? get baixarOriginal {
    final id = perfilOuNulo?.id;
    if (id == null) return null;
    return (p) => repo.baixarOriginal(id, p.id);
  }

  int get notificacoesNaoLidas => _naoLidasNotificacoes;

  int get versaoNotificacoes => _versaoNotificacoes;

  /// Relê quantas notificações faltam ver (o app chama ao trocar de aba e ao
  /// voltar para a frente). Falhas são ignoradas.
  Future<void> atualizarNotificacoes() async {
    final r = _contaRepo;
    if (r == null || offline) return;
    try {
      final pag = await r.listarNotificacoes();
      definirNotificacoesNaoLidas(pag.naoLidas);
    } on ApiException {
      // só informativo
    }
  }

  void definirNotificacoesNaoLidas(int n) {
    if (n == _naoLidasNotificacoes) return;
    if (n > _naoLidasNotificacoes) _versaoNotificacoes++;
    _naoLidasNotificacoes = n;
    notifyListeners();
  }

  int get pedidoConfiguracoes => _pedidoConfiguracoes;

  void pedirConfiguracoes() {
    _pedidoConfiguracoes++;
    notifyListeners();
  }

  int get pedidoBusca => _pedidoBusca;

  void pedirBuscaNoPje(String termo) {
    _buscaPendente = termo.trim();
    _pedidoBusca++;
    notifyListeners();
  }

  /// A aba de busca pega o termo pedido (uma vez só).
  String? pegarBuscaPendente() {
    final t = _buscaPendente;
    _buscaPendente = null;
    return t;
  }

  /// Advogado novo: o mesmo estagiário da conta, numa cor que nenhum outro
  /// advogado dela usa (a cor mostra que trocou de advogado).
  Estagiario estagiarioParaNovoAdvogado() {
    final base = _perfil?.estagiario ?? Estagiario.padrao;
    final usadas = {
      for (final p in perfisMonitorados) p.estagiario.corPrincipal,
    };
    final livre = CorEstagiario.todas.where((c) => !usadas.contains(c));
    return base.copyWith(
      corPrincipal: livre.isEmpty ? base.corPrincipal : livre.first,
    );
  }

  /// Estagiário do perfil atual (define cor e voz do app).
  Estagiario get estagiario => _perfil?.estagiario ?? Estagiario.padrao;

  /// Fundo da abertura animada: o do tema do último estagiário aberto neste
  /// aparelho (guardado, porque o perfil só chega do servidor depois).
  Color fundoAbertura({required bool escuro}) {
    final salvo = escuro
        ? _config.fundoAberturaEscuro
        : _config.fundoAberturaClaro;
    final cor = corDeHex(salvo);
    if (cor != null) return cor;
    final t = escuro ? temaEscuro() : temaClaro();
    return t.scaffoldBackgroundColor;
  }

  void _lembrarFundoAbertura() {
    final p = _perfil;
    if (p == null || p.estagiario.corPrincipal.id == _corAberturaSalva) return;
    _corAberturaSalva = p.estagiario.corPrincipal.id;
    unawaited(
      _config.salvarFundosAbertura(
        hexDeCor(temaClaro(p.estagiario).scaffoldBackgroundColor),
        hexDeCor(temaEscuro(p.estagiario).scaffoldBackgroundColor),
      ),
    );
  }

  /// Salva o estagiário (desenho e cor) do perfil atual no servidor.
  Future<void> escolherEstagiario(Estagiario e) async {
    final p = perfil;
    await atualizarPerfil(
      PerfilEntrada(
        nome: p.nome,
        oabNumero: p.oabNumero,
        oabUf: p.oabUf,
        email: p.email,
        receberEmail: p.receberEmail,
        estagiario: e,
        resumoHora: p.resumoHora,
        tratamento: p.tratamento,
      ),
    );
  }
}
