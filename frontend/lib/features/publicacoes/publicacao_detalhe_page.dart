import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/pasta.dart';
import '../../data/models/publicacao.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/salvar.dart';
import '../exportar/exportador_pdf.dart';
import '../sessao/sessao_controller.dart';

/// Abre o detalhe. [aoAlterar] recebe a publicação sempre que ela mudar
/// (lida, favorita, nota, salva), para a lista de origem se atualizar.
Future<void> abrirDetalhe(BuildContext context, Publicacao p,
    {ValueChanged<Publicacao>? aoAlterar}) {
  return Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => PublicacaoDetalhePage(publicacao: p, aoAlterar: aoAlterar),
  ));
}

class PublicacaoDetalhePage extends StatefulWidget {
  const PublicacaoDetalhePage(
      {super.key, required this.publicacao, this.aoAlterar});

  final Publicacao publicacao;
  final ValueChanged<Publicacao>? aoAlterar;

  @override
  State<PublicacaoDetalhePage> createState() => _PublicacaoDetalhePageState();
}

class _PublicacaoDetalhePageState extends State<PublicacaoDetalhePage> {
  late Publicacao _p = widget.publicacao;
  late final _nota = TextEditingController(text: widget.publicacao.nota);
  List<Pasta> _pastas = const [];

