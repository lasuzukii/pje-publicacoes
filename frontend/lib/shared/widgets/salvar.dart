import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../data/models/pasta.dart';
import '../../data/models/publicacao.dart';
import '../../features/sessao/sessao_controller.dart';
import 'estados.dart';

/// Abre a folha "Salvar". Abrir já salva a publicação; a chave e as pastas
/// gravam na hora, então fechar arrastando não perde nada. Devolve a
/// publicação atualizada, ou null se nada mudou.
Future<Publicacao?> abrirFolhaSalvar(BuildContext context, Publicacao p) async {
  final sessao = context.read<SessaoController>();
  final resultado = _Resultado(p);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _FolhaSalvar(publicacao: p, resultado: resultado),
  );
  await resultado.pendente;
  final r = resultado.atual;
  if (identical(r, p)) return null;
  sessao.salvasAlteradas();
  sessao.publicacaoAlterada(r);
  return r;
}

class _Resultado {
  _Resultado(this.atual);
  Publicacao atual;
  Future<void> pendente = Future.value();
}

/// Bolinha colorida da pasta.
class CorPasta extends StatelessWidget {
  const CorPasta(this.pasta, {super.key, this.tamanho = 14});
  final Pasta pasta;
  final double tamanho;

  @override
  Widget build(BuildContext context) => Container(
    width: tamanho,
    height: tamanho,
    decoration: BoxDecoration(
      color: pasta.corComoColor ?? Theme.of(context).colorScheme.outline,
      shape: BoxShape.circle,
    ),
  );
}

/// Botão de marcador usado nos cartões: cheio = salva.
class BotaoSalvar extends StatelessWidget {
  const BotaoSalvar({
    super.key,
    required this.publicacao,
    required this.aoMudar,
  });
  final Publicacao publicacao;
  final ValueChanged<Publicacao> aoMudar;

  @override
  Widget build(BuildContext context) {
    final salva = publicacao.favorita;
    return IconButton(
      tooltip: salva ? 'Salva (alterar pastas)' : 'Salvar',
      icon: Icon(
        salva ? Icons.bookmark : Icons.bookmark_border,
        color: salva ? Theme.of(context).colorScheme.primary : null,
      ),
      onPressed: () async {
        final nova = await abrirFolhaSalvar(context, publicacao);
        if (nova != null) aoMudar(nova);
      },
    );
  }
}

class _FolhaSalvar extends StatefulWidget {
  const _FolhaSalvar({required this.publicacao, required this.resultado});
  final Publicacao publicacao;
  final _Resultado resultado;

  @override
  State<_FolhaSalvar> createState() => _FolhaSalvarState();
}

class _FolhaSalvarState extends State<_FolhaSalvar> {
  // Quem toca em "Salvar" quer salvar; para tirar, desliga a chave.
  bool _salva = true;
  late final Set<int> _sel = widget.publicacao.pastas.toSet();
  final _novaPasta = TextEditingController();
  List<Pasta>? _pastas;
  Object? _erroPastas;
  bool _gravando = false;
  String? _erro;

  SessaoController get _sessao => context.read<SessaoController>();

