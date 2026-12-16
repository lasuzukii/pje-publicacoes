import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constantes.dart';
import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/pasta.dart';
import '../../data/models/publicacao.dart';
import '../../shared/selecao.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/salvar.dart';
import '../publicacoes/encaminhar.dart';
import '../sessao/sessao_controller.dart';
import 'exportador_pdf.dart';
import '../../shared/widgets/acao_topo.dart';
import '../../core/raios.dart';

/// Botão da barra de cima para entrar/sair do modo de seleção.
class BotaoSelecionar extends StatelessWidget {
  const BotaoSelecionar({super.key, required this.selecao});
  final SelecaoPublicacoes selecao;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: selecao,
    builder: (context, _) => AcaoTopo(
      key: const Key('selecionar'),
      dica: selecao.ativa ? 'Cancelar seleção' : 'Selecionar várias',
      rotulo: selecao.ativa ? 'Cancelar' : 'Selecionar',
      selecionado: selecao.ativa,
      icone: Icons.checklist,
      aoTocar: selecao.ativa ? selecao.sair : selecao.entrar,
    ),
  );
}

/// Barra que aparece embaixo no modo de seleção, com as ações em lote:
/// ZIP, PDF resumo, pôr em pasta e compartilhar.
class BarraSelecao extends StatelessWidget {
  const BarraSelecao({
    super.key,
    required this.selecao,
    required this.titulo,
    this.todas,
    this.aoAlterar,
  });

  final SelecaoPublicacoes selecao;

  /// Nome do ZIP/PDF (ex.: "Hoje", nome da pasta).
  final String titulo;

  /// Itens visíveis, para "Todas".
  final List<Publicacao> Function()? todas;

