import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/ajudas.dart';
import '../../shared/widgets/ajuda.dart';
import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/filtros.dart';
import '../../data/models/pasta.dart';
import '../../shared/recarregar_ao_mudar.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/salvar.dart';
import '../sessao/sessao_controller.dart';
import 'lista_filtrada_page.dart';
import '../../data/models/perfil.dart';

/// Aba "Salvas": pastas (com cor e contagem), todas as salvas e as sem pasta.
class SalvasPage extends StatefulWidget {
  const SalvasPage({super.key});

  @override
  State<SalvasPage> createState() => _SalvasPageState();
}

class _SalvasPageState extends State<SalvasPage> with RecarregarAoMudarDados {
  /// Pastas dos advogados escolhidos (cada pasta é de um advogado).
  List<(Perfil, Pasta)>? _pastas;

  /// Advogados escolhidos no filtro (vazio = todos os da conta).
  Set<int> _advogados = {};

  List<Perfil> get _meus => _sessao.perfisMonitorados;
  bool get _varios => _meus.length > 1;

  /// Os advogados que a tela mostra agora.
  List<Perfil> get _mostrados => [
    for (final p in _varios ? _meus : [_sessao.perfil])
      if (_advogados.isEmpty || _advogados.contains(p.id)) p,
  ];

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
      if (!mounted) return;
      setState(() {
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
      _advogados = escolhidos;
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

  @override
  Widget build(BuildContext context) {
    final offline = context.watch<SessaoController>().offline;
    final pastas = _pastas;
    Widget corpo;
    if (pastas == null && _erro == null) {
      corpo = const Carregando();
    } else if (pastas == null) {
      corpo = EstadoErro(erro: _erro!, aoTentarDeNovo: recarregar);
    } else {
      corpo = RefreshIndicator(
        onRefresh: recarregar,
        child: LarguraLimitada(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              if (_varios)
                Padding(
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
                ),
              ListTile(
                leading: const Icon(Icons.bookmarks_outlined),
                title: const Text('Todas as salvas'),
                trailing: Text('${_todas ?? 0}'),
                onTap: () => _abrir(
                  'Todas as salvas',
                  _comAdvogados(
                    const FiltroPublicacoes(somenteFavoritas: true),
                  ),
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
                child: Text(
                  'Pastas',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              if (pastas.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Nenhuma pasta ainda.'),
                ),
              for (final (dono, x) in pastas)
                ListTile(
                  key: ValueKey('pasta-${x.id}'),
                  leading: CorPasta(x, tamanho: 18),
                  title: Text(x.nome),
                  subtitle: Text(
                    [
                      plural(x.total, 'publicação', 'publicações'),
                      if (_varios) dono.nome,
                    ].join(' · '),
                  ),
                  onTap: () => _abrir(
                    x.nome,
                    FiltroPublicacoes(pastaId: x.id),
                    perfilId: dono.id,
                  ),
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
                      PopupMenuItem(
                        value: 'apagar',
                        child: Text('Apagar pasta'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Salvas'),
        actions: const [BotaoAjuda(falas: Ajudas.salvas)],
      ),
      body: corpo,
      floatingActionButton: offline
          ? null
          : FloatingActionButton.extended(
              onPressed: _novaPasta,
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('Nova pasta'),
            ),
    );
  }
}
