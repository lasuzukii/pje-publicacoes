import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/ajudas.dart';
import '../../shared/widgets/ajuda.dart';
import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../core/voz.dart';
import '../../data/models/filtros.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/lista_paginada.dart';
import '../../shared/painel_detalhe.dart';
import '../../shared/recarregar_ao_mudar.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/filtrar_ordenar.dart';
import '../../core/prazos.dart';
import '../../shared/widgets/lista_publicacoes.dart';
import '../sessao/sessao_controller.dart';
import '../exportar/acoes_selecao.dart';
import '../exportar/exportador_pdf.dart';
import '../../shared/selecao.dart';
import 'publicacao_detalhe_page.dart';
import '../../shared/widgets/acao_topo.dart';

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
  late final ListaPaginada _lista = ListaPaginada(_buscarPagina)
    ..acompanhar(_sessao.alteracoes);
  bool _sincronizando = false;
  final _selecao = SelecaoPublicacoes();

  SessaoController get _sessao => context.read<SessaoController>();

  /// Advogado escolhido no escritório: null = todos; o id do próprio perfil
  /// = só as suas; outro id = só as daquele colega.
  int? _advogado;

  /// O filtro com a escolha de advogado (só vale em escritório com colegas).
  FiltroPublicacoes get _filtroEfetivo {
    final s = _sessao;
    if (!s.temColegas) return _filtro;
    final a = _advogado;
    if (a == null) return _filtro.copyWith(escritorio: true);
    if (a == s.perfil.id) return _filtro;
    return _filtro.copyWith(advogados: {a});
  }

  void _escolherAdvogado(int? id) {
    setState(() => _advogado = id);
    _lista.carregar();
  }

  Future<Pagina> _buscarPagina(int pagina) {
    final s = _sessao;
    return s.repo.listarPublicacoes(
      s.perfil.id,
      _filtroEfetivo,
      pagina: pagina,
    );
  }

  @override
  void recarregar() => _lista.carregar();

  @override
  void dispose() {
    _busca.dispose();
    _lista.dispose();
    _selecao.dispose();
    super.dispose();
  }

  void _aplicar(FiltroPublicacoes f) {
    setState(() => _filtro = f);
    _lista.carregar();
  }

  void _pesquisar() => _aplicar(_filtro.copyWith(q: _busca.text.trim()));

  Future<void> _abrirFiltrar() async {
    final f = await abrirFiltrar(context, _filtro);
    if (f != null && mounted) _aplicar(f);
  }

  Future<void> _abrirOrdenar() async {
    final o = await abrirOrdenar(context, _filtro.ordem);
    if (o != null && mounted) _aplicar(_filtro.copyWith(ordem: o));
  }

  void _limpar() {
    _busca.clear();
    _aplicar(const FiltroPublicacoes());
  }

  /// Arrastar para baixo: lê o Diário de novo (sem internet, só recarrega).
  Future<void> _atualizar() =>
      _sessao.offline ? _lista.carregar() : _sincronizar();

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
        final pag = await s.repo.listarPublicacoes(
          s.perfil.id,
          _filtroEfetivo,
          pagina: pagina,
          itensPorPagina: 100,
        );
        todas.addAll(pag.itens);
        if (!pag.temMais) break;
      }
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
      return;
    }
    if (!mounted) return;
    final a = _advogado;
    await exportador.lista(
      context,
      titulo: !s.temColegas || a == s.perfil.id
          ? 'Publicações de ${s.perfil.nome}'
          : a == null
          ? 'Publicações do escritório'
          : 'Publicações de ${s.nomeDoPerfil(a)}',
      subtitulo: descreverFiltro(_filtro),
      publicacoes: todas,
    );
  }

  void _abrir(Publicacao p) =>
      abrirDetalhe(context, p, aoAlterar: _lista.substituir);

  @override
  Widget build(BuildContext context) {
    // No computador, a barra fica na coluna da lista; a publicação
    // aberta ocupa a coluna da direita com as ações dela.
    return ListaComDetalhe(
      lista: Scaffold(
        appBar: AppBar(
          title: const Text('Buscar'),
          actions: [
            const BotaoAjuda(falas: Ajudas.buscar),
            // No computador não há "puxar para baixo": botão Atualizar.
            if (telaLarga(context))
              AcaoTopo(
                key: const Key('publicacoes-atualizar-topo'),
                icone: Icons.refresh,
                rotulo: 'Atualizar',
                dica: 'Procurar publicações novas',
                aoTocar: _sincronizando ? null : _atualizar,
              ),
            AcaoTopo(
              icone: Icons.picture_as_pdf_outlined,
              rotulo: 'PDF',
              dica: 'Baixar PDF desta lista',
              aoTocar: _baixarPdf,
            ),
            BotaoSelecionar(selecao: _selecao),
            const SizedBox(width: 4),
          ],
        ),
        bottomNavigationBar: BarraSelecao(
          selecao: _selecao,
          titulo: 'Publicações selecionadas',
          todas: () => _lista.itens,
          aoAlterar: (novas) => novas.forEach(_lista.substituir),
        ),
        body: LarguraLimitada(
          child: Column(
            children: [
              _filtros(context),
              Expanded(
                child: ListenableBuilder(
                  listenable: _lista,
                  builder: (context, _) => _resultado(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filtros(BuildContext context) {
    final f = _filtro;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('campo-busca-historico'),
            controller: _busca,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _pesquisar(),
            decoration: InputDecoration(
              hintText: 'Texto, processo ou anotação',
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
          if (context.watch<SessaoController>().temColegas) ...[
            const SizedBox(height: 8),
            _EscolhaAdvogado(
              escolhido: _advogado,
              aoEscolher: _escolherAdvogado,
            ),
          ],
          const SizedBox(height: 8),
          BotoesFiltrarOrdenar(
            filtrosLigados: f.quantosFiltros,
            aoFiltrar: _abrirFiltrar,
            ordem: f.ordem,
            aoOrdenar: _abrirOrdenar,
          ),
        ],
      ),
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
      if (_filtro.ordem == OrdemPublicacoes.prazo && _filtro.vazio) {
        return const EstadoVazio(
          icone: Icons.event_available_outlined,
          titulo: 'Nenhum prazo por vir, doutor',
          texto: 'Não achei prazo nem audiência futura nas publicações que separei.',
        );
      }
      return _filtro.vazio
          ? EstadoVazio(
              icone: Icons.inventory_2_outlined,
              titulo: 'Ainda não separei nada, chefe',
              texto:
                  'Arraste a lista para baixo ou toque em Atualizar e eu leio '
                  'o Diário atrás do seu nome ou OAB.',
              acao: context.watch<SessaoController>().offline
                  ? null
                  : FilledButton.icon(
                      onPressed: _sincronizando ? null : _sincronizar,
                      key: const Key('publicacoes-atualizar'),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Atualizar'),
                    ),
            )
          : EstadoVazio(
              icone: Icons.search_off,
              titulo: 'Nada encontrado',
              texto: _filtro.q.trim().isEmpty
                  ? 'Nenhuma publicação com esses filtros. Tente um período '
                        'maior.'
                  : Voz.nadaNoGuardado,
              acao: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (_filtro.q.trim().isNotEmpty)
                    FilledButton.icon(
                      key: const Key('procurar-no-diario'),
                      onPressed: () => context
                          .read<SessaoController>()
                          .pedirBuscaNoPje(_filtro.q),
                      icon: const Icon(Icons.travel_explore),
                      label: const Text('Procurar no Diário oficial'),
                    ),
                  OutlinedButton(
                    onPressed: _limpar,
                    child: const Text('Limpar filtros'),
                  ),
                ],
              ),
            );
    }
    return Column(
      children: [
        if (l.carregando) const LinearProgressIndicator(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _atualizar,
            child: ListaPublicacoes(
              selecao: _selecao,
              lista: l,
              // Garante a ordem mesmo com servidor antigo (que ignora `ordem`).
              ordenar: _filtro.ordem == OrdemPublicacoes.dataDesc
                  ? null
                  : (itens) => ordenarLista(itens, _filtro.ordem),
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
      ],
    );
  }
}

/// "Todos · Eu · Dr. João...": de quem são as publicações na pesquisa do
/// escritório. Cada pessoa continua no próprio perfil.
class _EscolhaAdvogado extends StatelessWidget {
  const _EscolhaAdvogado({required this.escolhido, required this.aoEscolher});

  final int? escolhido;
  final ValueChanged<int?> aoEscolher;

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final meu = sessao.perfil.id;
    final colegas = [
      for (final p in sessao.perfis)
        if (p.id != meu) p,
    ];
    Widget opcao(String rotulo, int? id, Key key) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        key: key,
        label: Text(rotulo),
        selected: escolhido == id,
        onSelected: (_) => aoEscolher(id),
      ),
    );
    return Semantics(
      label: 'Advogado',
      child: SingleChildScrollView(
        key: const Key('filtro-advogado'),
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            opcao('Todos', null, const Key('advogado-todos')),
            opcao('Minhas', meu, const Key('advogado-eu')),
            for (final p in colegas)
              opcao(p.nome, p.id, ValueKey('advogado-${p.id}')),
          ],
        ),
      ),
    );
  }
}
