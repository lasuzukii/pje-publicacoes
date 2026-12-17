import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/ajudas.dart';
import '../../shared/widgets/ajuda.dart';
import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../core/voz.dart';
import '../../data/models/filtros.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/lista_paginada.dart';
import '../../shared/painel_detalhe.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/lista_publicacoes.dart';
import '../../shared/widgets/filtrar_ordenar.dart';
import '../../shared/widgets/salvar.dart';
import '../../shared/widgets/seletores.dart';
import '../publicacoes/publicacao_detalhe_page.dart';
import '../../shared/selecao.dart';
import '../exportar/acoes_selecao.dart';
import '../exportar/exportador_pdf.dart';
import '../../shared/widgets/acao_topo.dart';
import '../../shared/widgets/divisao_arrastavel.dart';
import '../sessao/sessao_controller.dart';
import '../../shared/widgets/logo_app.dart';
import '../../core/raios.dart';

/// Aba "Geral": busca ao vivo no Comunica PJe, feita pelo servidor.
class BuscaPage extends StatefulWidget {
  const BuscaPage({super.key});

  @override
  State<BuscaPage> createState() => _BuscaPageState();
}

class _BuscaPageState extends State<BuscaPage> {
  /// Campo principal: nome do advogado, OAB ou nº do processo.
  final _principal = TextEditingController();
  final _parte = TextEditingController();
  final _processo = TextEditingController();
  final _texto = TextEditingController();
  String _tribunal = '';
  OrdemPublicacoes _ordem = OrdemPublicacoes.dataDesc;

  /// Filtro por categoria nos resultados carregados.
  Set<String> _categorias = {};
  int _pedidoVisto = 0;
  DateTime? _inicio;
  DateTime? _fim;
  String? _erroFormulario;
  FiltroBusca? _filtroAtual;

  /// No celular o formulário recolhe depois de buscar, para os resultados
  /// aparecerem logo; "Alterar busca" abre de novo.
  bool _formAberto = true;

  late final ListaPaginada _lista = ListaPaginada(_buscarPagina)
    ..acompanhar(_sessao.alteracoes);
  final _selecao = SelecaoPublicacoes();

  SessaoController get _sessao => context.read<SessaoController>();

  Future<Pagina> _buscarPagina(int pagina) => _sessao.repo.buscarNoPje(
    _filtroAtual!,
    perfilId: _sessao.perfilOuNulo?.id,
    pagina: pagina,
  );

  @override
  void initState() {
    super.initState();
    for (final c in [_principal, _parte, _processo, _texto]) {
      c.addListener(_camposMudaram);
    }
  }

  /// Redesenha para ligar/desligar o botão Pesquisar enquanto digita.
  void _camposMudaram() {
    if (mounted) setState(() => _erroFormulario = null);
  }

  /// O que falta para poder pesquisar (null = pode pesquisar).
  String? get _falta {
    final erro = _montarFiltro().validar();
    if (erro == null) return null;
    if (erro == 'Escolha a UF da OAB.') {
      return 'Falta a UF da OAB. Ex.: 123456/SP.';
    }
    return erro;
  }

  @override
  void dispose() {
    for (final c in [_principal, _parte, _processo, _texto]) {
      c.dispose();
    }
    _lista.dispose();
    _selecao.dispose();
    super.dispose();
  }

  FiltroBusca _montarFiltro() {
    final t = TermoBusca.interpretar(_principal.text);
    return FiltroBusca(
      nome: t.nome,
      oab: t.oab,
      uf: t.uf,
      parte: _parte.text.trim(),
      processo: t.processo.isNotEmpty ? t.processo : _processo.text.trim(),
      tribunal: _tribunal,
      inicio: _inicio,
      fim: _fim,
      texto: _texto.text.trim(),
    );
  }

