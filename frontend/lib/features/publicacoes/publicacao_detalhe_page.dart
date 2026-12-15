import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/agenda.dart';
import '../../core/ajudas.dart';
import '../../core/consulta_processo.dart';
import '../../shared/widgets/ajuda.dart';
import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/formatos.dart';
import '../../core/prazo_para.dart';
import '../../core/prazos.dart';
import '../../core/tema.dart';
import '../../core/texto.dart';
import '../../core/voz.dart';
import '../../data/models/acompanhamento.dart';
import '../../data/models/pasta.dart';
import '../../data/models/publicacao.dart';
import '../../shared/painel_detalhe.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/publicacao_card.dart';
import '../../shared/widgets/salvar.dart';
import '../exportar/exportador_pdf.dart';
import '../salvas/acompanhamento.dart';
import '../sessao/sessao_controller.dart';
import 'anotacoes_painel.dart';
import 'calendario_prazo.dart';
import 'detalhe_widgets.dart';
import 'encaminhar.dart';
import 'prazo_para_painel.dart';
import 'visualizacao_original.dart';

export 'anexos.dart'
    show ArquivoEscolhido, escolherArquivoParaAnexar, tipoDoArquivo;

/// Abre o detalhe. [aoAlterar] recebe a publicação sempre que ela mudar
/// (lida, favorita, nota, salva), para a lista de origem se atualizar.
/// No computador, dentro de uma [ListaComDetalhe], abre no painel ao lado.
Future<void> abrirDetalhe(
  BuildContext context,
  Publicacao p, {
  ValueChanged<Publicacao>? aoAlterar,
  int? anotacao,
}) async {
  final painel = PainelDetalhe.ativo(context);
  if (painel != null) {
    painel.abrir(p, aoAlterar, anotacao: anotacao);
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PublicacaoDetalhePage(
        publicacao: p,
        aoAlterar: aoAlterar,
        anotacaoEmDestaque: anotacao,
      ),
    ),
  );
}

class PublicacaoDetalhePage extends StatefulWidget {
  const PublicacaoDetalhePage({
    super.key,
    required this.publicacao,
    this.aoAlterar,
    this.embutido = false,
    this.anotacaoEmDestaque,
  });

  /// Abre já na aba de anotações, mostrando esta (vindo de uma notificação).
  final int? anotacaoEmDestaque;

  final Publicacao publicacao;
  final ValueChanged<Publicacao>? aoAlterar;

  /// Mostrada no painel ao lado da lista (computador): sem botão voltar.
  final bool embutido;

  @override
  State<PublicacaoDetalhePage> createState() => _PublicacaoDetalhePageState();
}

