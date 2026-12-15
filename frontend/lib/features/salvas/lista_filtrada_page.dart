import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../data/models/filtros.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/lista_paginada.dart';
import '../../shared/painel_detalhe.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/lista_publicacoes.dart';
import '../../shared/selecao.dart';
import '../exportar/acoes_selecao.dart';
import '../exportar/exportador_pdf.dart';
import '../publicacoes/publicacao_detalhe_page.dart';
import '../sessao/sessao_controller.dart';
import '../../shared/widgets/acao_topo.dart';

/// Lista de uma pasta (ou todas as salvas / sem pasta), com PDF.
class ListaFiltradaPage extends StatefulWidget {
  const ListaFiltradaPage({
    super.key,
    required this.titulo,
    required this.filtro,
    this.perfilId,
  });
  final String titulo;
  final FiltroPublicacoes filtro;

  /// Advogado dono da pasta (as pastas são de cada advogado). Nulo: o aberto.
  final int? perfilId;

  @override
  State<ListaFiltradaPage> createState() => _ListaFiltradaPageState();
}

class _ListaFiltradaPageState extends State<ListaFiltradaPage> {
  late final ListaPaginada _lista = ListaPaginada(_buscar)
    ..acompanhar(_sessao.alteracoes);
  final _selecao = SelecaoPublicacoes();

  SessaoController get _sessao => context.read<SessaoController>();

  Future<Pagina> _buscar(int pagina) => _sessao.repo.listarPublicacoes(
    widget.perfilId ?? _sessao.perfil.id,
    widget.filtro,
    pagina: pagina,
  );

  @override
  void initState() {
    super.initState();
    _lista.carregar();
  }

  @override
  void dispose() {
    _lista.dispose();
    _selecao.dispose();
    super.dispose();
  }

  void _mudou(Publicacao p) {
    _lista.carregar(); // pode ter saído desta pasta
    _sessao.atualizarContadores();
  }

  Future<void> _pdf() async {
    final s = _sessao;
    final exportador = ExportadorPdf.de(context);
    final todas = await carregarTodas(
      context,
      widget.filtro,
      perfilId: widget.perfilId,
    );
    if (todas == null || !mounted) return;
    await exportador.lista(
      context,
      titulo: widget.titulo,
      subtitulo: s.perfil.nome,
      publicacoes: todas,
      baixarOriginal: s.baixarOriginal,
    );
  }

  @override
  Widget build(BuildContext context) {
    // No computador, a barra fica na coluna da lista (ver ListaComDetalhe).
    return ListaComDetalhe(
      lista: Scaffold(
        bottomNavigationBar: BarraSelecao(
          selecao: _selecao,
          titulo: widget.titulo,
          todas: () => _lista.itens,
          aoAlterar: (novas) => novas.forEach(_lista.substituir),
        ),
        appBar: AppBar(
          title: Text(widget.titulo),
          actions: [
            BotaoSelecionar(selecao: _selecao),
            AcaoTopo(
              icone: Icons.picture_as_pdf_outlined,
              rotulo: 'PDF',
              dica: 'Baixar PDF desta lista',
              aoTocar: _pdf,
            ),
            AcaoTopo(
              key: const Key('lista-zip'),
              icone: Icons.folder_zip_outlined,
              rotulo: 'ZIP',
              dica: 'Baixar ZIP (PDFs e anexos)',
              aoTocar: () => baixarZip(
                context,
                widget.titulo,
                widget.filtro,
                perfilId: widget.perfilId,
              ),
            ),
          ],
        ),
        body: ListenableBuilder(
          listenable: _lista,
          builder: (context, _) {
            final l = _lista;
            if (l.carregando && !l.carregouAlgumaVez) return const Carregando();
            if (l.erro != null) {
              return EstadoErro(erro: l.erro!, aoTentarDeNovo: l.carregar);
            }
            if (l.itens.isEmpty) {
              return const EstadoVazio(
                icone: Icons.bookmark_border,
                titulo: 'Nada aqui ainda',
                texto:
                    'Toque no marcador de uma publicação para salvá-la e '
                    'escolher a pasta.',
              );
            }
            return LarguraLimitada(
              child: ListaPublicacoes(
                selecao: _selecao,
                lista: l,
                aoTocar: (p) =>
                    abrirDetalhe(context, p, aoAlterar: l.substituir),
                aoSalvar: _mudou,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Todas as publicações do filtro (até 500). Null se deu erro (já avisado).
Future<List<Publicacao>?> carregarTodas(
  BuildContext context,
  FiltroPublicacoes filtro, {
  int? perfilId,
}) async {
  final s = context.read<SessaoController>();
  final todas = <Publicacao>[];
  try {
    for (var pagina = 1; pagina <= 5; pagina++) {
      final pag = await s.repo.listarPublicacoes(
        perfilId ?? s.perfil.id,
        filtro,
        pagina: pagina,
        itensPorPagina: 100,
      );
      todas.addAll(pag.itens);
      if (!pag.temMais) break;
    }
  } on ApiException catch (e) {
    if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
    return null;
  }
  return todas;
}

/// Baixa um ZIP da pasta/lista: PDF da lista, PDF de cada uma, os
/// documentos originais e os anexos.
Future<void> baixarZip(
  BuildContext context,
  String titulo,
  FiltroPublicacoes filtro, {
  int? perfilId,
}) async {
  final s = context.read<SessaoController>();
  final exportador = ExportadorPdf.de(context);
  final todas = await carregarTodas(context, filtro, perfilId: perfilId);
  if (todas == null || !context.mounted) return;
  if (todas.isEmpty) {
    mostrarAviso(context, 'Não há publicações aqui para pôr no ZIP, chefe.');
    return;
  }
  final base = perfilId ?? s.perfil.id;
  await exportador.zip(
    context,
    titulo: titulo,
    subtitulo: s.perfil.nome,
    publicacoes: todas,
    baixarAnexo: (p, a) => s.repo.baixarAnexo(p.perfilId ?? base, p.id, a.id),
    baixarOriginal: (p) => s.repo.baixarOriginal(p.perfilId ?? base, p.id),
  );
}