  void _buscar() {
    FocusScope.of(context).unfocus();
    final f = _montarFiltro();
    var erro = f.validar();
    if (erro == 'Escolha a UF da OAB.') {
      erro = 'Chefe, preciso da UF junto com a OAB. Ex.: 123456/SP.';
    }
    setState(() => _erroFormulario = erro);
    if (erro != null) return;
    _filtroAtual = f;
    setState(() => _formAberto = false);
    _lista.carregar();
  }

  /// PDF com os resultados já carregados, na ordem e no filtro da tela.
  Future<void> _baixarPdf() => ExportadorPdf.de(context).lista(
    context,
    titulo: 'Busca geral',
    subtitulo: _filtroAtual == null ? '' : descreverBusca(_filtroAtual!),
    publicacoes: _organizar(_lista.itens),
    baixarOriginal: context.read<SessaoController>().baixarOriginal,
  );

  Widget _resumoDaBusca(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      color: tema.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            const Icon(Icons.travel_explore, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                descreverBusca(_filtroAtual!),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _formAberto = true),
              child: const Text('Alterar busca'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cabecalhoCelular(BuildContext context) =>
      _formAberto || _filtroAtual == null
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_formulario(context), const Divider()],
        )
      : _resumoDaBusca(context);

  void _usarMeusDados() {
    final p = _sessao.perfil;
    setState(() {
      _principal.text = p.oab.isNotEmpty ? p.oab : p.nome;
      _erroFormulario = null;
    });
  }