class _PublicacaoDetalhePageState extends State<PublicacaoDetalhePage>
    with SingleTickerProviderStateMixin {
  late Publicacao _p = widget.publicacao;
  List<Pasta> _pastas = const [];
  final _scaffold = GlobalKey<ScaffoldState>();

  late final SessaoController _sessao = context.read<SessaoController>();

  /// Abas "Publicação" e "Documento original"; o app lembra a última aberta.
  late final TabController _abas = TabController(
    length: 2,
    vsync: this,
    initialIndex: _sessao.verOriginal ? 1 : 0,
  )..addListener(() => _sessao.verOriginal = _abas.index == 1);

  /// Na lista "Todos os advogados" o item diz de qual advogado é.
  int? get _perfilId => widget.publicacao.perfilId ?? _sessao.perfilOuNulo?.id;

  Future<void> _carregarPastas() async {
    final id = _perfilId;
    if (id == null) return;
    try {
      final l = await _sessao.repo.listarPastas(id);
      if (mounted) setState(() => _pastas = l);
    } catch (_) {}
  }

  /// Processos (só dígitos) e clientes que o advogado acompanha; nulo
  /// enquanto carrega (ou servidor antigo, sem a função).
  Map<String, ProcessoAcompanhado>? _processos;
  List<ClienteAcompanhado>? _clientes;

  /// Cliente sendo acompanhado agora. Na primeira vez o servidor procura os
  /// processos dele no Diário, o que leva alguns segundos: o botão mostra
  /// que está trabalhando e não aceita um segundo toque.
  String? _acompanhandoCliente;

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _carregarPastas();
      _carregarAcompanhamento();
      if (widget.anotacaoEmDestaque != null) _abrirAnotacoes();
    });
    // Abrir = ler. Marca como lida em segundo plano.
    if (_p.salva && !_p.lida) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _alterar(lida: true, silencioso: true);
      });
    }
  }

  @override
  void dispose() {
    _abas.dispose();
    super.dispose();
  }

  void _abrirAnotacoes() => _scaffold.currentState?.openEndDrawer();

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

  Future<void> _baixarPdf({bool baixar = false}) {
    final id = _perfilId;
    final repo = _sessao.repo;
    return ExportadorPdf.de(context).publicacao(
      context,
      _p,
      baixar: baixar,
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

  final _originais = <int, Future<Uint8List>>{};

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
      linkGoogleAgenda(_p, pr),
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

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final fixas = CoresFixas.de(context);
    final p = _p;
    final temPerfil = _perfilId != null;
    final destaque = encontrarDestaque(p.texto);
    final consulta = consultaDoProcesso(
      tribunal: p.tribunal,
      numero: p.numeroProcesso.isNotEmpty ? p.numeroProcesso : p.processo,
      link: p.link,
    );
    final meuId = context.watch<SessaoController>().conta?.eu.id;
    final estagiario = context.watch<SessaoController>().estagiario;

    return Scaffold(
      key: _scaffold,
      endDrawer: temPerfil
          ? Drawer(
              key: const Key('anotacoes-aba'),
              width: math.min(460, MediaQuery.sizeOf(context).width * .92),
              child: PainelAnotacoes(
                publicacao: p,
                destaque: widget.anotacaoEmDestaque,
                aoAlterar: _aplicar,
                aoAbrirAnexo: _abrirAnexo,
                aoExcluirAnexo: _excluirAnexo,
              ),
            )
          : null,
      // O Scaffold não abre a aba sozinho pelo ícone de menu.
      endDrawerEnableOpenDragGesture: false,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embutido,
        title: const Text('Publicação'),
        // Como na aba Escritório: à esquerda os dados e o texto, à direita o
        // documento oficial. Sem perfil não há original: só os dados.
        bottom: temPerfil
            ? TabBar(
                controller: _abas,
                tabs: const [
                  Tab(key: Key('detalhe-aba-publicacao'), text: 'Publicação'),
                  Tab(
                    key: Key('detalhe-aba-original'),
                    text: 'Documento original',
                  ),
                ],
              )
            : null,
        actions: [
          // "Marcar como não lida" à esquerda; Anotações sempre na ponta
          // direita (abre a aba de anotações).
          if (p.salva)
            IconButton(
              key: const Key('detalhe-nao-lida'),
              tooltip: p.lida ? 'Marcar como não lida' : 'Marcar como lida',
              icon: Icon(
                p.lida
                    ? Icons.mark_email_unread_outlined
                    : Icons.mark_email_read_outlined,
              ),
              onPressed: () => _alterar(lida: !p.lida),
            ),
          if (!widget.embutido) const BotaoAjuda(falas: Ajudas.detalhe),
          if (temPerfil)
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 8),
              child: TextButton.icon(
                key: const Key('detalhe-anotacoes'),
                onPressed: _abrirAnotacoes,
                icon: Badge(
                  isLabelVisible: p.anotacoes.isNotEmpty,
                  label: Text('${p.anotacoes.length}'),
                  child: const Icon(Icons.edit_note),
                ),
                label: const Text('Anotações'),
              ),
            ),
        ],
      ),
      bottomNavigationBar: BarraAcoesDetalhe(
        aoCompartilhar: _compartilhar,
        aoAbrir: p.link.isEmpty ? null : _abrirNoPje,
        aoSalvar: temPerfil ? _salvar : null,
        salva: p.favorita,
      ),
      body: LarguraLimitada(
        // Ocupa o painel todo; sozinha na tela larga, fica legível.
        largura: widget.embutido ? double.infinity : 1100,
        child: Builder(
          builder: (context) {
            final dados = ListView(
              key: const Key('detalhe-dados'),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Text(
                  p.tipoDocumento.isEmpty ? p.categoria.nome : p.tipoDocumento,
                  style: tema.textTheme.headlineSmall,
                ),
                if (p.classe.isNotEmpty)
                  Text(
                    p.classe,
                    style: tema.textTheme.titleSmall?.copyWith(
                      color: cores.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    EtiquetaCategoria(p.categoria, grande: true),
                    EtiquetaDetalhe(
                      p.tribunal,
                      fundo: cores.primaryContainer,
                      frente: cores.onPrimaryContainer,
                    ),
                    EtiquetaDetalhe(dataCurta(p.dataDisponibilizacao)),
                    if (p.salva) EtiquetaDetalhe(p.lida ? 'Lida' : 'Não lida'),
                    if (context.watch<SessaoController>().advogadosDaPublicacao(
                          p,
                        )
                        case final adv when adv.rotulo.isNotEmpty)
                      Tooltip(
                        message: adv.nomes.join('\n'),
                        child: EtiquetaDetalhe(
                          adv.rotulo,
                          fundo: cores.secondaryContainer,
                          frente: cores.onSecondaryContainer,
                        ),
                      ),
                    for (final x in _pastas.where(
                      (x) => p.pastas.contains(x.id),
                    ))
                      EtiquetaPasta(x),
                  ],
                ),
                if (destaque != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    key: const Key('detalhe-destaque'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: estagiario.cor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RostoEstagiario(estagiario, tamanho: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                destaque.rotulo,
                                style: tema.textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (prazoDe(p) case final pr?
                                  when !pr.audiencia) ...[
                                const SizedBox(height: 2),
                                _ComHistorico(
                                  historico: historicoDoPrazo(pr, meuId),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              pr.editada
                                                  ? 'Vence em ${dataCurta(pr.data)} '
                                                        '(definido por '
                                                        '${quemFez(pr.definidoPor, meuId)}).'
                                                  : pr.estimada &&
                                                        !pr.confirmado
                                                  ? 'Vence por volta de '
                                                        '${dataCurta(pr.data)}'
                                                        '${pr.emDobro ? ' (prazo em dobro)' : ''}.'
                                                  : 'Vence em ${dataCurta(pr.data)}'
                                                        '${pr.emDobro ? ' (prazo em dobro)' : ''}.',
                                              key: const Key(
                                                'detalhe-prazo-data',
                                              ),
                                              style: tema.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    color: Colors.white,
                                                  ),
                                            ),
                                          ),
                                          if (pr.confirmado) ...[
                                            const SizedBox(width: 6),
                                            BolinhaConfirmado(
                                              tamanho: 12,
                                              mensagem: historicoDoPrazo(
                                                pr,
                                                meuId,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (pr.confirmado)
                                        Text(
                                          'Confirmado por '
                                          '${quemFez(pr.confirmadoPor, meuId)}.',
                                          key: const Key(
                                            'detalhe-prazo-confirmado',
                                          ),
                                          style: tema.textTheme.bodySmall
                                              ?.copyWith(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _ComoContei(
                                  aoTocar: () => _abrirCalendario(pr, meuId),
                                ),
                                if (_podeMudarPrazo) ...[
                                  const SizedBox(height: 6),
                                  BotaoConfirmarPrazo(
                                    confirmado: pr.confirmado,
                                    sobreCor: true,
                                    aoTocar: () =>
                                        _confirmarPrazo(!pr.confirmado),
                                  ),
                                  if (!pr.confirmado && !pr.editada)
                                    Text(
                                      'Tem feriado no meio? Abra o '
                                      'calendário e toque na data certa.',
                                      style: tema.textTheme.bodySmall?.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                ],
                              ],
                              const SizedBox(height: 2),
                              Text(
                                Voz.confiraNoTexto,
                                style: tema.textTheme.bodySmall?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (prazoDe(p) case final pr?) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.tonalIcon(
                        key: const Key('detalhe-prazo-agenda'),
                        onPressed: () => _adicionarNaAgenda(pr),
                        icon: const Icon(Icons.event_available_outlined),
                        label: const Text('Adicionar ao Google Agenda'),
                      ),
                    ),
                  ],
                ],
                if (paraQuemEhOPrazo(
                      p,
                      context.watch<SessaoController>().perfis,
                    )
                    case final para when para.partes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  PrazoParaPainel(para),
                ],
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                  decoration: BoxDecoration(
                    color: fixas.cartao,
                    border: Border.all(color: fixas.borda),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Processo',
                                  style: tema.textTheme.labelMedium?.copyWith(
                                    color: cores.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: SelectableText(
                                    p.processo,
                                    maxLines: 1,
                                    style: tema.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Copiar em cima; embaixo, abrir o processo
                          // acompanhado (mesmo ícone da aba Salvas).
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Copiar nº do processo',
                                icon: const Icon(Icons.copy),
                                onPressed: _copiarProcesso,
                              ),
                              if (_acompanhandoProcesso)
                                IconButton(
                                  key: const Key('detalhe-abrir-processo'),
                                  tooltip: 'Ver publicações deste processo',
                                  icon: const Icon(Icons.bookmarks_outlined),
                                  onPressed: _abrirProcesso,
                                ),
                            ],
                          ),
                        ],
                      ),
                      if (temPerfil &&
                          _processos != null &&
                          p.numeroProcesso.isNotEmpty)
                        TextButton.icon(
                          key: const Key('detalhe-acompanhar-processo'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: context.watch<SessaoController>().offline
                              ? null
                              : _alternarProcesso,
                          icon: Icon(
                            _acompanhandoProcesso
                                ? Icons.visibility
                                : Icons.visibility_outlined,
                            size: 18,
                          ),
                          label: Text(
                            _acompanhandoProcesso
                                ? 'Acompanhando · em Salvas > Processos'
                                : 'Acompanhar processo',
                          ),
                        ),
                      if (consulta != null)
                        TextButton.icon(
                          key: const Key('detalhe-abrir-tribunal'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => _abrirNoTribunal(consulta),
                          icon: const Icon(Icons.account_balance, size: 18),
                          label: const Text(
                            'Abrir processo no site do tribunal',
                          ),
                        ),
                    ],
                  ),
                ),
                // Depois, os itens que abrem: partes, advogados e detalhes.
                const SizedBox(height: 14),
                // Um bloco por polo: o nome aparece sozinho, sem "polo ativo".
                for (final (polo, titulo, icone) in const [
                  ('A', 'Polo ativo', Icons.person_outline),
                  ('P', 'Polo passivo', Icons.person_off_outlined),
                  ('', 'Outras partes', Icons.groups_outlined),
                ])
                  if (p.destinatarios
                          .where(
                            (d) => polo.isEmpty
                                ? d.polo != 'A' && d.polo != 'P'
                                : d.polo == polo,
                          )
                          .toList()
                      case final partes when partes.isNotEmpty)
                    SecaoExpansivel(
                      key: Key('secao-polo-${polo.isEmpty ? 'outros' : polo}'),
                      titulo: '$titulo (${partes.length})',
                      icone: icone,
                      filhos: [
                        for (final d in partes)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: SelectableText(
                              nomeProprio(d.nome),
                              style: tema.textTheme.bodyLarge,
                            ),
                          ),
                      ],
                    ),
                SecaoExpansivel(
                  key: const Key('secao-advogados'),
                  titulo: 'Advogados (${p.advogados.length})',
                  icone: Icons.gavel_outlined,
                  filhos: [
                    for (final a in p.advogados)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SelectableText(
                              nomeProprio(a.nome),
                              style: tema.textTheme.bodyLarge,
                            ),
                            if (a.oab.isNotEmpty)
                              Text(
                                a.oab,
                                style: tema.textTheme.bodySmall?.copyWith(
                                  color: cores.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (temPerfil && _clientes != null)
                  SecaoExpansivel(
                    key: const Key('secao-cliente'),
                    titulo: switch ([
                      for (final c in _clientes!)
                        if (c.aparecemEm(p)) c.nome,
                    ]) {
                      [final nome] => 'Cliente: $nome',
                      [] => 'Cliente',
                      final nomes => 'Clientes (${nomes.length})',
                    },
                    icone: Icons.person_search_outlined,
                    filhos: _secaoCliente(
                      tema,
                      context.watch<SessaoController>().offline,
                    ),
                  ),
                SecaoExpansivel(
                  key: const Key('secao-detalhes'),
                  titulo: 'Mais detalhes',
                  icone: Icons.info_outline,
                  filhos: [
                    InfoDetalhe('Tribunal', p.tribunal),
                    InfoDetalhe('Órgão', p.orgao),
                    InfoDetalhe('Classe', p.classe),
                    InfoDetalhe('Tipo', p.titulo),
                    InfoDetalhe(
                      'Disponibilizada',
                      dataCurta(p.dataDisponibilizacao),
                    ),
                  ],
                ),
                // Por último, o corpo do texto.
                const SizedBox(height: 18),
                Text(
                  'Texto da publicação',
                  style: tema.textTheme.labelLarge?.copyWith(
                    color: cores.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                TextoPublicacao(p),
              ],
            );
            if (!temPerfil) return dados;
            return TabBarView(
              controller: _abas,
              children: [
                dados,
                // Fica montada ao trocar de aba: não desenha o PDF de novo.
                _ManterVivo(
                  child: ListView(
                    key: const Key('detalhe-original'),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      VisualizacaoOriginal(
                        key: ValueKey('original-${p.id}'),
                        carregar: _carregarOriginal,
                        aoBaixar: _baixarOriginal,
                        alternativa: TextoPublicacao(p),
                        abrirNoPje: p.link.isEmpty ? null : _abrirNoPje,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Mantém a aba montada quando sai da tela (TabBarView).
class _ManterVivo extends StatefulWidget {
  const _ManterVivo({required this.child});
  final Widget child;

  @override
  State<_ManterVivo> createState() => _ManterVivoState();
}

class _ManterVivoState extends State<_ManterVivo>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// "Como contei" no balão do prazo: toca e abre o calendário da contagem.
class _ComoContei extends StatelessWidget {
  const _ComoContei({required this.aoTocar});
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final estilo = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700);
    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: const Key('detalhe-prazo-regra'),
        borderRadius: BorderRadius.circular(10),
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.calendar_month_outlined,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text('Como contei: ver no calendário', style: estilo),
              ),
              const Icon(Icons.chevron_right, color: Colors.white, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mostra quem definiu/confirmou o prazo e quando, ao passar o mouse ou
/// segurar o dedo.
class _ComHistorico extends StatelessWidget {
  const _ComHistorico({required this.historico, required this.child});
  final String historico;
  final Widget child;

  @override
  Widget build(BuildContext context) => historico.isEmpty
      ? child
      : Tooltip(
          key: const Key('detalhe-prazo-historico'),
          message: historico,
          child: child,
        );
}
