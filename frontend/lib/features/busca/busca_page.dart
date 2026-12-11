import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constantes.dart';
import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/filtros.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/lista_paginada.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/lista_publicacoes.dart';
import '../../shared/widgets/seletores.dart';
import '../publicacoes/publicacao_detalhe_page.dart';
import '../sessao/sessao_controller.dart';

/// "Buscar no PJe": busca ao vivo no Comunica PJe, feita pelo servidor.
class BuscaPage extends StatefulWidget {
  const BuscaPage({super.key});

  @override
  State<BuscaPage> createState() => _BuscaPageState();
}

class _BuscaPageState extends State<BuscaPage> {
  final _nome = TextEditingController();
  final _oab = TextEditingController();
  final _parte = TextEditingController();
  final _processo = TextEditingController();
  final _texto = TextEditingController();
  String _uf = '';
  String _tribunal = '';
  DateTime? _inicio;
  DateTime? _fim;
  String? _erroFormulario;
  FiltroBusca? _filtroAtual;
  final Set<int> _salvando = {};

  /// No celular o formulário recolhe depois de buscar, para os resultados
  /// aparecerem logo; "Alterar busca" abre de novo.
  bool _formAberto = true;

  late final ListaPaginada _lista = ListaPaginada(_buscarPagina);

  SessaoController get _sessao => context.read<SessaoController>();

  Future<Pagina> _buscarPagina(int pagina) => _sessao.repo.buscarNoPje(
        _filtroAtual!,
        perfilId: _sessao.perfilOuNulo?.id,
        pagina: pagina,
      );

  @override
  void dispose() {
    for (final c in [_nome, _oab, _parte, _processo, _texto]) {
      c.dispose();
    }
    _lista.dispose();
    super.dispose();
  }

  FiltroBusca _montarFiltro() => FiltroBusca(
        nome: _nome.text.trim(),
        oab: _oab.text.trim(),
        uf: _uf,
        parte: _parte.text.trim(),
        processo: _processo.text.trim(),
        tribunal: _tribunal,
        inicio: _inicio,
        fim: _fim,
        texto: _texto.text.trim(),
      );

  void _buscar() {
    FocusScope.of(context).unfocus();
    final f = _montarFiltro();
    final erro = f.validar();
    setState(() => _erroFormulario = erro);
    if (erro != null) return;
    _filtroAtual = f;
    setState(() => _formAberto = false);
    _lista.carregar();
  }

  String _descreverFiltro(FiltroBusca f) => [
        if (f.nome.isNotEmpty) f.nome,
        if (f.oab.isNotEmpty) 'OAB ${f.oab}/${f.uf}',
        if (f.parte.isNotEmpty) 'Parte: ${f.parte}',
        if (f.processo.isNotEmpty) 'Processo ${f.processo}',
        if (f.tribunal.isNotEmpty) f.tribunal,
        f.inicio == null ? 'Últimos 30 dias' : periodo(f.inicio, f.fim),
        if (f.texto.isNotEmpty) '"${f.texto}"',
      ].join(' · ');

