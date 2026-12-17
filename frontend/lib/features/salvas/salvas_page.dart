import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/ajudas.dart';
import '../../shared/widgets/ajuda.dart';
import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/acompanhamento.dart';
import '../../data/models/filtros.dart';
import '../../data/models/pasta.dart';
import '../../shared/recarregar_ao_mudar.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/lista_com_busca.dart';
import '../../shared/widgets/salvar.dart';
import '../sessao/sessao_controller.dart';
import 'acompanhamento.dart';
import 'lista_filtrada_page.dart';
import '../../data/models/perfil.dart';
import '../../shared/widgets/logo_app.dart';
import '../../core/raios.dart';

/// A partir desta largura (computador, site), Pastas, Processos e Clientes
/// aparecem lado a lado em três colunas em vez de abas.
const larguraSalvasColunas = 900.0;

/// Aba "Salvas", em três partes: Pastas (com cor e contagem, todas as salvas e
/// as sem pasta), Processos acompanhados e Clientes acompanhados. No celular
/// são abas; em tela larga, três colunas lado a lado.
class SalvasPage extends StatefulWidget {
  const SalvasPage({super.key});

  @override
  State<SalvasPage> createState() => _SalvasPageState();
}

class _SalvasPageState extends State<SalvasPage>
    with RecarregarAoMudarDados, SingleTickerProviderStateMixin {
  late final TabController _abas = TabController(length: 3, vsync: this)
    ..addListener(() {
      if (mounted) setState(() {}); // o botão flutuante muda com a aba
    });

  /// Processos e clientes acompanhados dos advogados mostrados, um item por
  /// processo (ou cliente) mesmo quando mais de um advogado acompanha.
  List<AcompanhadoPorAdvogados<ProcessoAcompanhado>>? _processos;
  List<AcompanhadoPorAdvogados<ClienteAcompanhado>>? _clientes;

  @override
  void dispose() {
    _abas.dispose();
    super.dispose();
  }

  /// Pastas dos advogados escolhidos (cada pasta é de um advogado).
  List<(Perfil, Pasta)>? _pastas;

  /// Advogados escolhidos no filtro (vazio = todos os da conta). Enquanto a
  /// pessoa não escolhe, mostra só o advogado aberto na sessão.
  Set<int>? _escolhidos;
  Set<int> get _advogados => _escolhidos ?? {_sessao.perfil.id};

  List<Perfil> get _meus => _sessao.perfisMonitorados;
  bool get _varios => _meus.length > 1;

  /// Os advogados que a tela mostra agora.
  List<Perfil> get _mostrados => [
    for (final p in _varios ? _meus : [_sessao.perfil])
      if (_advogados.isEmpty || _advogados.contains(p.id)) p,
  ];

  /// Mais de um advogado na tela: cada item diz de quem é.
  bool get _variosNaTela => _mostrados.length > 1;

  FiltroPublicacoes _comAdvogados(FiltroPublicacoes f) =>
      _varios ? f.copyWith(todosMeus: true, advogados: _advogados) : f;
  int? _todas;
  int? _semPasta;
  Object? _erro;
  int? _versaoSalvas;

  SessaoController get _sessao => context.read<SessaoController>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final v = context.watch<SessaoController>().versaoSalvas;
    if (_versaoSalvas != null && v != _versaoSalvas) {
      Future.microtask(() {
        if (mounted) recarregar();
      });
    }
    _versaoSalvas = v;
  }

  @override
  Future<void> recarregar() async {
    final s = _sessao;
    final id = s.perfil.id;
    setState(() => _erro = null);
    try {
      final pastas = <(Perfil, Pasta)>[
        for (final p in _mostrados)
          for (final x in await s.repo.listarPastas(p.id)) (p, x),
      ];
      final todas = await s.repo.listarPublicacoes(
        id,
        _comAdvogados(const FiltroPublicacoes(somenteFavoritas: true)),
        itensPorPagina: 1,
      );
      final sem = await s.repo.listarPublicacoes(
        id,
        _comAdvogados(const FiltroPublicacoes(semPasta: true)),
        itensPorPagina: 1,
      );
      final processos = agruparProcessos([
        for (final p in _mostrados)
          for (final x in await s.repo.listarProcessos(p.id)) (p, x),
      ], aberto: id);
      final clientes = agruparClientes([
        for (final p in _mostrados)
          for (final x in await s.repo.listarClientes(p.id)) (p, x),
      ], aberto: id);
      if (!mounted) return;
      setState(() {
        _processos = processos;
        _clientes = clientes;
        _pastas = pastas;
        _todas = todas.total;
        _semPasta = sem.total;
      });
    } catch (e) {
      if (mounted) setState(() => _erro = e);
    }
  }

  Future<String?> _pedirNome({String inicial = '', required String titulo}) {
    final c = TextEditingController(text: inicial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          key: const Key('nome-pasta'),
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nome da pasta'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  Future<void> _novaPasta() async {
    final nome = await _pedirNome(
      titulo: _varios ? 'Nova pasta de ${_sessao.perfil.nome}' : 'Nova pasta',
    );
    if (nome == null || nome.isEmpty) return;
    final s = _sessao;
    try {
      await s.repo.criarPasta(
        s.perfil.id,
        nome,
        cor: Pasta.cores[(_pastas?.length ?? 0) % Pasta.cores.length],
      );
      if (mounted) mostrarAviso(context, 'Pasta "$nome" criada.');
      recarregar();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _renomear(Perfil dono, Pasta x) async {
    final nome = await _pedirNome(titulo: 'Renomear pasta', inicial: x.nome);
    if (nome == null || nome.isEmpty || nome == x.nome) return;
    await _atualizar(dono, x, nome: nome);
  }

  Future<void> _atualizar(
    Perfil dono,
    Pasta x, {
    String? nome,
    String? cor,
  }) async {
    final s = _sessao;
    try {
      await s.repo.atualizarPasta(
        dono.id,
        x.id,
        nome: nome ?? x.nome,
        cor: cor ?? x.cor,
      );
      recarregar();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _mudarCor(Perfil dono, Pasta x) async {
    final cor = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Cor da pasta'),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final c in Pasta.cores)
                  InkWell(
                    onTap: () => Navigator.pop(ctx, c),
                    customBorder: const CircleBorder(),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: CorPasta(
                        Pasta(id: 0, nome: '', cor: c),
                        tamanho: 32,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (cor != null) await _atualizar(dono, x, cor: cor);
  }

  Future<void> _apagar(Perfil dono, Pasta x) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Apagar a pasta "${x.nome}"?'),
        content: const Text(
          'As publicações continuam salvas; só a pasta some.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final s = _sessao;
    try {
      await s.repo.excluirPasta(dono.id, x.id);
      if (mounted) mostrarAviso(context, 'Pasta apagada.');
      s.salvasAlteradas();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  void _abrir(String titulo, FiltroPublicacoes f, {int? perfilId}) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              ListaFiltradaPage(titulo: titulo, filtro: f, perfilId: perfilId),
        ),
      );

  /// "Advogados: Todos": um, vários ou todos (FilterChips).
  Future<void> _escolherAdvogados() async {
    var escolhidos = {..._advogados};
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Advogados', style: Theme.of(ctx).textTheme.titleLarge),
                const Text('Escolha um, vários ou todos.'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChip(
                      key: const Key('salvas-advogado-todos'),
                      label: const Text('Todos'),
                      selected: escolhidos.isEmpty,
                      onSelected: (_) => set(() => escolhidos = {}),
                    ),
                    for (final p in _meus)
                      FilterChip(
                        key: ValueKey('salvas-advogado-${p.id}'),
                        label: Text(p.nome),
                        selected: escolhidos.contains(p.id),
                        onSelected: (sim) => set(() {
                          sim ? escolhidos.add(p.id) : escolhidos.remove(p.id);
                          if (escolhidos.length == _meus.length) {
                            escolhidos = {};
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('salvas-advogados-ok'),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Mostrar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _escolhidos = escolhidos;
      _pastas = null;
    });
    await recarregar();
  }

  String get _rotuloAdvogados {
    if (_advogados.isEmpty) return 'Advogados: Todos';
    final nomes = [
      for (final p in _meus)
        if (_advogados.contains(p.id)) p.nome,
    ];
    return nomes.length == 1
        ? 'Advogado: ${nomes.first}'
        : 'Advogados: ${nomes.length} escolhidos';
  }

  /// De quais advogados deixar de acompanhar: com um só, ele mesmo; com
  /// vários, pergunta (um deles ou todos). Vazio = cancelou.
  Future<List<Perfil>> _deQuaisAdvogados(List<Perfil> donos) async {
    if (donos.length < 2) return donos;
    final r = await showDialog<List<Perfil>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Deixar de acompanhar para'),
        children: [
          for (final d in donos)
            SimpleDialogOption(
              key: ValueKey('deixar-de-${d.id}'),
              onPressed: () => Navigator.pop(ctx, [d]),
              child: Text(d.nome),
            ),
          SimpleDialogOption(
            key: const Key('deixar-de-todos'),
            onPressed: () => Navigator.pop(ctx, donos),
            child: Text('Todos os ${donos.length}'),
          ),
        ],
      ),
    );
    return r ?? const [];
  }

  Future<void> _novoProcesso() async {
    final n = await pedirTexto(
      context,
      titulo: _varios
          ? 'Acompanhar processo (${_sessao.perfil.nome})'
          : 'Acompanhar processo',
      rotulo: 'Número do processo',
      dica: '0001234-56.2026.8.26.0100',
      chave: const Key('numero-processo'),
      teclado: TextInputType.number,
    );
    if (n == null || n.isEmpty || !mounted) return;
    if (await acompanharProcesso(context, _sessao.perfil.id, n) != null) {
      recarregar();
    }
  }

  Future<void> _novoCliente() async {
    final n = await pedirTexto(
      context,
      titulo: _varios
          ? 'Acompanhar cliente (${_sessao.perfil.nome})'
          : 'Acompanhar cliente',
      rotulo: 'Nome do cliente',
      dica: 'Como aparece no processo',
      chave: const Key('nome-cliente'),
    );
    if (n == null || n.isEmpty || !mounted) return;
    if (await acompanharCliente(context, _sessao.perfil.id, n) != null) {
      recarregar();
    }
  }

  Widget _filtroAdvogados() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        key: const Key('salvas-advogados'),
        onPressed: _escolherAdvogados,
        icon: const Icon(Icons.filter_list, size: 18),
        label: Text(_rotuloAdvogados),
      ),
    ),
  );

  /// Em tela larga as três partes viram colunas lado a lado.
  bool _emColunas = false;

  /// Uma aba com campo de busca no topo e a lista com rolagem própria,
  /// [itensPorVez] por vez. O filtro de advogados e o que vier em [topo]
  /// ficam fixos acima do campo.
  Widget _abaComBusca<T>({
    required Key chave,
    required List<T> itens,
    required Iterable<String> Function(T) textos,
    required Widget Function(BuildContext, T) construir,
    required String dica,
    required Key chaveCampo,
    Widget? vazio,
    List<Widget> topo = const [],
  }) => LarguraLimitada(
    child: ListaComBusca<T>(
      chaveLista: chave,
      chaveCampo: chaveCampo,
      itens: itens,
      textos: textos,
      construir: construir,
      dica: dica,
      vazio: vazio,
      aoAtualizar: recarregar,
      padding: EdgeInsets.only(bottom: _emColunas ? 16 : 88),
      topo: [if (_varios && !_emColunas) _filtroAdvogados(), ...topo].isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_varios && !_emColunas) _filtroAdvogados(),
                ...topo,
              ],
            ),
    ),
  );

  /// Cabeçalho de uma coluna (tela larga): título, contagem e o botão de
  /// criar que no celular é o botão flutuante.
  Widget _cabecalhoColuna(String titulo, int? total, Widget? botao) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            total == null || total == 0 ? titulo : '$titulo ($total)',
            style: Theme.of(context).textTheme.titleMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?botao,
      ],
    ),
  );

  Widget _coluna(String titulo, int? total, Widget? botao, Widget lista) =>
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cabecalhoColuna(titulo, total, botao),
            const Divider(height: 1),
            Expanded(child: lista),
          ],
        ),
      );

  /// Pastas, Processos e Clientes lado a lado (computador, site).
  Widget _colunas(List<(Perfil, Pasta)> pastas, bool offline) {
    Widget? botao(Key chave, IconData icone, String rotulo, VoidCallback f) =>
        offline
        ? null
        : FilledButton.tonalIcon(
            key: chave,
            onPressed: f,
            icon: Icon(icone, size: 18),
            label: Text(rotulo),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_varios) _filtroAdvogados(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _coluna(
                'Pastas',
                null,
                botao(
                  const Key('salvas-nova-pasta'),
                  Icons.create_new_folder_outlined,
                  'Nova pasta',
                  _novaPasta,
                ),
                _abaPastas(pastas, offline),
              ),
              const VerticalDivider(width: 1),
              _coluna(
                'Processos',
                _processos?.length,
                botao(
                  const Key('salvas-novo-processo'),
                  Icons.add,
                  'Acompanhar processo',
                  _novoProcesso,
                ),
                _abaProcessos(offline),
              ),
              const VerticalDivider(width: 1),
              _coluna(
                'Clientes',
                _clientes?.length,
                botao(
                  const Key('salvas-novo-cliente'),
                  Icons.person_add_alt_outlined,
                  'Acompanhar cliente',
                  _novoCliente,
                ),
                _abaClientes(offline),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _vazio(IconData icone, String titulo, String texto) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
    child: Column(
      children: [
        Icon(icone, size: 40, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          titulo,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(texto, textAlign: TextAlign.center),
      ],
    ),
  );

  Widget _abaPastas(
    List<(Perfil, Pasta)> pastas,
    bool offline,
  ) => _abaComBusca<(Perfil, Pasta)>(
    chave: const Key('salvas-aba-pastas'),
    chaveCampo: const Key('busca-pastas'),
    dica: 'Buscar pasta',
    itens: pastas,
    textos: (p) => [p.$2.nome, p.$1.nome],
    vazio: const Padding(
      padding: EdgeInsets.all(16),
      child: Text('Nenhuma pasta ainda.'),
    ),
    topo: [
      ListTile(
        leading: const Icon(Icons.bookmarks_outlined),
        title: const Text('Todas as salvas'),
        trailing: Text('${_todas ?? 0}'),
        onTap: () => _abrir(
          'Todas as salvas',
          _comAdvogados(const FiltroPublicacoes(somenteFavoritas: true)),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.bookmark_outline),
        title: const Text('Sem pasta'),
        trailing: Text('${_semPasta ?? 0}'),
        onTap: () => _abrir(
          'Sem pasta',
          _comAdvogados(const FiltroPublicacoes(semPasta: true)),
        ),
      ),
      const Divider(),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Text('Pastas', style: Theme.of(context).textTheme.titleSmall),
      ),
    ],
    construir: (_, p) {
      final (dono, x) = p;
      return ListTile(
        key: ValueKey('pasta-${x.id}'),
        leading: CorPasta(x, tamanho: 18),
        title: Text(x.nome),
        subtitle: Text(
          [
            plural(x.total, 'publicação', 'publicações'),
            if (_variosNaTela) dono.nome,
          ].join(' · '),
        ),
        onTap: () =>
            _abrir(x.nome, FiltroPublicacoes(pastaId: x.id), perfilId: dono.id),
        trailing: PopupMenuButton<String>(
          tooltip: 'Opções da pasta',
          enabled: !offline,
          onSelected: (v) => switch (v) {
            'renomear' => _renomear(dono, x),
            'cor' => _mudarCor(dono, x),
            'zip' => baixarZip(
              context,
              x.nome,
              FiltroPublicacoes(pastaId: x.id),
              perfilId: dono.id,
            ),
            _ => _apagar(dono, x),
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'zip', child: Text('Baixar ZIP')),
            PopupMenuItem(value: 'renomear', child: Text('Renomear')),
            PopupMenuItem(value: 'cor', child: Text('Mudar cor')),
            PopupMenuItem(value: 'apagar', child: Text('Apagar pasta')),
          ],
        ),
      );
    },
  );

  String _linhaProcesso(ProcessoAcompanhado x) => [
    if (x.classe.isNotEmpty) x.classe,
    if (x.tribunal.isNotEmpty) x.tribunal,
  ].join(' · ');

  String _contagem(ProcessoAcompanhado x) => [
    plural(x.total, 'publicação', 'publicações'),
    if (x.ultimaData != null) 'última em ${dataCurta(x.ultimaData!)}',
  ].join(' · ');

  Widget _abaProcessos(bool offline) {
    final lista = _processos ?? const [];
    return _abaComBusca<AcompanhadoPorAdvogados<ProcessoAcompanhado>>(
      chave: const Key('salvas-aba-processos'),
      chaveCampo: const Key('busca-processos'),
      dica: 'Buscar por número, parte ou classe',
      itens: lista,
      textos: (g) => [
        g.item.processo,
        g.item.numeroProcesso,
        g.item.classe,
        g.item.tribunal,
        g.item.orgao,
        ...g.item.partes,
        for (final d in g.donos) d.nome,
      ],
      vazio: _vazio(
        Icons.account_tree_outlined,
        'Nenhum processo acompanhado ainda.',
        'Na publicação, toque em "Acompanhar" ao lado do número do '
            'processo, ou use o botão abaixo. Eu junto aqui tudo o que '
            'sair no Diário daquele processo.',
      ),
      construir: (_, g) => ListTile(
        key: ValueKey('processo-${g.item.numeroProcesso}'),
        leading: const Icon(Icons.account_tree_outlined),
        isThreeLine: true,
        title: Text(
          g.item.processo,
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                if (_linhaProcesso(g.item).isNotEmpty) _linhaProcesso(g.item),
                if (g.item.partes.isNotEmpty) g.item.partes.take(3).join(', '),
                _contagem(g.item),
              ].join('\n'),
            ),
            if (_variosNaTela)
              _Donos(g, chave: 'processo-${g.item.numeroProcesso}-donos'),
          ],
        ),
        onTap: () => abrirProcesso(context, g.dono.id, g.item),
        trailing: PopupMenuButton<String>(
          tooltip: 'Opções do processo',
          onSelected: (v) async {
            if (v == 'copiar') {
              await Clipboard.setData(ClipboardData(text: g.item.processo));
              if (mounted) {
                mostrarAviso(context, 'Número do processo copiado, chefe.');
              }
            } else if (v == 'zip') {
              await baixarZip(
                context,
                'Processo ${g.item.processo}',
                FiltroPublicacoes(processo: g.item.numeroProcesso),
                perfilId: g.dono.id,
              );
            } else {
              final donos = await _deQuaisAdvogados(g.donos);
              var mudou = false;
              for (final d in donos) {
                if (!mounted) break;
                if (await deixarDeAcompanharProcesso(
                  context,
                  d.id,
                  g.item.numeroProcesso,
                )) {
                  mudou = true;
                }
              }
              if (mudou) recarregar();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'copiar', child: Text('Copiar número')),
            PopupMenuItem(
              value: 'zip',
              enabled: !offline,
              child: const Text('Baixar ZIP'),
            ),
            PopupMenuItem(
              value: 'deixar',
              enabled: !offline,
              child: const Text('Deixar de acompanhar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _abaClientes(bool offline) {
    final lista = _clientes ?? const [];
    return _abaComBusca<AcompanhadoPorAdvogados<ClienteAcompanhado>>(
      chave: const Key('salvas-aba-clientes'),
      chaveCampo: const Key('busca-clientes'),
      dica: 'Buscar cliente ou número do processo',
      itens: lista,
      textos: (g) => [
        g.item.nome,
        for (final x in g.item.processos) ...[
          x.processo,
          x.numeroProcesso,
          x.classe,
          x.tribunal,
        ],
        for (final d in g.donos) d.nome,
      ],
      vazio: _vazio(
        Icons.person_search_outlined,
        'Nenhum cliente acompanhado ainda.',
        'Na publicação, abra "Cliente" e toque em "Acompanhar" ao lado do '
            'nome, ou use o botão abaixo. Eu junto aqui todos os processos '
            'em que ele aparece.',
      ),
      construir: (_, g) => _cartaoCliente(g, offline),
    );
  }

  Widget _cartaoCliente(
    AcompanhadoPorAdvogados<ClienteAcompanhado> g,
    bool offline,
  ) {
    final tema = Theme.of(context);
    final dono = g.dono;
    final c = g.item;
    return Card(
      key: ValueKey('cliente-${c.id}'),
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      shape: RoundedRectangleBorder(
        borderRadius: Raios.bGrande,
        side: BorderSide(color: tema.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: const Icon(Icons.person_outline),
        title: Text(c.nome),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                plural(c.processos.length, 'processo', 'processos'),
                plural(c.total, 'publicação', 'publicações'),
              ].join(' · '),
            ),
            if (_variosNaTela) _Donos(g, chave: 'cliente-${c.id}-donos'),
          ],
        ),
        shape: const Border(),
        collapsedShape: const Border(),
        children: [
          ListTile(
            key: ValueKey('cliente-${c.id}-todas'),
            dense: true,
            leading: const Icon(Icons.list_alt_outlined),
            title: const Text('Todas as publicações do cliente'),
            trailing: Text('${c.total}'),
            onTap: () => abrirCliente(context, dono.id, c),
          ),
          ListaInternaComBusca<ProcessoAcompanhado>(
            key: ValueKey('cliente-${c.id}-processos'),
            chaveCampo: ValueKey('cliente-${c.id}-busca'),
            chaveLista: ValueKey('cliente-${c.id}-lista'),
            dica: 'Buscar processo deste cliente',
            itens: c.processos,
            textos: (x) => [
              x.processo,
              x.numeroProcesso,
              x.classe,
              x.tribunal,
              x.orgao,
              ...x.partes,
            ],
            construir: (_, x) => ListTile(
              key: ValueKey('cliente-${c.id}-${x.numeroProcesso}'),
              dense: true,
              leading: const Icon(Icons.account_tree_outlined),
              title: Text(x.processo),
              subtitle: Text(
                [
                  if (_linhaProcesso(x).isNotEmpty) _linhaProcesso(x),
                  _contagem(x),
                ].join('\n'),
              ),
              onTap: () => abrirProcesso(context, dono.id, x),
              trailing: x.acompanhado
                  ? const Tooltip(
                      message: 'Já está em Processos',
                      child: Icon(Icons.visibility),
                    )
                  : IconButton(
                      tooltip: 'Acompanhar processo',
                      icon: const Icon(Icons.visibility_outlined),
                      onPressed: offline
                          ? null
                          : () async {
                              if (await acompanharProcesso(
                                    context,
                                    dono.id,
                                    x.numeroProcesso,
                                  ) !=
                                  null) {
                                recarregar();
                              }
                            },
                    ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: ValueKey('cliente-${c.id}-deixar'),
              onPressed: offline
                  ? null
                  : () async {
                      final donos = await _deQuaisAdvogados(g.donos);
                      var mudou = false;
                      for (final d in donos) {
                        if (!mounted) break;
                        if (await deixarDeAcompanharCliente(
                          context,
                          d.id,
                          g.de(d),
                        )) {
                          mudou = true;
                        }
                      }
                      if (mudou) recarregar();
                    },
              icon: const Icon(Icons.person_remove_outlined, size: 18),
              label: const Text('Deixar de acompanhar'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      _emColunas = c.maxWidth >= larguraSalvasColunas;
      return _montar(context);
    },
  );

  Widget _montar(BuildContext context) {
    final offline = context.watch<SessaoController>().offline;
    final pastas = _pastas;
    Widget corpo;
    if (pastas == null && _erro == null) {
      corpo = const Carregando();
    } else if (pastas == null) {
      corpo = EstadoErro(erro: _erro!, aoTentarDeNovo: recarregar);
    } else if (_emColunas) {
      corpo = _colunas(pastas, offline);
    } else {
      corpo = TabBarView(
        controller: _abas,
        children: [
          _abaPastas(pastas, offline),
          _abaProcessos(offline),
          _abaClientes(offline),
        ],
      );
    }
    final botao = switch (_abas.index) {
      0 => FloatingActionButton.extended(
        key: const Key('salvas-nova-pasta'),
        onPressed: _novaPasta,
        icon: const Icon(Icons.create_new_folder_outlined),
        label: const Text('Nova pasta'),
      ),
      1 => FloatingActionButton.extended(
        key: const Key('salvas-novo-processo'),
        onPressed: _novoProcesso,
        icon: const Icon(Icons.add),
        label: const Text('Acompanhar processo'),
      ),
      _ => FloatingActionButton.extended(
        key: const Key('salvas-novo-cliente'),
        onPressed: _novoCliente,
        icon: const Icon(Icons.person_add_alt_outlined),
        label: const Text('Acompanhar cliente'),
      ),
    };
    return Scaffold(
      appBar: AppBar(
        leading: logoNaBarra(context),
        title: const Text('Salvas'),
        actions: const [BotaoAjuda(falas: Ajudas.salvas)],
        bottom: _emColunas
            ? null
            : TabBar(
                controller: _abas,
                tabs: [
                  const Tab(key: Key('aba-pastas'), text: 'Pastas'),
                  Tab(
                    key: const Key('aba-processos'),
                    text: _processos == null || _processos!.isEmpty
                        ? 'Processos'
                        : 'Processos (${_processos!.length})',
                  ),
                  Tab(
                    key: const Key('aba-clientes'),
                    text: _clientes == null || _clientes!.isEmpty
                        ? 'Clientes'
                        : 'Clientes (${_clientes!.length})',
                  ),
                ],
              ),
      ),
      body: corpo,
      floatingActionButton: offline || _emColunas ? null : botao,
    );
  }
}

/// "Maria Souza e +1": de quem é o processo (ou cliente). Ao passar o mouse,
/// ou tocar no celular, a lista de todos os advogados, um por linha.
class _Donos extends StatelessWidget {
  const _Donos(this.grupo, {required this.chave});

  final AcompanhadoPorAdvogados<Object> grupo;
  final String chave;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final texto = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.person_outline, size: 14, color: tema.colorScheme.primary),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            grupo.rotuloDonos,
            key: Key(chave),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tema.textTheme.labelMedium?.copyWith(
              color: tema.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: grupo.donos.length < 2
          ? texto
          : Tooltip(
              message: [for (final d in grupo.donos) d.nome].join('\n'),
              triggerMode: TooltipTriggerMode.tap,
              waitDuration: const Duration(milliseconds: 250),
              showDuration: const Duration(seconds: 4),
              child: texto,
            ),
    );
  }
}
