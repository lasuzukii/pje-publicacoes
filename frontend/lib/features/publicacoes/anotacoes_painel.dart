import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../core/tema.dart';
import '../../data/models/conta.dart';
import '../../data/models/publicacao.dart';
import '../../shared/widgets/estados.dart';
import '../sessao/sessao_controller.dart';
import 'anexos.dart';
import 'detalhe_widgets.dart';
import 'mencoes.dart';
import '../../core/raios.dart';

/// Aba lateral de anotações da publicação: várias anotações, cada uma com
/// data, hora, quem anotou e os próprios anexos (docs/API.md, "Anotações").
/// Em servidor antigo (sem `anotacoes`), a anotação única (`nota`) aparece
/// como uma só e as novas são somadas a ela.
class PainelAnotacoes extends StatefulWidget {
  const PainelAnotacoes({
    super.key,
    required this.publicacao,
    required this.aoAlterar,
    required this.aoAbrirAnexo,
    required this.aoExcluirAnexo,
    this.destaque,
  });

  final Publicacao publicacao;
  final ValueChanged<Publicacao> aoAlterar;
  final ValueChanged<Anexo> aoAbrirAnexo;
  final ValueChanged<Anexo> aoExcluirAnexo;

  /// Anotação em destaque (vindo de uma notificação): rola até ela.
  final int? destaque;

  @override
  State<PainelAnotacoes> createState() => _PainelAnotacoesState();
}

