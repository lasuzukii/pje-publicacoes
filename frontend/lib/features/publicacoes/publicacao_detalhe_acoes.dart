part of 'publicacao_detalhe_page.dart';

// Ações do detalhe: alterar, salvar, prazo, anexos, PDF, original, agenda e abrir no tribunal.
// ignore_for_file: invalid_use_of_protected_member

extension _DetalheAcoes on _PublicacaoDetalhePageState {
  void _aplicar(Publicacao nova) {
    widget.aoAlterar?.call(nova);
    _sessao.publicacaoAlterada(nova);
    if (!mounted) return;
    setState(() => _p = nova);
  }

  Future<bool> _alterar({
    bool? lida,
    bool? favorita,
    String? nota,
    bool silencioso = false,
  }) async {
    final id = _perfilId;
    if (id == null) return false;
    final sessao = _sessao;
    try {
      final nova = await sessao.repo.atualizarPublicacao(
        id,
        _p.id,
        lida: lida,
        favorita: favorita,
        nota: nota,
      );
      _aplicar(nova);
      if (!silencioso && mounted && lida != null) {
        mostrarAviso(
          context,
          lida ? 'Marcada como lida.' : 'Marcada como não lida.',
        );
      }
      return true;
    } on ApiException catch (e) {
      if (mounted && !silencioso) mostrarAviso(context, e.mensagem, erro: true);
      return false;
    }
  }

  Future<void> _salvar() async {
    final antes = _p;
    final nova = await abrirFolhaSalvar(context, antes);
    if (nova == null || !mounted) return;
    _aplicar(nova);
    avisarSalva(context, antes, nova);
    _carregarPastas();
  }

  /// Pode definir e confirmar o prazo: a publicação está no perfil.
  /// Também pela publicação de um colega do escritório: o prazo é de todos.
  bool get _podeMudarPrazo =>
      _perfilId != null && (_p.salva || _p.perfisEscritorio.isNotEmpty);

  Future<void> _abrirCalendario(PrazoPublicacao pr, String? meuId) =>
      mostrarCalendarioDoPrazo(
        context,
        prazo: pr,
        contagem: contagemDoPrazo(_p, pr),
        disponibilizacao: _p.dataDisponibilizacao,
        meuId: meuId,
        aoDefinir: _podeMudarPrazo ? _mudarDataDoPrazo : null,
        aoConfirmar: _podeMudarPrazo ? _confirmarPrazo : null,
      );

  /// Guarda a publicação nova e devolve o prazo dela (nulo com erro).
  Future<PrazoPublicacao?> _mudarPrazo(
    Future<Publicacao> Function(int perfilId) mudar,
    String aviso,
  ) async {
    final id = _perfilId;
    if (id == null) return null;
    try {
      final p = await mudar(id);
      if (!mounted) return null;
      setState(() => _p = p);
      widget.aoAlterar?.call(p);
      _sessao.publicacaoAlterada(p);
      mostrarAviso(context, aviso);
      return prazoDe(p);
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
      return null;
    }
  }

  Future<PrazoPublicacao?> _mudarDataDoPrazo(DateTime? data) => _mudarPrazo(
    (id) => _sessao.repo.editarDataDoPrazo(id, _p.id, data),
    data == null
        ? 'Voltei para a data calculada.'
        : 'Prazo definido: ${dataCurta(data)}.',
  );

  Future<PrazoPublicacao?> _confirmarPrazo(bool confirmado) => _mudarPrazo(
    (id) => _sessao.repo.confirmarPrazo(id, _p.id, confirmado),
    confirmado ? 'Prazo confirmado.' : 'Confirmação desfeita.',
  );

  /// Situação, DataJud, cliente e advogados acompanhados: o que os PDFs e o
  /// evento do Google Agenda repetem da ficha.
  ExtrasProcesso _extras() => ExtrasProcesso(
    situacao: _situacao,
    datajud: _datajud,
    clientes: [
      for (final c in _clientes ?? const <ClienteAcompanhado>[])
        if (c.aparecemEm(_p)) c.nome,
    ],
    monitorados: _sessao.perfis,
  );

  Future<void> _baixarPdf({bool baixar = false}) {
    final id = _perfilId;
    final repo = _sessao.repo;
    return ExportadorPdf.de(context).publicacao(
      context,
      _p,
      baixar: baixar,
      extras: _extras(),
      baixarOriginal: _sessao.baixarOriginal,
      baixarAnexo: id == null
          ? null
          : (p, a) => repo.baixarAnexo(id, p.id, a.id),
    );
  }