  Widget _resumoDaBusca(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      color: tema.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(children: [
          const Icon(Icons.travel_explore, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_descreverFiltro(_filtroAtual!),
                maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          TextButton(
            onPressed: () => setState(() => _formAberto = true),
            child: const Text('Alterar busca'),
          ),
        ]),
      ),
    );
  }

  Widget _cabecalhoCelular(BuildContext context) =>
      _formAberto || _filtroAtual == null
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _formulario(context),
              const Divider(),
            ])
          : _resumoDaBusca(context);

  void _usarMeusDados() {
    final p = _sessao.perfil;
    setState(() {
      _nome.text = p.nome;
      _oab.text = p.oabNumero;
      _uf = p.oabUf;
      _erroFormulario = null;
    });
  }

  void _limpar() {
    for (final c in [_nome, _oab, _parte, _processo, _texto]) {
      c.clear();
    }
    setState(() {
      _uf = '';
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
    final r = await escolherPeriodo(context,
        inicio: _inicio, fim: _fim, maxDias: FiltroBusca.maxDiasSemFiltro);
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

  Future<void> _salvar(Publicacao p) async {
    final sessao = _sessao;
    final perfil = sessao.perfilOuNulo;
    if (perfil == null) return;
    setState(() => _salvando.add(p.id));
    try {
      final nova = await sessao.repo.salvarPublicacao(perfil.id, p.id);
      _lista.substituir(nova);
      if (mounted) mostrarAviso(context, 'Publicação salva no seu perfil.');
      await sessao.dadosAlterados();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _salvando.remove(p.id));
    }
  }

  Widget? _acaoDoItem(Publicacao p) {
    if (_sessao.perfilOuNulo == null) return null;
    if (p.salva) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Icon(Icons.bookmark, semanticLabel: 'Já salva no perfil'),
      );
    }
    if (_salvando.contains(p.id)) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox.square(
            dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    return IconButton(
      tooltip: 'Salvar no meu perfil',
      icon: const Icon(Icons.bookmark_add_outlined),
      onPressed: () => _salvar(p),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Buscar no PJe')),
      body: LayoutBuilder(builder: (context, c) {
        final largo = c.maxWidth >= 1000;
        return ListenableBuilder(
          listenable: _lista,
          builder: (context, _) {
            if (largo) {
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 380,
                  child: SingleChildScrollView(child: _formulario(context)),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _resultado(context, cabecalhoForm: false)),
              ]);
            }
            return LarguraLimitada(
                child: _resultado(context, cabecalhoForm: true));
          },
        );
      }),
    );
  }

  Widget _formulario(BuildContext context) {
    final temPerfil = context.watch<SessaoController>().perfilOuNulo != null;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Pesquisa direto no Comunica PJe. Sem período, procura nos últimos '
          '30 dias. Sem nome, OAB, parte ou processo, o período pode ter até '
          '${FiltroBusca.maxDiasSemFiltro} dias.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (temPerfil) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: _usarMeusDados,
              icon: const Icon(Icons.person_search_outlined),
              label: const Text('Usar meus dados'),
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          key: const Key('busca-nome'),
          controller: _nome,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
              labelText: 'Nome do advogado', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            flex: 3,
            child: TextField(
              key: const Key('busca-oab'),
              controller: _oab,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Nº da OAB', border: OutlineInputBorder()),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: DropdownButtonFormField<String>(
              key: const Key('busca-uf'),
              initialValue: _uf.isEmpty ? null : _uf,
              isExpanded: true,
              decoration: const InputDecoration(
                  labelText: 'UF', border: OutlineInputBorder()),
              items: [
                for (final uf in Constantes.ufs)
                  DropdownMenuItem(value: uf, child: Text(uf)),
              ],
              onChanged: (v) => setState(() => _uf = v ?? ''),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          key: const Key('busca-parte'),
          controller: _parte,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
              labelText: 'Nome da parte', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('busca-processo'),
          controller: _processo,
          decoration: const InputDecoration(
              labelText: 'Nº do processo',
              hintText: '0000000-00.0000.0.00.0000',
              border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          InputChip(
            avatar: const Icon(Icons.date_range, size: 18),
            label: Text(_inicio == null ? 'Últimos 30 dias' : periodo(_inicio, _fim)),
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
            label: Text(_tribunal.isEmpty ? 'Todos os tribunais' : _tribunal),
            selected: _tribunal.isNotEmpty,
            onPressed: _escolherTribunal,
            onDeleted:
                _tribunal.isEmpty ? null : () => setState(() => _tribunal = ''),
            deleteButtonTooltipMessage: 'Remover tribunal',
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          key: const Key('busca-texto'),
          controller: _texto,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _buscar(),
          decoration: const InputDecoration(
              labelText: 'Palavra no texto (opcional)',
              helperText: 'Funciona melhor junto com nome, OAB ou tribunal',
              helperMaxLines: 2,
              border: OutlineInputBorder()),
        ),
        if (_erroFormulario != null) ...[
          const SizedBox(height: 12),
          Text(_erroFormulario!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('botao-buscar-pje'),
          onPressed: _lista.carregando ? null : _buscar,
          icon: const Icon(Icons.travel_explore),
          label: const Text('Buscar no PJe'),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(onPressed: _limpar, child: const Text('Limpar campos')),
        ),
      ]),
    );
  }

  Widget _resultado(BuildContext context, {required bool cabecalhoForm}) {
    final l = _lista;
    Widget? estado;
    if (l.carregando) {
      estado = const Padding(
        padding: EdgeInsets.all(32),
        child: Carregando(mensagem: 'Consultando o PJe...'),
      );
    } else if (l.erro != null) {
      estado = EstadoErro(erro: l.erro!, aoTentarDeNovo: l.carregar);
    } else if (!l.carregouAlgumaVez) {
      estado = const EstadoVazio(
        icone: Icons.travel_explore,
        titulo: 'Busque direto no PJe',
        texto: 'Encontre publicações por advogado, OAB, parte ou processo e '
            'salve as que interessam no seu perfil.',
      );
    } else if (l.itens.isEmpty) {
      estado = const EstadoVazio(
        icone: Icons.search_off,
        titulo: 'Nada encontrado no PJe',
        texto: 'Confira os dados ou tente um período maior.',
      );
    }

    final contagem = l.carregouAlgumaVez && l.itens.isNotEmpty && !l.carregando
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text(
              l.temMais
                  ? '${l.itens.length} resultados (há mais)'
                  : plural(l.itens.length, 'resultado', 'resultados'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          )
        : null;

    if (estado != null) {
      if (!cabecalhoForm) return estado;
      return ListView(children: [_cabecalhoCelular(context), estado]);
    }
    return ListaPublicacoes(
      lista: l,
      aoTocar: (p) => abrirDetalhe(context, p, aoAlterar: l.substituir),
      acaoDoItem: _acaoDoItem,
      cabecalho: cabecalhoForm
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _cabecalhoCelular(context),
              ?contagem,
            ])
          : contagem,
    );
  }
}