  /// Termo vindo de "Procurar no Diário oficial" (aba Buscar).
  void _receberPedido(SessaoController sessao) {
    if (sessao.pedidoBusca == _pedidoVisto) return;
    _pedidoVisto = sessao.pedidoBusca;
    final termo = sessao.pegarBuscaPendente();
    if (termo == null || termo.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _limpar();
      final t = TermoBusca.interpretar(termo);
      if (t.processo.isNotEmpty || t.oab.isNotEmpty) {
        _principal.text = termo;
      } else {
        _parte.text = termo;
      }
      _buscar();
    });
  }

  void _limpar() {
    for (final c in [_principal, _parte, _processo, _texto]) {
      c.clear();
    }
    setState(() {
      _tribunal = '';
      _inicio = null;
      _fim = null;
      _erroFormulario = null;
      _filtroAtual = null;
      _formAberto = true;
    });
    _lista.limpar();
  }

  Future<void> _periodo() async {
    final r = await escolherPeriodo(
      context,
      inicio: _inicio,
      fim: _fim,
      maxDias: FiltroBusca.maxDiasSemFiltro,
    );
    if (r == null) return;
    setState(() {
      _inicio = r.start;
      _fim = r.end;
    });
  }

  Future<void> _escolherTribunal() async {
    final t = await escolherTribunal(context, _tribunal);
    if (t != null) setState(() => _tribunal = t);
  }

  Widget? _acaoDoItem(Publicacao p) {
    if (_sessao.perfilOuNulo == null) return null;
    return BotaoSalvar(
      publicacao: p,
      aoMudar: (nova) {
        _lista.substituir(nova);
        avisarSalva(context, p, nova);
        _sessao.atualizarContadores();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    _receberPedido(sessao);
    return LayoutBuilder(
      builder: (context, c) {
        // Depois da 1ª busca no computador: a barra e os resultados ficam
        // na coluna da lista e a publicação aberta na coluna da direita.
        final modoLista =
            !sessao.offline &&
            c.maxWidth >= larguraListaDetalhe &&
            !_formAberto &&
            _filtroAtual != null;
        final tela = _tela(context, sessao, modoLista: modoLista);
        return modoLista ? ListaComDetalhe(lista: tela) : tela;
      },
    );
  }

  Widget _tela(
    BuildContext context,
    SessaoController sessao, {
    required bool modoLista,
  }) {
    return Scaffold(
      appBar: AppBar(
        leading: logoNaBarra(context),
        title: const Text('Geral'),
        actions: [
          const BotaoAjuda(falas: Ajudas.geral),
          ListenableBuilder(
            listenable: _lista,
            builder: (context, _) => AcaoTopo(
              key: const Key('busca-pdf'),
              icone: Icons.picture_as_pdf_outlined,
              rotulo: 'PDF',
              dica: 'Baixar PDF desta lista',
              aoTocar: _lista.itens.isEmpty ? null : _baixarPdf,
            ),
          ),
          BotaoSelecionar(selecao: _selecao),
        ],
      ),
      bottomNavigationBar: BarraSelecao(
        selecao: _selecao,
        titulo: 'Busca geral',
        todas: () => _lista.itens,
        aoAlterar: (novas) => novas.forEach(_lista.substituir),
      ),
      body: sessao.offline
          ? EstadoVazio(
              icone: Icons.wifi_off,
              titulo: 'A busca geral precisa de internet',
              texto:
                  'Sem conexão eu não consigo pesquisar no Diário oficial, '
                  'chefe. Mas posso procurar no que já separei, na aba '
                  'Buscar.',
              acao: FilledButton.icon(
                onPressed: () =>
                    context.read<SessaoController>().tentarReconectar(),
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar reconectar'),
              ),
            )
          : LayoutBuilder(
              builder: (context, c) {
                final largo = c.maxWidth >= larguraListaDetalhe;
                return ListenableBuilder(
                  listenable: _lista,
                  builder: (context, _) {
                    if (modoLista) {
                      // O formulário vira uma faixa no topo da lista.
                      return Column(
                        children: [
                          _resumoDaBusca(context),
                          Expanded(
                            child: _resultado(context, cabecalhoForm: false),
                          ),
                        ],
                      );
                    }
                    if (largo) {
                      return DivisaoArrastavel(
                        nome: 'geral-formulario',
                        fracaoInicial: .34,
                        esquerda: SingleChildScrollView(
                          child: _formulario(context),
                        ),
                        direita: _resultado(context, cabecalhoForm: false),
                      );
                    }
                    return LarguraLimitada(
                      child: _resultado(context, cabecalhoForm: true),
                    );
                  },
                );
              },
            ),
    );
  }

  /// Filtra pelas categorias escolhidas e ordena (itens já carregados).
  List<Publicacao> _organizar(List<Publicacao> itens) => ordenarLista(
    _categorias.isEmpty
        ? itens
        : [
            for (final p in itens)
              if (_categorias.contains(p.categoria.id)) p,
          ],
    _ordem,
  );

  Future<void> _abrirFiltrar() async {
    final f = await abrirFiltrar(
      context,
      FiltroPublicacoes(categorias: _categorias),
      semTribunalEPeriodo: true,
      mostrarNaoLidas: false,
    );
    if (f != null && mounted) setState(() => _categorias = f.categorias);
  }

  Future<void> _abrirOrdenar() async {
    final o = await abrirOrdenar(context, _ordem);
    if (o != null && mounted) setState(() => _ordem = o);
  }

  Widget _formulario(BuildContext context) {
    final tema = Theme.of(context);
    final temPerfil = context.watch<SessaoController>().perfilOuNulo != null;
    final falta = _falta;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('busca-principal'),
            controller: _principal,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _buscar(),
            decoration: const InputDecoration(
              labelText: 'Nome, OAB ou nº do processo',
              hintText:
                  'Ex.: Maria Souza · 123456/SP · 0001234-56.2026.8.26.0100',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          if (temPerfil) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _usarMeusDados,
                icon: const Icon(Icons.person_search_outlined),
                label: const Text('Usar meus dados'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('busca-parte'),
            controller: _parte,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome da parte'),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              InputChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: Text(
                  _inicio == null ? 'Últimos 30 dias' : periodo(_inicio, _fim),
                ),
                selected: _inicio != null,
                onPressed: _periodo,
                onDeleted: _inicio == null
                    ? null
                    : () => setState(() {
                        _inicio = null;
                        _fim = null;
                      }),
                deleteButtonTooltipMessage: 'Remover período',
              ),
              InputChip(
                avatar: const Icon(Icons.account_balance_outlined, size: 18),
                label: Text(
                  _tribunal.isEmpty ? 'Todos os tribunais' : _tribunal,
                ),
                selected: _tribunal.isNotEmpty,
                onPressed: _escolherTribunal,
                onDeleted: _tribunal.isEmpty
                    ? null
                    : () => setState(() => _tribunal = ''),
                deleteButtonTooltipMessage: 'Remover tribunal',
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('busca-texto'),
            controller: _texto,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _buscar(),
            decoration: const InputDecoration(labelText: 'Palavra no texto'),
          ),
          if (_erroFormulario != null) ...[
            const SizedBox(height: 4),
            Text(
              _erroFormulario!,
              key: const Key('busca-erro'),
              style: TextStyle(color: tema.colorScheme.error),
            ),
          ],
          const SizedBox(height: 12),
          if (falta != null && _erroFormulario == null) ...[
            Text(
              falta,
              key: const Key('busca-falta'),
              textAlign: TextAlign.center,
              style: tema.textTheme.bodySmall?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
          ],
          FilledButton.icon(
            key: const Key('botao-buscar-pje'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _lista.carregando || falta != null ? null : _buscar,
            icon: const Icon(Icons.travel_explore),
            label: const Text('Pesquisar no Diário agora'),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _limpar,
              child: const Text('Limpar campos'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultado(BuildContext context, {required bool cabecalhoForm}) {
    final l = _lista;
    Widget? estado;
    if (l.carregando) {
      estado = const Padding(
        padding: EdgeInsets.all(32),
        child: Carregando(mensagem: 'Pesquisando no Diário oficial, chefe...'),
      );
    } else if (l.erro != null) {
      estado = EstadoErro(erro: l.erro!, aoTentarDeNovo: l.carregar);
    } else if (!l.carregouAlgumaVez) {
      estado = const EstadoVazio(
        icone: Icons.travel_explore,
        titulo: 'Pesquisa ao vivo no Diário oficial',
        texto:
            'Procuro por advogado, OAB, parte ou processo, mesmo o que não '
            'é seu. O que você salvar fica guardado; o resto sai depois de 60 dias.',
      );
    } else if (l.itens.isEmpty) {
      estado = const EstadoVazio(
        icone: Icons.search_off,
        titulo: 'Nada encontrado no PJe',
        texto: Voz.nadaNaBusca,
      );
    }

    final contagem = l.carregouAlgumaVez && l.itens.isNotEmpty && !l.carregando
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: Raios.bPequeno,
                  ),
                  child: Text(
                    'Ao vivo do PJe',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                Text(
                  l.temMais
                      ? '${l.itens.length} resultados (há mais)'
                      : plural(l.itens.length, 'resultado', 'resultados'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(width: double.infinity, height: 4),
                BotoesFiltrarOrdenar(
                  filtrosLigados: _categorias.length,
                  aoFiltrar: _abrirFiltrar,
                  ordem: _ordem,
                  aoOrdenar: _abrirOrdenar,
                ),
                if (_ordem == OrdemPublicacoes.prazo &&
                    _organizar(l.itens).isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Nenhum resultado carregado tem prazo ou audiência por vir.',
                      key: const Key('aviso-ordem-prazo'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          )
        : null;

    if (estado != null) {
      if (!cabecalhoForm) return estado;
      return ListView(children: [_cabecalhoCelular(context), estado]);
    }
    return ListaPublicacoes(
      selecao: _selecao,
      lista: l,
      buscaLocal: true,
      reiniciar: _filtroAtual,
      ordenar: _ordem == OrdemPublicacoes.dataDesc && _categorias.isEmpty
          ? null
          : _organizar,
      aoTocar: (p) => abrirDetalhe(context, p, aoAlterar: l.substituir),
      acaoDoItem: _acaoDoItem,
      cabecalho: cabecalhoForm
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [_cabecalhoCelular(context), ?contagem],
            )
          : contagem,
    );
  }
}