  SessaoController get _sessao => context.read<SessaoController>();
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
    _nota.dispose();
    super.dispose();
  }

  void _aplicar(Publicacao nova) {
    if (!mounted) return;
    setState(() => _p = nova);
    widget.aoAlterar?.call(nova);
  }

  Future<void> _alterar(
      {bool? lida, bool? favorita, String? nota, bool silencioso = false}) async {
    final id = _perfilId;
    if (id == null) return;
    final sessao = _sessao;
    try {
      final nova = await sessao.repo
          .atualizarPublicacao(id, _p.id, lida: lida, favorita: favorita, nota: nota);
      _aplicar(nova);
      sessao.atualizarContadores();
      if (!silencioso && mounted) {
        mostrarAviso(
            context,
            nota != null
                ? 'Anotação salva.'
                : (lida! ? 'Marcada como lida.' : 'Marcada como não lida.'));
      }
    } on ApiException catch (e) {
      if (mounted && !silencioso) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _salvar() async {
    final antes = _p;
    final nova = await abrirFolhaSalvar(context, antes);
    if (nova == null || !mounted) return;
    _aplicar(nova);
    avisarSalva(context, antes, nova);
    _sessao.atualizarContadores();
    _carregarPastas();
  }

  void _baixarPdf() => ExportadorPdf.de(context).publicacao(context, _p);

  Future<void> _copiarProcesso() async {
    await Clipboard.setData(ClipboardData(text: _p.processo));
    if (mounted) mostrarAviso(context, 'Número do processo copiado.');
  }

  Future<void> _abrirNoPje() async {
    final uri = Uri.tryParse(_p.link);
    final ok = uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      mostrarAviso(context, 'Não foi possível abrir o link.', erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = _p;
    final temPerfil = _perfilId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(p.titulo.isEmpty ? 'Publicação' : p.titulo),
        actions: [
          if (temPerfil)
            IconButton(
              tooltip: p.favorita ? 'Salva (alterar pastas)' : 'Salvar',
              icon: Icon(p.favorita ? Icons.bookmark : Icons.bookmark_border,
                  color: p.favorita ? tema.colorScheme.primary : null),
              onPressed: _salvar,
            ),
          IconButton(
            tooltip: 'Baixar PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _baixarPdf,
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (v) => switch (v) {
              'lida' => _alterar(lida: !p.lida),
              'copiar' => _copiarProcesso(),
              'abrir' => _abrirNoPje(),
              'pdf' => _baixarPdf(),
              _ => null,
            },
            itemBuilder: (_) => [
              if (p.salva)
                PopupMenuItem(
                  value: 'lida',
                  child: Text(p.lida ? 'Marcar como não lida' : 'Marcar como lida'),
                ),
              const PopupMenuItem(
                  value: 'copiar', child: Text('Copiar nº do processo')),
              const PopupMenuItem(value: 'pdf', child: Text('Baixar PDF')),
              if (p.link.isNotEmpty)
                const PopupMenuItem(value: 'abrir', child: Text('Abrir no PJe')),
            ],
          ),
        ],
      ),
      body: LarguraLimitada(
        largura: 820,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              Chip(label: Text(p.tribunal), visualDensity: VisualDensity.compact),
              Chip(
                  avatar: const Icon(Icons.event, size: 18),
                  label: Text(dataCurta(p.dataDisponibilizacao)),
                  visualDensity: VisualDensity.compact),
              if (p.salva)
                Chip(
                    avatar: Icon(p.lida ? Icons.drafts_outlined : Icons.mark_email_unread_outlined, size: 18),
                    label: Text(p.lida ? 'Lida' : 'Não lida'),
                    visualDensity: VisualDensity.compact),
              for (final x in _pastas.where((x) => p.pastas.contains(x.id)))
                Chip(
                    avatar: CorPasta(x),
                    label: Text(x.nome),
                    visualDensity: VisualDensity.compact),
            ]),
            const SizedBox(height: 12),
            Text('Processo', style: tema.textTheme.labelMedium),
            Row(children: [
              Expanded(
                child: SelectableText(p.processo,
                    style: tema.textTheme.titleLarge),
              ),
              IconButton(
                tooltip: 'Copiar nº do processo',
                icon: const Icon(Icons.copy),
                onPressed: _copiarProcesso,
              ),
            ]),
            const SizedBox(height: 8),
            _Info('Órgão', p.orgao),
            _Info('Classe', p.classe),
            _Info('Tipo', p.titulo),
            if (p.destinatarios.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Partes', style: tema.textTheme.titleSmall),
              for (final d in p.destinatarios)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(d.nome),
                  subtitle: d.poloDescricao.isEmpty ? null : Text(d.poloDescricao),
                ),
            ],
            if (p.advogados.isNotEmpty) ...[
              Text('Advogados', style: tema.textTheme.titleSmall),
              for (final a in p.advogados)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.gavel_outlined),
                  title: Text(a.nome),
                  subtitle: a.oab.isEmpty ? null : Text(a.oab),
                ),
            ],
            const Divider(height: 32),
            Text('Texto da publicação', style: tema.textTheme.titleSmall),
            const SizedBox(height: 8),
            SelectableText(p.texto.isEmpty ? '(sem texto)' : p.texto,
                style: tema.textTheme.bodyLarge?.copyWith(height: 1.5)),
            const SizedBox(height: 24),
            if (temPerfil)
              FilledButton.tonalIcon(
                key: const Key('detalhe-salvar'),
                onPressed: _salvar,
                icon: Icon(p.favorita ? Icons.bookmark : Icons.bookmark_add_outlined),
                label: Text(p.favorita ? 'Salva · alterar pastas' : 'Salvar'),
              ),
            const SizedBox(height: 16),
            if (p.salva) ...[
              Text('Minha anotação', style: tema.textTheme.titleSmall),
              const SizedBox(height: 8),
              TextField(
                controller: _nota,
                minLines: 2,
                maxLines: 6,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Ex.: prazo até 25/12, falar com o cliente',
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: () => _alterar(nota: _nota.text.trim()),
                  child: const Text('Salvar anotação'),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                key: const Key('detalhe-pdf'),
                onPressed: _baixarPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Baixar PDF'),
              ),
              if (p.link.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: _abrirNoPje,
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Abrir no PJe'),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.rotulo, this.valor);
  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    if (valor.isEmpty) return const SizedBox.shrink();
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 72,
            child: Text(rotulo,
                style: tema.textTheme.labelMedium
                    ?.copyWith(color: tema.colorScheme.onSurfaceVariant))),
        Expanded(child: Text(valor, style: tema.textTheme.bodyMedium)),
      ]),
    );
  }
}
