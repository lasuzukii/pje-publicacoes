import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/filtros.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/lista_paginada.dart';
import '../../shared/recarregar_ao_mudar.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/lista_publicacoes.dart';
import '../../shared/widgets/seletores.dart';
import '../sessao/sessao_controller.dart';
import '../exportar/exportador_pdf.dart';
import 'publicacao_detalhe_page.dart';

/// Histórico salvo do perfil, com busca por texto e filtros.
class PublicacoesPage extends StatefulWidget {
  const PublicacoesPage({super.key});

  @override
  State<PublicacoesPage> createState() => _PublicacoesPageState();
}

class _PublicacoesPageState extends State<PublicacoesPage>
    with RecarregarAoMudarDados {
  final _busca = TextEditingController();
  FiltroPublicacoes _filtro = const FiltroPublicacoes();
  late final ListaPaginada _lista = ListaPaginada(_buscarPagina);
  bool _sincronizando = false;

  SessaoController get _sessao => context.read<SessaoController>();

  Future<Pagina> _buscarPagina(int pagina) {
    final s = _sessao;
    return s.repo.listarPublicacoes(s.perfil.id, _filtro, pagina: pagina);
  }

  @override
  void recarregar() => _lista.carregar();

  @override
  void dispose() {
    _busca.dispose();
    _lista.dispose();
    super.dispose();
  }

  void _aplicar(FiltroPublicacoes f) {
    setState(() => _filtro = f);
    _lista.carregar();
  }

  void _pesquisar() => _aplicar(_filtro.copyWith(q: _busca.text.trim()));

  Future<void> _periodo() async {
    final r = await escolherPeriodo(context,
        inicio: _filtro.inicio, fim: _filtro.fim);
    if (r == null) return;
    _aplicar(_filtro.copyWith(inicio: () => r.start, fim: () => r.end));
  }

  Future<void> _tribunal() async {
    final t = await escolherTribunal(context, _filtro.tribunal);
    if (t == null) return;
    _aplicar(_filtro.copyWith(tribunal: t));
  }

  void _limpar() {
    _busca.clear();
    _aplicar(const FiltroPublicacoes());
  }

  Future<void> _sincronizar() async {
    final sessao = _sessao;
    setState(() => _sincronizando = true);
    try {
      final s = await sessao.repo.sincronizar(sessao.perfil.id, dias: 7);
      if (mounted) mostrarAviso(context, s.descricao);
      await sessao.dadosAlterados();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _sincronizando = false);
    }
  }

  Future<void> _baixarPdf() async {
    final s = _sessao;
    final exportador = ExportadorPdf.de(context);
    // Junta todas as páginas do filtro atual (até 500).
    final todas = <Publicacao>[];
    try {
      for (var pagina = 1; pagina <= 5; pagina++) {
        final pag = await s.repo.listarPublicacoes(s.perfil.id, _filtro,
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
        titulo: 'Publicações de ${s.perfil.nome}',
        subtitulo: descreverFiltro(_filtro),
        publicacoes: todas);
  }

  void _abrir(Publicacao p) => abrirDetalhe(context, p, aoAlterar: _lista.substituir);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Publicações'),
        actions: [
          IconButton(
            tooltip: 'Baixar PDF desta lista',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _baixarPdf,
          ),
          IconButton(
            tooltip: context.watch<SessaoController>().offline
                ? 'Sem internet: Atualizar volta quando a conexão voltar'
                : 'Atualizar (buscar novas no PJe)',
            onPressed: _sincronizando || context.watch<SessaoController>().offline
                ? null
                : _sincronizar,
            icon: _sincronizando
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: LarguraLimitada(
        child: Column(children: [
          _filtros(context),
          Expanded(
            child: ListenableBuilder(
              listenable: _lista,
              builder: (context, _) => _resultado(),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _filtros(BuildContext context) {
    final f = _filtro;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          key: const Key('campo-busca-historico'),
          controller: _busca,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _pesquisar(),
          decoration: InputDecoration(
            hintText: 'Palavra, nº do processo ou nome da parte',
            prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: ListenableBuilder(
              listenable: _busca,
              builder: (_, _) => _busca.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: 'Limpar busca',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _busca.clear();
                        _pesquisar();
                      },
                    ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InputChip(
              avatar: const Icon(Icons.date_range, size: 18),
              label: Text(periodo(f.inicio, f.fim)),
              selected: f.inicio != null,
              onPressed: _periodo,
              onDeleted: f.inicio == null
                  ? null
                  : () => _aplicar(f.copyWith(inicio: () => null, fim: () => null)),
              deleteButtonTooltipMessage: 'Remover período',
            ),
            InputChip(
              avatar: const Icon(Icons.account_balance_outlined, size: 18),
              label: Text(f.tribunal.isEmpty ? 'Tribunal' : f.tribunal),
              selected: f.tribunal.isNotEmpty,
              onPressed: _tribunal,
              onDeleted: f.tribunal.isEmpty
                  ? null
                  : () => _aplicar(f.copyWith(tribunal: '')),
              deleteButtonTooltipMessage: 'Remover tribunal',
            ),
            FilterChip(
              label: const Text('Não lidas'),
              selected: f.somenteNaoLidas,
              onSelected: (v) => _aplicar(f.copyWith(somenteNaoLidas: v)),
            ),
            FilterChip(
              avatar: const Icon(Icons.bookmark_border, size: 18),
              label: const Text('Salvas'),
              selected: f.somenteFavoritas,
              onSelected: (v) => _aplicar(f.copyWith(somenteFavoritas: v)),
            ),
            if (!f.vazio)
              TextButton(onPressed: _limpar, child: const Text('Limpar filtros')),
          ],
        ),
      ]),
    );
  }

  Widget _resultado() {
    final l = _lista;
    if (l.carregando && !l.carregouAlgumaVez) {
      return const Carregando(mensagem: 'Carregando publicações...');
    }
    if (l.erro != null) {
      return EstadoErro(erro: l.erro!, aoTentarDeNovo: l.carregar);
    }
    if (l.itens.isEmpty && !l.carregando) {
      return _filtro.vazio
          ? EstadoVazio(
              icone: Icons.inbox_outlined,
              titulo: 'Nenhuma publicação salva ainda',
              texto: 'Toque em Atualizar para buscar no PJe as publicações '
                  'com seu nome ou OAB.',
              acao: context.watch<SessaoController>().offline ? null : FilledButton.icon(
                onPressed: _sincronizando ? null : _sincronizar,
                icon: const Icon(Icons.sync),
                label: const Text('Atualizar'),
              ),
            )
          : EstadoVazio(
              icone: Icons.search_off,
              titulo: 'Nada encontrado',
              texto: 'Nenhuma publicação com esses filtros. Tente outras '
                  'palavras ou um período maior.',
              acao: OutlinedButton(
                  onPressed: _limpar, child: const Text('Limpar filtros')),
            );
    }
    return Column(children: [
      if (l.carregando) const LinearProgressIndicator(),
      Expanded(
        child: RefreshIndicator(
          onRefresh: l.carregar,
          child: ListaPublicacoes(
            lista: l,
            aoTocar: _abrir,
            aoSalvar: (p) {
              l.substituir(p);
              if (_filtro.somenteFavoritas && !p.favorita) l.carregar();
            },
            cabecalho: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                plural(l.total, 'publicação', 'publicações'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