  @override
  void initState() {
    super.initState();
    _carregar();
    if (!widget.publicacao.favorita) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _gravarSalva(true);
      });
    }
  }

  @override
  void dispose() {
    _novaPasta.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final l = await _sessao.repo.listarPastas(_sessao.perfil.id);
      if (mounted) setState(() => _pastas = l);
    } catch (e) {
      if (mounted) setState(() => _erroPastas = e);
    }
  }

  /// Grava uma mudança no servidor, uma de cada vez, na ordem dos toques.
  void _gravar(Future<Publicacao> Function(Publicacao atual) passo) {
    final res = widget.resultado;
    setState(() {
      _gravando = true;
      _erro = null;
    });
    late final Future<void> esta;
    esta = res.pendente.then((_) async {
      try {
        res.atual = await passo(res.atual);
      } on ApiException catch (e) {
        if (mounted) setState(() => _erro = e.mensagem);
      } finally {
        if (mounted && identical(res.pendente, esta)) {
          setState(() => _gravando = false);
        }
      }
    });
    res.pendente = esta;
  }

  void _gravarSalva(bool salva) {
    final repo = _sessao.repo;
    final perfilId = widget.publicacao.perfilId ?? _sessao.perfil.id;
    setState(() {
      _salva = salva;
      if (!salva) _sel.clear();
    });
    _gravar((a) async {
      var r = a;
      if (!salva) {
        if (r.favorita || r.pastas.isNotEmpty) {
          r = await repo.atualizarPublicacao(perfilId, r.id, favorita: false);
        }
        return r;
      }
      if (!r.salva) r = await repo.salvarPublicacao(perfilId, r.id);
      if (!r.favorita) {
        r = await repo.atualizarPublicacao(perfilId, r.id, favorita: true);
      }
      return r;
    });
  }

  void _gravarPastas() {
    final repo = _sessao.repo;
    final perfilId = widget.publicacao.perfilId ?? _sessao.perfil.id;
    final ids = _sel.toList()..sort();
    _salva = true;
    _gravar((a) async {
      var r = a;
      if (!r.salva) r = await repo.salvarPublicacao(perfilId, r.id);
      r = await repo.definirPastas(perfilId, r.id, ids);
      if (!r.favorita) {
        r = await repo.atualizarPublicacao(perfilId, r.id, favorita: true);
      }
      return r;
    });
  }

  Future<void> _criarPasta() async {
    final nome = _novaPasta.text.trim();
    if (nome.isEmpty) return;
    final usadas = _pastas?.length ?? 0;
    try {
      final x = await _sessao.repo.criarPasta(
        _sessao.perfil.id,
        nome,
        cor: Pasta.cores[usadas % Pasta.cores.length],
      );
      _novaPasta.clear();
      if (!mounted) return;
      setState(() {
        _pastas = [...?_pastas, x];
        _sel.add(x.id);
        _erro = null;
      });
      _gravarPastas();
    } on ApiException catch (e) {
      setState(() => _erro = e.mensagem);
    }
  }

  Future<void> _concluir() async {
    final nav = Navigator.of(context);
    await widget.resultado.pendente;
    if (mounted && _erro == null) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final offline = context.watch<SessaoController>().offline;
    final pastas = _pastas;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  children: [
                    Text('Salvar publicação', style: tema.textTheme.titleLarge),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Salva'),
                      subtitle: const Text('Aparece na aba Salvas'),
                      value: _salva,
                      onChanged: _gravarSalva,
                    ),
                    const Divider(),
                    Text('Pastas', style: tema.textTheme.titleSmall),
                    if (pastas == null && _erroPastas == null)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    if (_erroPastas != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(mensagemDeErro(_erroPastas!)),
                      ),
                    if (pastas != null && pastas.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Nenhuma pasta ainda. Crie uma abaixo.'),
                      ),
                    if (pastas != null && pastas.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final x in pastas)
                              FilterChip(
                                key: Key('marcar-pasta-${x.id}'),
                                avatar: _sel.contains(x.id)
                                    ? null
                                    : CorPasta(x),
                                label: Text(x.nome),
                                selected: _sel.contains(x.id),
                                onSelected: (v) {
                                  setState(
                                    () =>
                                        v ? _sel.add(x.id) : _sel.remove(x.id),
                                  );
                                  _gravarPastas();
                                },
                              ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('nova-pasta'),
                            controller: _novaPasta,
                            enabled: !offline,
                            textCapitalization: TextCapitalization.sentences,
                            onSubmitted: (_) => _criarPasta(),
                            decoration: InputDecoration(
                              labelText: 'Nova pasta',
                              helperText: offline
                                  ? 'Criar pasta precisa de internet'
                                  : null,
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Criar pasta',
                          icon: const Icon(Icons.create_new_folder_outlined),
                          onPressed: offline ? null : _criarPasta,
                        ),
                      ],
                    ),
                    if (_erro != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _erro!,
                        style: TextStyle(color: tema.colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton(
                  key: const Key('salvar-concluir'),
                  onPressed: _concluir,
                  child: _gravando
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Concluir'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mostra um aviso simples depois de salvar.
void avisarSalva(BuildContext context, Publicacao antes, Publicacao depois) {
  if (antes.favorita == depois.favorita &&
      antes.pastas.length == depois.pastas.length) {
    mostrarAviso(context, 'Pastas atualizadas.');
  } else {
    mostrarAviso(
      context,
      depois.favorita ? 'Publicação salva.' : 'Removida das salvas.',
    );
  }
}
