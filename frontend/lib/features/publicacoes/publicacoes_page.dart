import 'dart:async';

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
import '../../shared/widgets/logo_app.dart';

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
  final _selecao = SelecaoPublicacoes();

  SessaoController get _sessao => context.read<SessaoController>();

  /// Advogados escolhidos no filtro: vazio = todos. No escritório com
  /// colegas são os do escritório; sem colegas, os que a conta monitora.
  Set<int> _advogados = {};

  /// O filtro com a escolha de advogados.
  FiltroPublicacoes get _filtroEfetivo {
    final s = _sessao;
    if (s.temColegas) {
      return _filtro.copyWith(escritorio: true, advogados: _advogados);
    }
    if (s.perfisMonitorados.length > 1) {
      return _filtro.copyWith(todosMeus: true, advogados: _advogados);
    }
    return _filtro;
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
    _espera?.cancel();
    _busca.dispose();
    _lista.dispose();
    _selecao.dispose();
    super.dispose();
  }

  void _aplicar(FiltroPublicacoes f) {
    setState(() => _filtro = f);
    _lista.carregar();
  }

  void _pesquisar() {
    _espera?.cancel();
    _aplicar(_filtro.copyWith(q: _busca.text.trim()));
  }

  /// A cada letra digitada, pesquisa de novo (depois de uma pausa curta,
  /// para não pedir ao servidor a cada tecla).
  Timer? _espera;
  void _digitou(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 300), () {
      if (mounted && _busca.text.trim() != _filtro.q) _pesquisar();
    });
  }

  Future<void> _abrirFiltrar() async {
    final s = _sessao;
    final antes = _advogados;
    var escolhidos = _advogados;
    final escritorios = s.conta?.escritoriosDeVerdade ?? const [];
    final escritorioAntes = s.conta?.escritorio.id;
    var escritorio = escritorioAntes;
    final f = await abrirFiltrar(
      context,
      _filtro,
      escritorio: escritorios.length > 1
          ? EscolhaAdvogado(
              opcoes: [
                for (final e in escritorios)
                  OpcaoAdvogado(e.id, e.nome, ValueKey('escritorio-${e.id}')),
              ],
              escolhido: escritorioAntes,
              aoEscolher: (id) => escritorio = id,
            )
          : null,
      advogado: opcoesDeAdvogado(s).length > 1
          ? EscolhaAdvogados(
              opcoes: opcoesDeAdvogado(s),
              escolhidos: _advogados,
              aoEscolher: (ids) => escolhidos = ids,
            )
          : null,
    );
    if (f == null || !mounted) return;
    if (escritorio != null && escritorio != escritorioAntes) {
      // Outro escritório: os perfis e os colegas mudam.
      setState(() => _advogados = {});
      try {
        await s.abrirEscritorio(escritorio!);
      } on ApiException catch (e) {
        if (mounted) mostrarAviso(context, e.mensagem, erro: true);
      }
      if (!mounted) return;
    } else if (escolhidos.length != antes.length ||
        !escolhidos.containsAll(antes)) {
      setState(() => _advogados = escolhidos);
    }
    _aplicar(f);
  }

  Future<void> _abrirOrdenar() async {
    final o = await abrirOrdenar(context, _filtro.ordem);
    if (o != null && mounted) _aplicar(_filtro.copyWith(ordem: o));
  }

  void _limpar() {
    _busca.clear();
    _advogados = {};
    _aplicar(const FiltroPublicacoes());
  }

  /// Arrastar para baixo: lê o Diário de novo (sem internet, só recarrega).
  Future<void> _atualizar() =>
      _sessao.offline ? _lista.carregar() : _sincronizar();

  Future<void> _sincronizar() async {
    final sessao = _sessao;
    try {
      final s = await sessao.repo.sincronizar(sessao.perfil.id, dias: 7);
      if (mounted) mostrarAviso(context, s.descricao);
      await sessao.dadosAlterados();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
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
    final a = _advogados;
    final nomes = [for (final id in a) s.nomeDoPerfil(id)];
    await exportador.lista(
      context,
      titulo: opcoesDeAdvogado(s).length <= 1
          ? 'Publicações de ${s.perfil.nome}'
          : a.isEmpty
          ? (s.temColegas
                ? 'Publicações do escritório'
                : 'Publicações dos seus advogados')
          : 'Publicações de ${nomes.join(', ')}',
      subtitulo: descreverFiltro(_filtro),
      publicacoes: todas,
      baixarOriginal: s.baixarOriginal,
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
          leading: logoNaBarra(context),
          title: const Text('Buscar'),
          actions: [
            const BotaoAjuda(falas: Ajudas.buscar),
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
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('campo-busca-historico'),
                  controller: _busca,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _pesquisar(),
                  onChanged: _digitou,
                  decoration: InputDecoration(
                    hintText: 'Texto, processo, parte ou anotação',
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
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('botao-pesquisar-historico'),
                onPressed: _pesquisar,
                child: const Text('Buscar'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          BotoesFiltrarOrdenar(
            filtrosLigados: f.quantosFiltros + (_advogados.isNotEmpty ? 1 : 0),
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
          titulo: 'Nenhum prazo por vir, chefe',
          texto: 'Não achei prazo nem audiência futura nas publicações que separei.',
        );
      }
      return _filtro.vazio
          ? EstadoVazio(
              icone: Icons.inventory_2_outlined,
              titulo: 'Ainda não separei nada, chefe',
              texto:
                  'Eu leio o Diário sozinho atrás do seu nome ou OAB. O que '
                  'aparecer fica aqui.',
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
              reiniciar: _filtro,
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
/// As opções de advogado do escritório, com o nome de cada um:
/// "Todos", o próprio (com "(eu)") e os colegas.
List<OpcaoAdvogado> opcoesDeAdvogado(SessaoController sessao) {
  final meu = sessao.perfil;
  if (!sessao.temColegas) {
    return [
      for (final p in sessao.perfisMonitorados)
        OpcaoAdvogado(p.id, p.nome, ValueKey('advogado-${p.id}')),
    ];
  }
  return [
    OpcaoAdvogado(meu.id, meu.nome, const Key('advogado-eu')),
    for (final p in sessao.colegasDoEscritorio)
      OpcaoAdvogado(p.id, p.nome, ValueKey('advogado-${p.id}')),
  ];
}
