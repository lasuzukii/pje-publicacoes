part of 'publicacao_detalhe_page.dart';

// Carregamento (pastas, acompanhamento, situação, DataJud) e seção Cliente do detalhe.
// ignore_for_file: invalid_use_of_protected_member

extension _DetalheDados on _PublicacaoDetalhePageState {
  Future<void> _carregarPastas() async {
    final id = _perfilId;
    if (id == null) return;
    try {
      final l = await _sessao.repo.listarPastas(id);
      if (mounted) setState(() => _pastas = l);
    } catch (_) {}
  }

  Future<void> _carregarAcompanhamento() async {
    final id = _perfilId;
    if (id == null) return;
    try {
      final r = await Future.wait([
        _sessao.repo.listarProcessos(id),
        _sessao.repo.listarClientes(id),
      ]);
      if (!mounted) return;
      setState(() {
        _processos = {
          for (final x in r[0] as List<ProcessoAcompanhado>)
            x.numeroProcesso: x,
        };
        _clientes = r[1] as List<ClienteAcompanhado>;
      });
    } catch (_) {}
  }

  Future<void> _carregarSituacao() async {
    final id = _perfilId;
    if (id == null || somenteDigitos(_p.numeroProcesso).length != 20) return;
    try {
      final s = await _sessao.repo.situacaoDoProcesso(id, _p.numeroProcesso);
      if (mounted) setState(() => _situacao = s);
    } catch (_) {}
  }

  Future<void> _carregarDatajud() async {
    final numero = somenteDigitos(_p.numeroProcesso);
    if (numero.length != 20) return;
    _limiteDatajud ??= DateTime.now().add(const Duration(minutes: 2));
    if (mounted) setState(() => _consultandoDatajud = true);
    ProcessoDatajud? d;
    try {
      d = await _sessao.repo.processoNoDatajud(numero);
    } catch (_) {}
    if (!mounted) return;
    final continuar =
        d != null && d.buscando && DateTime.now().isBefore(_limiteDatajud!);
    setState(() {
      if (d != null && d.ok) _datajud = d;
      _consultandoDatajud = continuar;
    });
    if (continuar) {
      _esperaDatajud?.cancel();
      _esperaDatajud = Timer(const Duration(seconds: 5), _carregarDatajud);
    }
  }

  Future<void> _editarSituacao() async {
    final id = _perfilId;
    final atual = _situacao;
    if (id == null || atual == null) return;
    final nova = await editarSituacao(context, atual);
    if (nova == null || !mounted) return;
    try {
      final s = await _sessao.repo.definirSituacao(id, nova);
      if (mounted) setState(() => _situacao = s);
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  bool get _acompanhandoProcesso =>
      _processos?.containsKey(_p.numeroProcesso) ?? false;

  /// Abre o processo acompanhado com todas as suas publicações (o mesmo que
  /// tocar nele em Salvas > Processos).
  void _abrirProcesso() {
    final id = _perfilId;
    final x = _processos?[_p.numeroProcesso];
    if (id == null || x == null) return;
    abrirProcesso(context, id, x);
  }

  Future<void> _alternarProcesso() async {
    final id = _perfilId;
    if (id == null) return;
    if (_acompanhandoProcesso) {
      if (await deixarDeAcompanharProcesso(context, id, _p.numeroProcesso)) {
        setState(
          () => _processos = {..._processos!}..remove(_p.numeroProcesso),
        );
      }
    } else if (await acompanharProcesso(context, id, _p.numeroProcesso)
        case final x?) {
      setState(() => _processos = {...?_processos, _p.numeroProcesso: x});
    }
  }

  /// Cliente acompanhado que aparece entre as partes desta publicação.
  ClienteAcompanhado? _clienteDe(String nomeParte) {
    final n = ClienteAcompanhado.normalizarNome(nomeParte);
    for (final c in _clientes ?? const <ClienteAcompanhado>[]) {
      if (n.contains(ClienteAcompanhado.normalizarNome(c.nome))) return c;
    }
    return null;
  }

  Future<void> _acompanharCliente(String nome) async {
    final id = _perfilId;
    if (id == null || _acompanhandoCliente != null) return;
    setState(() => _acompanhandoCliente = nome);
    ClienteAcompanhado? c;
    try {
      c = await acompanharCliente(context, id, nome);
    } finally {
      if (mounted) setState(() => _acompanhandoCliente = null);
    }
    if (c != null && mounted) {
      final novo = c;
      setState(
        () => _clientes = [
          for (final x in _clientes ?? const <ClienteAcompanhado>[])
            if (x.id != novo.id) x,
          novo,
        ],
      );
    }
  }

  Future<void> _outroCliente() async {
    final nome = await pedirTexto(
      context,
      titulo: 'Acompanhar cliente',
      rotulo: 'Nome do cliente',
      dica: 'Como aparece no processo',
      chave: const Key('nome-cliente'),
    );
    if (nome != null && nome.isNotEmpty && mounted) {
      await _acompanharCliente(nome);
    }
  }

  /// Seção "Cliente": quem é o cliente nesta publicação e acompanhar.
  List<Widget> _secaoCliente(ThemeData tema, bool offline) {
    final id = _perfilId;
    final p = _p;
    final acompanhados = [
      for (final c in _clientes ?? const <ClienteAcompanhado>[])
        if (c.aparecemEm(p)) c,
    ];
    return [
      if (acompanhados.isNotEmpty) ...[
        for (final c in acompanhados)
          ListTile(
            key: ValueKey('cliente-acompanhado-${c.id}'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.person, color: tema.colorScheme.primary),
            title: Text(c.nome),
            subtitle: Text(
              'Cliente acompanhado · '
              '${plural(c.processos.length, 'processo', 'processos')}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: id == null ? null : () => abrirCliente(context, id, c),
          ),
        const Divider(height: 8),
      ] else
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 4),
          child: Text(
            'Quem é o seu cliente aqui? Acompanhe para ver todos os '
            'processos dele em Salvas > Clientes.',
            style: tema.textTheme.bodyMedium,
          ),
        ),
      for (final d in p.destinatarios)
        if (_clienteDe(d.nome) == null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nomeProprio(d.nome),
                        style: tema.textTheme.bodyLarge,
                      ),
                      if (d.poloDescricao.isNotEmpty)
                        Text(
                          d.poloDescricao,
                          style: tema.textTheme.bodySmall?.copyWith(
                            color: tema.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: ValueKey('acompanhar-cliente-${d.nome}'),
                  onPressed:
                      offline || id == null || _acompanhandoCliente != null
                      ? null
                      : () => _acompanharCliente(nomeProprio(d.nome)),
                  icon: _acompanhandoCliente == nomeProprio(d.nome)
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.person_add_alt_outlined, size: 18),
                  label: Text(
                    _acompanhandoCliente == nomeProprio(d.nome)
                        ? 'Buscando…'
                        : 'Acompanhar',
                  ),
                ),
              ],
            ),
          ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('acompanhar-outro-cliente'),
          onPressed: offline || id == null || _acompanhandoCliente != null
              ? null
              : _outroCliente,
          icon:
              _acompanhandoCliente != null &&
                  !p.destinatarios.any(
                    (d) => nomeProprio(d.nome) == _acompanhandoCliente,
                  )
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Outro nome'),
        ),
      ),
    ];
  }
}
