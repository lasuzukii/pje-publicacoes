import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ajudas.dart';
import '../../shared/widgets/ajuda.dart';
import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../core/tema.dart';
import '../../core/texto.dart';
import '../../core/voz.dart';
import '../../data/models/pasta.dart';
import '../../data/models/publicacao.dart';
import '../../shared/painel_detalhe.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/publicacao_card.dart';
import '../../shared/widgets/salvar.dart';
import '../exportar/exportador_pdf.dart';
import '../sessao/sessao_controller.dart';
import '../../shared/widgets/acao_topo.dart';
import 'anotacoes_painel.dart';
import 'detalhe_widgets.dart';
import 'encaminhar.dart';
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

class _PublicacaoDetalhePageState extends State<PublicacaoDetalhePage> {
  late Publicacao _p = widget.publicacao;
  List<Pasta> _pastas = const [];
  final _scaffold = GlobalKey<ScaffoldState>();
  final _rolagem = ScrollController();

  /// Falta bastante para o fim (celular mostra o botão de descer).
  bool _longeDoFim = false;

  late SessaoController _sessao;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sessao = context.read<SessaoController>();
  }

  int? get _perfilId => _sessao.perfilOuNulo?.id;

  Future<void> _carregarPastas() async {
    final id = _perfilId;
    if (id == null) return;
    try {
      final l = await _sessao.repo.listarPastas(id);
      if (mounted) setState(() => _pastas = l);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _carregarPastas();
      _medirRolagem();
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
    _rolagem.dispose();
    super.dispose();
  }

  void _medirRolagem() {
    if (!_rolagem.hasClients) return;
    final pos = _rolagem.position;
    final longe = pos.maxScrollExtent - pos.pixels > 120;
    if (longe != _longeDoFim) setState(() => _longeDoFim = longe);
  }

  /// Celular: desce até as abas de partes, advogados e detalhes.
  Future<void> _descer() => _rolagem.animateTo(
    _rolagem.position.maxScrollExtent,
    duration: const Duration(milliseconds: 450),
    curve: Curves.easeOutCubic,
  );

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

  /// Mostrar o documento original no lugar do texto (switch "Original").
  bool get _verOriginal => _sessao.verOriginal;
  set _verOriginal(bool v) => _sessao.verOriginal = v;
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

  Future<void> _abrirNoPje() async {
    final uri = Uri.tryParse(_p.link);
    final ok =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      mostrarAviso(context, 'Não consegui abrir o site, doutor.', erro: true);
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
    final estagiario = context.watch<SessaoController>().estagiario;

    final celular = !telaLarga(context);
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
      floatingActionButton: celular && _longeDoFim
          ? FloatingActionButton.small(
              key: const Key('detalhe-descer'),
              tooltip: 'Ir para partes e detalhes',
              onPressed: _descer,
              child: const Icon(Icons.keyboard_double_arrow_down),
            )
          : null,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embutido,
        title: const Text('Publicação'),
        actions: [
          if (temPerfil)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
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
          // No painel ao lado da lista, a ajuda e o menu da lista bastam:
          // aqui fica só o botão de desfazer a leitura.
          if (!widget.embutido) const BotaoAjuda(falas: Ajudas.detalhe),
          if (p.salva && widget.embutido)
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
          // Abrir já marca como lida; o menu só serve para desfazer.
          if (p.salva && !widget.embutido)
            PopupMenuButton<String>(
              key: const Key('detalhe-menu'),
              tooltip: 'Mais opções',
              onSelected: (_) => _alterar(lida: !p.lida),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'lida',
                  child: Text(
                    p.lida ? 'Marcar como não lida' : 'Marcar como lida',
                  ),
                ),
              ],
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
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _medirRolagem();
            return false;
          },
          child: NotificationListener<ScrollEndNotification>(
            onNotification: (_) {
              _medirRolagem();
              return false;
            },
            child: ListView(
              controller: _rolagem,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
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
                    if (context.watch<SessaoController>().rotuloAdvogados(p)
                        case final deQuem when deQuem.isNotEmpty)
                      EtiquetaDetalhe(
                        deQuem,
                        fundo: cores.secondaryContainer,
                        frente: cores.onSecondaryContainer,
                      ),
                    for (final x in _pastas.where(
                      (x) => p.pastas.contains(x.id),
                    ))
                      EtiquetaPasta(x),
                  ],
                ),
                const SizedBox(height: 10),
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
                if (destaque != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    key: const Key('detalhe-destaque'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: fixas.prazoFundo,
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
                                  color: fixas.prazoTexto,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (prazoDe(p) case final pr?
                                  when pr.estimada) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Vence por volta de ${dataCurta(pr.data)} '
                                  '(dias úteis, sem feriados locais).',
                                  key: const Key('detalhe-prazo-data'),
                                  style: tema.textTheme.bodyMedium?.copyWith(
                                    color: fixas.prazoTexto,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 2),
                              Text(
                                Voz.confiraNoTexto,
                                style: tema.textTheme.bodySmall?.copyWith(
                                  color: fixas.prazoTexto,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                  decoration: BoxDecoration(
                    color: fixas.cartao,
                    border: Border.all(color: fixas.borda),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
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
                      IconButton(
                        tooltip: 'Copiar nº do processo',
                        icon: const Icon(Icons.copy),
                        onPressed: _copiarProcesso,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                // O texto não aparece duas vezes: com perfil, o switch troca
                // os dados (acima e abaixo) pelo documento original, que já
                // traz o texto. Sem perfil não há original: mostra o texto.
                if (_perfilId == null) ...[
                  Text(
                    'Texto da publicação',
                    style: tema.textTheme.labelLarge?.copyWith(
                      color: cores.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextoPublicacao(p),
                ] else ...[
                  Material(
                    color: cores.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: SwitchListTile(
                      key: const Key('detalhe-ver-original'),
                      secondary: const Icon(Icons.description_outlined),
                      title: const Text('Documento original'),
                      subtitle: Text(
                        _verOriginal
                            ? 'O documento oficial, como saiu no Diário'
                            : 'Ligue para ler a publicação no documento oficial',
                      ),
                      value: _verOriginal,
                      onChanged: (v) => setState(() => _verOriginal = v),
                    ),
                  ),
                  if (_verOriginal) ...[
                    const SizedBox(height: 8),
                    VisualizacaoOriginal(
                      key: ValueKey('original-${p.id}'),
                      carregar: _carregarOriginal,
                      aoBaixar: _baixarOriginal,
                      alternativa: TextoPublicacao(p),
                    ),
                  ],
                ],
                // No fim, as abas que abrem: partes, advogados e detalhes.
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
