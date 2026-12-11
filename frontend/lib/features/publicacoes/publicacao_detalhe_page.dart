import 'dart:async';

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
import '../exportar/pdf_publicacoes.dart';
import '../sessao/sessao_controller.dart';
import 'anexos.dart';
import 'detalhe_widgets.dart';
import 'encaminhar.dart';

export 'anexos.dart'
    show ArquivoEscolhido, escolherArquivoParaAnexar, tipoDoArquivo;

/// Abre o detalhe. [aoAlterar] recebe a publicação sempre que ela mudar
/// (lida, favorita, nota, salva), para a lista de origem se atualizar.
/// No computador, dentro de uma [ListaComDetalhe], abre no painel ao lado.
Future<void> abrirDetalhe(
  BuildContext context,
  Publicacao p, {
  ValueChanged<Publicacao>? aoAlterar,
}) async {
  final painel = PainelDetalhe.ativo(context);
  if (painel != null) {
    painel.abrir(p, aoAlterar);
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          PublicacaoDetalhePage(publicacao: p, aoAlterar: aoAlterar),
    ),
  );
}

class PublicacaoDetalhePage extends StatefulWidget {
  const PublicacaoDetalhePage({
    super.key,
    required this.publicacao,
    this.aoAlterar,
    this.embutido = false,
  });

  final Publicacao publicacao;
  final ValueChanged<Publicacao>? aoAlterar;

  /// Mostrada no painel ao lado da lista (computador): sem botão voltar.
  final bool embutido;

  @override
  State<PublicacaoDetalhePage> createState() => _PublicacaoDetalhePageState();
}