  Future<void> _abrirAnexo(Anexo a) async {
    final id = _perfilId;
    if (id == null) return;
    final exportador = ExportadorPdf.de(context);
    mostrarAviso(context, 'Baixando "${a.nome}"...');
    try {
      final bytes = await _sessao.repo.baixarAnexo(id, _p.id, a.id);
      if (!mounted) return;
      await exportador.arquivo(context, bytes, a.nome, tipo: a.tipo);
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _excluirAnexo(Anexo a) async {
    final id = _perfilId;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tirar "${a.nome}"?'),
        content: const Text('O arquivo sai desta anotação.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('anexo-confirmar-excluir'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Tirar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _sessao.repo.excluirAnexo(id, _p.id, a.id);
      _aplicar(await _sessao.repo.obterPublicacao(id, _p.id));
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  void _compartilhar() => abrirExportar(
    context,
    _p,
    gerarPdf: _baixarPdf,
    podeCompartilharPdf: ExportadorPdf.de(context).podeCompartilhar,
    baixarOriginal: _perfilId == null ? null : _baixarOriginal,
    imprimir: () {
      final id = _perfilId;
      final repo = _sessao.repo;
      return ExportadorPdf.de(context).imprimir(
        context,
        _p,
        extras: _extras(),
        baixarOriginal: _sessao.baixarOriginal,
        baixarAnexo: id == null
            ? null
            : (p, a) => repo.baixarAnexo(id, p.id, a.id),
      );
    },
  );

  /// PDF oficial da comunicação (o mesmo que vai na pasta `originais/` do
  /// ZIP). Precisa de internet na 1ª vez; depois o servidor guarda.
  Future<void> _baixarOriginal() async {
    final id = _perfilId;
    if (id == null) return;
    final exportador = ExportadorPdf.de(context);
    mostrarAviso(context, 'Baixando o documento original...');
    try {
      final bytes = await _sessao.repo.baixarOriginal(id, _p.id);
      if (!mounted) return;
      await exportador.baixar(
        context,
        bytes,
        nomeArquivoOriginal(_p),
        tipo: 'application/pdf',
      );
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  /// Busca o original uma vez só; se der erro, a próxima tentativa busca de
  /// novo.
  Future<Uint8List> _carregarOriginal() {
    final id = _perfilId;
    if (id == null) {
      return Future.error(
        const ApiException('', 'Entre num perfil para ver o original.'),
      );
    }
    final pubId = _p.id;
    final f = _originais[pubId] ??= _sessao.repo.baixarOriginal(id, pubId);
    f.catchError((Object _) {
      if (identical(_originais[pubId], f)) _originais.remove(pubId);
      return Uint8List(0);
    });
    return f;
  }

  Future<void> _copiarProcesso() async {
    await Clipboard.setData(ClipboardData(text: _p.processo));
    if (mounted) mostrarAviso(context, 'Número do processo copiado, chefe.');
  }

  /// Abre o Google Agenda com o evento já preenchido (core/agenda.dart).
  Future<void> _adicionarNaAgenda(PrazoPublicacao pr) async {
    final ok = await launchUrl(
      linkGoogleAgenda(_p, pr, _extras()),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      mostrarAviso(
        context,
        'Não consegui abrir o Google Agenda, chefe.',
        erro: true,
      );
    }
  }

  /// Abre a consulta do processo no site do tribunal e copia o número
  /// (core/consulta_processo.dart). A cópia começa antes de abrir a aba:
  /// no navegador, a página perde o foco e a cópia falharia depois.
  Future<void> _abrirNoTribunal(ConsultaProcesso c) async {
    final copia = Clipboard.setData(ClipboardData(text: _p.processo));
    final ok = await launchUrl(
      c.endereco,
      mode: LaunchMode.externalApplication,
    );
    try {
      await copia;
    } catch (_) {}
    if (!mounted) return;
    if (!ok) {
      mostrarAviso(
        context,
        'Não consegui abrir o site do tribunal, chefe. O número foi copiado.',
        erro: true,
      );
      return;
    }
    mostrarAviso(context, switch (c.modo) {
      ModoConsulta.direta => 'Abrindo o processo no site do tribunal, chefe.',
      ModoConsulta.preenchida =>
        'Número já preenchido no site. Só falta clicar em Consultar, chefe.',
      ModoConsulta.colar =>
        'Número copiado. No site, cole no campo do processo e pesquise, chefe.',
    });
  }

  Future<void> _abrirNoPje() async {
    final uri = Uri.tryParse(_p.link);
    final ok =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      mostrarAviso(context, 'Não consegui abrir o site, chefe.', erro: true);
    }
  }
}