class _PainelAnotacoesState extends State<PainelAnotacoes> {
  final _nova = TextEditingController();
  final _edicao = TextEditingController();
  final List<ArquivoEscolhido> _arquivosNovos = [];
  final _chaveDestaque = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.destaque != null) {
      // rola até a anotação da notificação assim que a aba é desenhada
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _chaveDestaque.currentContext;
        if (mounted && c != null && c.mounted) {
          Scrollable.ensureVisible(
            c,
            alignment: .2,
            duration: const Duration(milliseconds: 300),
          );
        }
      });
    }
  }

  /// Anotação em edição (id) ou null.
  int? _editando;
  bool _ocupado = false;

  static const _maxAnexo = 10 * 1024 * 1024;

  Publicacao get _p => widget.publicacao;

  @override
  void dispose() {
    _nova.dispose();
    _edicao.dispose();
    super.dispose();
  }

  SessaoController get _sessao => context.read<SessaoController>();

  /// Colegas do escritório que dá para mencionar com @.
  List<Membro> get _colegas => _sessao.conta?.colegas ?? const [];

  /// Executa [acao] e recarrega a publicação (com as anotações novas).
  Future<bool> _fazer(
    Future<void> Function(int perfilId) acao, {
    String? aviso,
  }) async {
    final id = _p.perfilId ?? _sessao.perfilOuNulo?.id;
    if (id == null || _ocupado) return false;
    setState(() => _ocupado = true);
    try {
      await acao(id);
      final nova = await _sessao.repo.obterPublicacao(id, _p.id);
      widget.aoAlterar(nova);
      if (mounted && aviso != null) mostrarAviso(context, aviso);
      return true;
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
      return false;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<ArquivoEscolhido?> _escolher() async {
    final ArquivoEscolhido? f;
    try {
      f = await escolherArquivoParaAnexar();
    } catch (_) {
      if (mounted) {
        mostrarAviso(
          context,
          'Não consegui abrir o arquivo, chefe.',
          erro: true,
        );
      }
      return null;
    }
    if (f == null || !mounted) return null;
    if (f.bytes.length > _maxAnexo) {
      mostrarAviso(
        context,
        'Esse arquivo passa de 10 MB, chefe. Escolha um menor.',
        erro: true,
      );
      return null;
    }
    return f;
  }

  Future<void> _anexarNaNova() async {
    final f = await _escolher();
    if (f != null && mounted) setState(() => _arquivosNovos.add(f));
  }

  Future<void> _salvarNova() async {
    final texto = _nova.text.trim();
    if (texto.isEmpty && _arquivosNovos.isEmpty) return;
    final arquivos = List.of(_arquivosNovos);
    final repo = _sessao.repo;
    final ok = await _fazer((id) async {
      int? anotacaoId;
      if (_p.temAnotacoes) {
        anotacaoId = (await repo.criarAnotacao(
          id,
          _p.id,
          texto,
          mencoes: mencoesNoTexto(texto, _colegas),
        )).id;
      } else if (texto.isNotEmpty) {
        // Servidor antigo: soma à anotação única.
        final junta = [
          _p.nota.trim(),
          texto,
        ].where((t) => t.isNotEmpty).join('\n\n');
        await repo.atualizarPublicacao(id, _p.id, nota: junta);
      }
      for (final f in arquivos) {
        await repo.anexar(
          id,
          _p.id,
          nome: f.nome,
          bytes: f.bytes,
          tipo: f.tipo,
          anotacaoId: anotacaoId,
        );
      }
    }, aviso: _avisoMencao(texto) ?? 'Anotação salva, chefe.');
    if (ok && mounted) {
      _nova.clear();
      setState(_arquivosNovos.clear);
    }
  }

  Future<void> _anexarEm(Anotacao a) async {
    final f = await _escolher();
    if (f == null || !mounted) return;
    final repo = _sessao.repo;
    await _fazer(
      (id) => repo.anexar(
        id,
        _p.id,
        nome: f.nome,
        bytes: f.bytes,
        tipo: f.tipo,
        anotacaoId: a.antiga ? null : a.id,
      ),
      aviso: 'Anexei "${f.nome}".',
    );
  }

  /// "Anotação salva. Avisei Ana Reis." quando há menções.
  String? _avisoMencao(String texto) {
    final ids = mencoesNoTexto(texto, _colegas).toSet();
    if (ids.isEmpty) return null;
    final nomes = [
      for (final m in _colegas)
        if (ids.contains(m.id)) m.nome,
    ];
    return 'Anotação salva. Avisei ${nomes.join(', ')}.';
  }

  void _editar(Anotacao a) {
    _edicao.text = a.texto;
    setState(() => _editando = a.id);
  }

  Future<void> _salvarEdicao(Anotacao a) async {
    final texto = _edicao.text.trim();
    final repo = _sessao.repo;
    final ok = await _fazer(
      (id) => a.antiga
          ? repo.atualizarPublicacao(id, _p.id, nota: texto)
          : repo.editarAnotacao(
              id,
              _p.id,
              a.id,
              texto,
              mencoes: mencoesNoTexto(texto, _colegas),
            ),
      aviso: _avisoMencao(texto) ?? 'Anotação atualizada.',
    );
    if (ok && mounted) setState(() => _editando = null);
  }

  Future<void> _excluir(Anotacao a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar esta anotação?'),
        content: Text(
          a.anexos.isEmpty
              ? 'Não dá para desfazer.'
              : 'Os ${a.anexos.length} anexos dela também saem. '
                    'Não dá para desfazer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('anotacao-confirmar-excluir'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final repo = _sessao.repo;
    await _fazer((id) async {
      if (!a.antiga) return repo.excluirAnotacao(id, _p.id, a.id);
      await repo.atualizarPublicacao(id, _p.id, nota: '');
      for (final x in a.anexos) {
        await repo.excluirAnexo(id, _p.id, x.id);
      }
    }, aviso: 'Anotação apagada.');
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final offline = context.watch<SessaoController>().offline;
    final anotacoes = _p.anotacoes;
    final bloqueado = _ocupado || offline;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
            child: Row(
              children: [
                Icon(Icons.edit_note, color: cores.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Anotações',
                    style: tema.textTheme.titleLarge?.copyWith(
                      color: cores.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('anotacoes-fechar'),
                  tooltip: 'Fechar',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),
          if (_ocupado) const LinearProgressIndicator(),
          Expanded(
            child: ListView(
              key: const Key('anotacoes-lista'),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                TextField(
                  key: const Key('anotacao-nova'),
                  controller: _nova,
                  minLines: 3,
                  maxLines: 8,
                  enabled: !offline,
                  decoration: InputDecoration(
                    hintText: _colegas.isEmpty
                        ? 'Nova anotação. Ex.: prazo até 25/12, '
                              'falar com o cliente'
                        : 'Nova anotação. Use @ para avisar um colega do '
                              'escritório',
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_colegas.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SugestoesMencao(
                      controle: _nova,
                      colegas: _colegas,
                      habilitado: !bloqueado,
                    ),
                  ),
                for (final f in _arquivosNovos)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: InputChip(
                      key: ValueKey('anotacao-arquivo-${f.nome}'),
                      avatar: const Icon(Icons.attach_file, size: 18),
                      label: Text(f.nome, overflow: TextOverflow.ellipsis),
                      onDeleted: () => setState(() => _arquivosNovos.remove(f)),
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton.icon(
                      key: const Key('anotacao-anexar-nova'),
                      onPressed: bloqueado ? null : _anexarNaNova,
                      icon: const Icon(Icons.attach_file),
                      label: const Text('Anexar'),
                    ),
                    FilledButton.icon(
                      key: const Key('anotacao-salvar'),
                      onPressed: bloqueado ? null : _salvarNova,
                      icon: const Icon(Icons.check),
                      label: const Text('Salvar anotação'),
                    ),
                  ],
                ),
                if (offline)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Anotar precisa de internet.',
                      key: const Key('anotacoes-offline'),
                      style: tema.textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 16),
                if (anotacoes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Nenhuma anotação ainda. A primeira fica guardada aqui, '
                      'com data e hora.',
                      textAlign: TextAlign.center,
                      style: tema.textTheme.bodyMedium?.copyWith(
                        color: cores.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final a in anotacoes)
                  _CartaoAnotacao(
                    key: a.id == widget.destaque
                        ? _chaveDestaque
                        : ValueKey('anotacao-${a.id}'),
                    destacada: a.id == widget.destaque,
                    anotacao: a,
                    editando: _editando == a.id,
                    edicao: _edicao,
                    bloqueado: bloqueado,
                    colegas: _colegas,
                    pessoas:
                        context
                            .watch<SessaoController>()
                            .conta
                            ?.escritorio
                            .membros ??
                        const [],
                    aoEditar: () => _editar(a),
                    aoSalvarEdicao: () => _salvarEdicao(a),
                    aoCancelarEdicao: () => setState(() => _editando = null),
                    aoExcluir: () => _excluir(a),
                    aoAnexar: () => _anexarEm(a),
                    aoAbrirAnexo: widget.aoAbrirAnexo,
                    aoExcluirAnexo: widget.aoExcluirAnexo,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CartaoAnotacao extends StatelessWidget {
  const _CartaoAnotacao({
    super.key,
    required this.anotacao,
    required this.editando,
    required this.edicao,
    required this.bloqueado,
    this.colegas = const [],
    this.pessoas = const [],
    this.destacada = false,
    required this.aoEditar,
    required this.aoSalvarEdicao,
    required this.aoCancelarEdicao,
    required this.aoExcluir,
    required this.aoAnexar,
    required this.aoAbrirAnexo,
    required this.aoExcluirAnexo,
  });

  final Anotacao anotacao;
  final bool destacada;
  final bool editando;
  final TextEditingController edicao;
  final bool bloqueado;

  /// Para mencionar com @ ao editar.
  final List<Membro> colegas;

  /// Todos do escritório: as menções a eles aparecem em destaque.
  final List<Membro> pessoas;
  final VoidCallback aoEditar;
  final VoidCallback aoSalvarEdicao;
  final VoidCallback aoCancelarEdicao;
  final VoidCallback aoExcluir;
  final VoidCallback aoAnexar;
  final ValueChanged<Anexo> aoAbrirAnexo;
  final ValueChanged<Anexo> aoExcluirAnexo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final fixas = CoresFixas.de(context);
    final a = anotacao;
    final quando = a.criadoEm == null ? null : dataHora(a.criadoEm!.toLocal());
    final cabecalho = [
      if (a.autor case final autor? when autor.nome.isNotEmpty) autor.nome,
      ?quando,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
      decoration: BoxDecoration(
        color: destacada ? cores.primaryContainer : fixas.cartao,
        border: Border.all(
          color: destacada ? cores.primary : fixas.borda,
          width: destacada ? 2 : 1,
        ),
        borderRadius: Raios.bGrande,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cabecalho.isEmpty ? 'Anotação anterior' : cabecalho.join(' · '),
            style: tema.textTheme.labelLarge?.copyWith(
              color: cores.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (a.editadoEm != null)
            Text(
              'Editada em ${dataHora(a.editadoEm!.toLocal())}',
              style: tema.textTheme.bodySmall?.copyWith(
                color: cores.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 6),
          if (editando) ...[
            TextField(
              key: ValueKey('anotacao-edicao-${a.id}'),
              controller: edicao,
              minLines: 2,
              maxLines: 8,
              autofocus: true,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            if (colegas.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SugestoesMencao(
                  controle: edicao,
                  colegas: colegas,
                  habilitado: !bloqueado,
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: aoCancelarEdicao,
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  key: ValueKey('anotacao-salvar-edicao-${a.id}'),
                  onPressed: bloqueado ? null : aoSalvarEdicao,
                  child: const Text('Salvar'),
                ),
              ],
            ),
          ] else if (a.texto.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SelectableText.rich(
                textoComMencoes(
                  a.texto,
                  pessoas,
                  tema.textTheme.bodyLarge,
                  TextStyle(color: cores.primary, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          if (a.anexos.isNotEmpty) const SizedBox(height: 8),
          for (final x in a.anexos)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: LinhaAnexo(
                anexo: x,
                aoAbrir: () => aoAbrirAnexo(x),
                aoExcluir: () => aoExcluirAnexo(x),
              ),
            ),
          if (!editando)
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton.icon(
                  key: ValueKey('anotacao-anexar-${a.id}'),
                  onPressed: bloqueado ? null : aoAnexar,
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: const Text('Anexar'),
                ),
                TextButton.icon(
                  key: ValueKey('anotacao-editar-${a.id}'),
                  onPressed: bloqueado ? null : aoEditar,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
                TextButton.icon(
                  key: ValueKey('anotacao-excluir-${a.id}'),
                  onPressed: bloqueado ? null : aoExcluir,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Apagar'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