class _PublicacaoDetalhePageState extends State<PublicacaoDetalhePage> {
  late Publicacao _p = widget.publicacao;
  late final _nota = TextEditingController(text: widget.publicacao.nota);
  List<Pasta> _pastas = const [];
  Timer? _timerNota;
  late String _notaSalva = widget.publicacao.nota.trim();
  _EstadoNota _estadoNota = _EstadoNota.parada;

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
      if (mounted) _carregarPastas();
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
    _timerNota?.cancel();
    final pendente = _nota.text.trim();
    final id = _perfilId;
    if (pendente != _notaSalva && _p.salva && id != null) {
      // Saiu da tela com texto não salvo: salva em segundo plano.
      final aoAlterar = widget.aoAlterar;
      final sessao = _sessao;
      sessao.repo.atualizarPublicacao(id, _p.id, nota: pendente).then((nova) {
        aoAlterar?.call(nova);
        sessao.publicacaoAlterada(nova);
      }, onError: (_) {});
    }
    _nota.dispose();
    super.dispose();
  }

  /// A anotação salva sozinha 1 s depois que a pessoa para de digitar.
  void _notaMudou(String _) {
    _timerNota?.cancel();
    setState(() => _estadoNota = _EstadoNota.digitando);
    _timerNota = Timer(const Duration(seconds: 1), _salvarNota);
  }

  Future<void> _salvarNota() async {
    final texto = _nota.text.trim();
    if (texto == _notaSalva) {
      if (mounted) setState(() => _estadoNota = _EstadoNota.salva);
      return;
    }
    if (mounted) setState(() => _estadoNota = _EstadoNota.salvando);
    final ok = await _alterar(nota: texto, silencioso: true);
    if (!mounted) return;
    setState(() {
      if (ok) _notaSalva = texto;
      _estadoNota = ok ? _EstadoNota.salva : _EstadoNota.erro;
    });
  }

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
      if (!silencioso && mounted) {
        mostrarAviso(
          context,
          nota != null
              ? 'Anotação salva.'
              : (lida! ? 'Marcada como lida.' : 'Marcada como não lida.'),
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
      baixarAnexo: id == null
          ? null
          : (p, a) => repo.baixarAnexo(id, p.id, a.id),
    );
  }

  bool _anexando = false;
  static const _maxAnexo = 10 * 1024 * 1024;

  Future<void> _anexar() async {
    final id = _perfilId;
    if (id == null) return;
    final ArquivoEscolhido? f;
    try {
      f = await escolherArquivoParaAnexar();
    } catch (_) {
      if (mounted) {
        mostrarAviso(
          context,
          'Não consegui abrir o arquivo, patrão.',
          erro: true,
        );
      }
      return;
    }
    if (f == null || !mounted) return;
    if (f.bytes.length > _maxAnexo) {
      mostrarAviso(
        context,
        'Esse arquivo passa de 10 MB, doutor. Escolha um menor.',
        erro: true,
      );
      return;
    }
    setState(() => _anexando = true);
    try {
      await _sessao.repo.anexar(
        id,
        _p.id,
        nome: f.nome,
        bytes: f.bytes,
        tipo: f.tipo,
      );
      final nova = await _sessao.repo.obterPublicacao(id, _p.id);
      if (!mounted) return;
      _aplicar(nova);
      mostrarAviso(context, 'Anexei "${f.nome}", chefe.');
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _anexando = false);
    }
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
      if (!mounted) return;
      _aplicar(
        _p.copyWith(
          anexos: [
            for (final x in _p.anexos)
              if (x.id != a.id) x,
          ],
        ),
      );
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
      await exportador.arquivo(
        context,
        bytes,
        'original-${PdfPublicacoes.nomeArquivoPublicacao(_p)}',
        tipo: 'application/pdf',
      );
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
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
    final offline = context.watch<SessaoController>().offline;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embutido,
        title: const Text('Publicação'),
        actions: [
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
        child: ListView(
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
                for (final x in _pastas.where((x) => p.pastas.contains(x.id)))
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
                          if (prazoDe(p) case final pr? when pr.estimada) ...[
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
            Text(
              'Texto da publicação',
              style: tema.textTheme.labelLarge?.copyWith(
                color: cores.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            TextoPublicacao(p),
            if (p.salva) ...[
              const SizedBox(height: 18),
              Text(
                'Minha anotação',
                style: tema.textTheme.labelLarge?.copyWith(
                  color: cores.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                key: const Key('detalhe-nota'),
                controller: _nota,
                minLines: 2,
                maxLines: 6,
                onChanged: _notaMudou,
                onTapOutside: (_) {
                  if (_estadoNota == _EstadoNota.digitando) {
                    _timerNota?.cancel();
                    _salvarNota();
                  }
                },
                decoration: const InputDecoration(
                  hintText: 'Ex.: prazo até 25/12, falar com o cliente',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                switch (_estadoNota) {
                  _EstadoNota.parada =>
                    'Eu salvo sozinho enquanto você escreve.',
                  _EstadoNota.digitando => 'Anotando...',
                  _EstadoNota.salvando => 'Salvando...',
                  _EstadoNota.salva => 'Anotação salva.',
                  _EstadoNota.erro => 'Não consegui salvar a anotação. Tento de novo quando você voltar a escrever.',
                },
                style: tema.textTheme.bodySmall?.copyWith(
                  color: _estadoNota == _EstadoNota.erro
                      ? cores.error
                      : cores.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              for (final a in p.anexos)
                LinhaAnexo(
                  anexo: a,
                  aoAbrir: () => _abrirAnexo(a),
                  aoExcluir: () => _excluirAnexo(a),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('detalhe-anexar'),
                  onPressed: _anexando || offline ? null : _anexar,
                  icon: _anexando
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.attach_file),
                  label: Text(
                    _anexando ? 'Anexando...' : 'Anexar foto ou documento',
                  ),
                ),
              ),
              if (offline)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    'Anexar precisa de internet.',
                    key: const Key('detalhe-anexar-offline'),
                    style: tema.textTheme.bodySmall,
                  ),
                ),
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
    );
  }
}

enum _EstadoNota { parada, digitando, salvando, salva, erro }
