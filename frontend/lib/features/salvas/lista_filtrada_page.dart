import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../data/models/filtros.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/lista_paginada.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/lista_publicacoes.dart';
import '../exportar/exportador_pdf.dart';
import '../publicacoes/publicacao_detalhe_page.dart';
import '../sessao/sessao_controller.dart';

/// Lista de uma pasta (ou todas as salvas / sem pasta), com PDF.
class ListaFiltradaPage extends StatefulWidget {
  const ListaFiltradaPage({super.key, required this.titulo, required this.filtro});
  final String titulo;
  final FiltroPublicacoes filtro;

  @override
  State<ListaFiltradaPage> createState() => _ListaFiltradaPageState();
}

class _ListaFiltradaPageState extends State<ListaFiltradaPage> {
  late final ListaPaginada _lista = ListaPaginada(_buscar);

  SessaoController get _sessao => context.read<SessaoController>();

  Future<Pagina> _buscar(int pagina) =>
      _sessao.repo.listarPublicacoes(_sessao.perfil.id, widget.filtro, pagina: pagina);

  @override
  void initState() {
    super.initState();
    _lista.carregar();
  }

  @override
  void dispose() {
    _lista.dispose();
    super.dispose();
  }

  void _mudou(Publicacao p) {
    _lista.carregar(); // pode ter saído desta pasta
    _sessao.atualizarContadores();
  }

  Future<void> _pdf() async {
    final s = _sessao;
    final exportador = ExportadorPdf.de(context);
    final todas = <Publicacao>[];
    try {
      for (var pagina = 1; pagina <= 5; pagina++) {
        final pag = await s.repo.listarPublicacoes(s.perfil.id, widget.filtro,
            pagina: pagina, itensPorPagina: 100);
        todas.addAll(pag.itens);
        if (!pag.temMais) break;
      }
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
      return;
    }
    if (!mounted) return;
    await exportador.lista(context,
        titulo: widget.titulo, subtitulo: s.perfil.nome, publicacoes: todas);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.titulo), actions: [
        IconButton(
          tooltip: 'Baixar PDF desta lista',
          icon: const Icon(Icons.picture_as_pdf_outlined),
          onPressed: _pdf,
        ),
      ]),
      body: ListenableBuilder(
        listenable: _lista,
        builder: (context, _) {
          final l = _lista;
          if (l.carregando && !l.carregouAlgumaVez) return const Carregando();
          if (l.erro != null) return EstadoErro(erro: l.erro!, aoTentarDeNovo: l.carregar);
          if (l.itens.isEmpty) {
            return const EstadoVazio(
              icone: Icons.bookmark_border,
              titulo: 'Nada aqui ainda',
              texto: 'Toque no marcador de uma publicação para salvá-la e '
                  'escolher a pasta.',
            );
          }
          return LarguraLimitada(
            child: ListaPublicacoes(
              lista: l,
              aoTocar: (p) => abrirDetalhe(context, p, aoAlterar: l.substituir)
                  .then((_) => l.carregar()),
              aoSalvar: _mudou,
            ),
          );
        },
      ),
    );
  }
}