  /// Chamado depois de pôr em pasta, com as publicações atualizadas.
  final ValueChanged<List<Publicacao>>? aoAlterar;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: selecao,
    builder: (context, _) {
      if (!selecao.ativa) return const SizedBox.shrink();
      final tema = Theme.of(context);
      final n = selecao.total;
      final temPerfil = context.watch<SessaoController>().perfilOuNulo != null;
      final lista = todas?.call() ?? const <Publicacao>[];
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, _) => selecao.sair(),
        child: Material(
          key: const Key('barra-selecao'),
          elevation: 6,
          color: tema.colorScheme.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Cancelar seleção',
                        icon: const Icon(Icons.close),
                        onPressed: selecao.sair,
                      ),
                      Expanded(
                        child: Text(
                          n == 0
                              ? 'Toque nas publicações para marcar'
                              : plural(n, 'selecionada', 'selecionadas'),
                          key: const Key('selecao-total'),
                          style: tema.textTheme.titleSmall,
                        ),
                      ),
                      if (lista.isNotEmpty)
                        TextButton(
                          key: const Key('selecao-todas'),
                          onPressed: () => selecao.alternarTodas(lista),
                          child: Text(
                            lista.every(selecao.contem)
                                ? 'Desmarcar todas'
                                : 'Marcar todas',
                          ),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      _Acao(
                        chave: 'lote-zip',
                        icone: Icons.folder_zip_outlined,
                        rotulo: 'ZIP',
                        aoTocar: n == 0 || !temPerfil
                            ? null
                            : () => _zip(context),
                      ),
                      _Acao(
                        chave: 'lote-pdf',
                        icone: Icons.picture_as_pdf_outlined,
                        rotulo: 'PDF resumo',
                        aoTocar: n == 0 ? null : () => _pdf(context),
                      ),
                      _Acao(
                        chave: 'lote-pasta',
                        icone: Icons.create_new_folder_outlined,
                        rotulo: 'Pôr em pasta',
                        aoTocar: n == 0 || !temPerfil
                            ? null
                            : () => _pasta(context),
                      ),
                      _Acao(
                        chave: 'lote-compartilhar',
                        icone: Icons.share_outlined,
                        rotulo: 'Compartilhar',
                        aoTocar: n == 0 ? null : () => _compartilhar(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  String get _subtitulo => plural(selecao.total, 'publicação', 'publicações');

  Future<void> _zip(BuildContext context) async {
    final s = context.read<SessaoController>();
    final id = s.perfil.id;
    await ExportadorPdf.de(context).zip(
      context,
      titulo: titulo,
      subtitulo: '${s.perfil.nome} · $_subtitulo',
      publicacoes: selecao.publicacoes,
      baixarAnexo: (p, a) => s.repo.baixarAnexo(id, p.id, a.id),
      baixarOriginal: (p) => s.repo.baixarOriginal(id, p.id),
    );
  }

  Future<void> _pdf(BuildContext context) {
    final s = context.read<SessaoController>();
    return ExportadorPdf.de(context).lista(
      context,
      titulo: titulo,
      subtitulo: [
        s.perfilOuNulo?.nome ?? '',
        _subtitulo,
      ].where((x) => x.isNotEmpty).join(' · '),
      publicacoes: selecao.publicacoes,
      baixarOriginal: s.baixarOriginal,
    );
  }

  Future<void> _compartilhar(BuildContext context) => compartilharTexto(
    context,
    selecao.publicacoes.map(textoDoLink).join('\n\n'),
    assunto: '$titulo · ${Constantes.nomeApp}',
    avisoCopia: 'Copiei os títulos e os links, chefe.',
    titulo: 'Compartilhar links',
  );

  Future<void> _pasta(BuildContext context) async {
    final s = context.read<SessaoController>();
    await s.carregarPastas();
    if (!context.mounted) return;
    final escolhidas = await showModalBottomSheet<Set<int>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _EscolherPastas(pastas: s.pastas, total: selecao.total),
    );
    if (escolhidas == null || escolhidas.isEmpty || !context.mounted) return;
    final id = s.perfil.id;
    final novas = <Publicacao>[];
    try {
      for (final p in selecao.publicacoes) {
        final ids = {...p.pastas, ...escolhidas}.toList()..sort();
        novas.add(await s.repo.definirPastas(id, p.id, ids));
      }
    } on ApiException catch (e) {
      if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
    if (novas.isEmpty) return;
    selecao.atualizar(novas);
    s.salvasAlteradas();
    novas.forEach(s.publicacaoAlterada);
    aoAlterar?.call(novas);
    if (!context.mounted) return;
    final nomes = [
      for (final x in s.pastas)
        if (escolhidas.contains(x.id)) x.nome,
    ].join(', ');
    mostrarAviso(
      context,
      '${plural(novas.length, 'publicação guardada', 'publicações guardadas')} '
      'em $nomes, chefe.',
    );
  }
}

class _Acao extends StatelessWidget {
  const _Acao({
    required this.chave,
    required this.icone,
    required this.rotulo,
    required this.aoTocar,
  });
  final String chave;
  final IconData icone;
  final String rotulo;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final cor = aoTocar == null
        ? Theme.of(context).disabledColor
        : Theme.of(context).colorScheme.primary;
    return Expanded(
      child: InkWell(
        key: Key(chave),
        borderRadius: Raios.bGrande,
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, color: cor),
              const SizedBox(height: 2),
              Text(
                rotulo,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: cor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EscolherPastas extends StatefulWidget {
  const _EscolherPastas({required this.pastas, required this.total});
  final List<Pasta> pastas;
  final int total;

  @override
  State<_EscolherPastas> createState() => _EscolherPastasState();
}

class _EscolherPastasState extends State<_EscolherPastas> {
  final _sel = <int>{};

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pôr ${plural(widget.total, 'publicação', 'publicações')} em',
              style: tema.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Elas continuam nas pastas onde já estão.',
              style: tema.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (widget.pastas.isEmpty)
              const Text('Nenhuma pasta ainda. Crie uma na aba Salvas.')
            else
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final x in widget.pastas)
                        FilterChip(
                          key: Key('lote-pasta-${x.id}'),
                          avatar: _sel.contains(x.id) ? null : CorPasta(x),
                          label: Text(x.nome),
                          selected: _sel.contains(x.id),
                          onSelected: (v) => setState(
                            () => v ? _sel.add(x.id) : _sel.remove(x.id),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('lote-pasta-confirmar'),
              onPressed: _sel.isEmpty
                  ? null
                  : () => Navigator.pop(context, _sel),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
