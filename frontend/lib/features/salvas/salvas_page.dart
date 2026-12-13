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
import '../../shared/widgets/seletor_advogado.dart';

/// Aba "Salvas": pastas (com cor e contagem), todas as salvas e as sem pasta.
class SalvasPage extends StatefulWidget {
  const SalvasPage({super.key});

  @override
  State<SalvasPage> createState() => _SalvasPageState();
}

class _SalvasPageState extends State<SalvasPage> with RecarregarAoMudarDados {
  List<Pasta>? _pastas;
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
      final pastas = await s.repo.listarPastas(id);
      final todas = await s.repo.listarPublicacoes(
        id,
        const FiltroPublicacoes(somenteFavoritas: true),
        itensPorPagina: 1,
      );
      final sem = await s.repo.listarPublicacoes(
        id,
        const FiltroPublicacoes(semPasta: true),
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
    final nome = await _pedirNome(titulo: 'Nova pasta');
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

  Future<void> _renomear(Pasta x) async {
    final nome = await _pedirNome(titulo: 'Renomear pasta', inicial: x.nome);
    if (nome == null || nome.isEmpty || nome == x.nome) return;
    await _atualizar(x, nome: nome);
  }

  Future<void> _atualizar(Pasta x, {String? nome, String? cor}) async {
    final s = _sessao;
    try {
      await s.repo.atualizarPasta(
        s.perfil.id,
        x.id,
        nome: nome ?? x.nome,
        cor: cor ?? x.cor,
      );
      recarregar();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _mudarCor(Pasta x) async {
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
    if (cor != null) await _atualizar(x, cor: cor);
  }

  Future<void> _apagar(Pasta x) async {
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
      await s.repo.excluirPasta(s.perfil.id, x.id);
      if (mounted) mostrarAviso(context, 'Pasta apagada.');
      s.salvasAlteradas();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  void _abrir(String titulo, FiltroPublicacoes f) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ListaFiltradaPage(titulo: titulo, filtro: f),
    ),
  );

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
              ListTile(
                leading: const Icon(Icons.bookmarks_outlined),
                title: const Text('Todas as salvas'),
                trailing: Text('${_todas ?? 0}'),
                onTap: () => _abrir(
                  'Todas as salvas',
                  const FiltroPublicacoes(somenteFavoritas: true),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.bookmark_outline),
                title: const Text('Sem pasta'),
                trailing: Text('${_semPasta ?? 0}'),
                onTap: () => _abrir(
                  'Sem pasta',
                  const FiltroPublicacoes(semPasta: true),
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
              for (final x in pastas)
                ListTile(
                  key: ValueKey('pasta-${x.id}'),
                  leading: CorPasta(x, tamanho: 18),
                  title: Text(x.nome),
                  subtitle: Text(plural(x.total, 'publicação', 'publicações')),
                  onTap: () => _abrir(x.nome, FiltroPublicacoes(pastaId: x.id)),
                  trailing: PopupMenuButton<String>(
                    tooltip: 'Opções da pasta',
                    enabled: !offline,
                    onSelected: (v) => switch (v) {
                      'renomear' => _renomear(x),
                      'cor' => _mudarCor(x),
                      'zip' => baixarZip(
                        context,
                        x.nome,
                        FiltroPublicacoes(pastaId: x.id),
                      ),
                      _ => _apagar(x),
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
        bottom: const BarraAdvogado(),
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
