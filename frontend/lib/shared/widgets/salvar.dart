import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../data/models/pasta.dart';
import '../../data/models/publicacao.dart';
import '../../features/sessao/sessao_controller.dart';
import 'estados.dart';

/// Abre a folha "Salvar": marcar como salva e escolher pastas (com "Nova
/// pasta" ali mesmo). Devolve a publicação atualizada, ou null se nada mudou.
Future<Publicacao?> abrirFolhaSalvar(BuildContext context, Publicacao p) {
  return showModalBottomSheet<Publicacao>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _FolhaSalvar(publicacao: p),
  );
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
  const _FolhaSalvar({required this.publicacao});
  final Publicacao publicacao;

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
      setState(() {
        _pastas = [...?_pastas, x];
        _sel.add(x.id);
        _salva = true;
        _erro = null;
      });
    } on ApiException catch (e) {
      setState(() => _erro = e.mensagem);
    }
  }

  Future<void> _concluir() async {
    final p = widget.publicacao;
    final repo = _sessao.repo;
    final perfilId = _sessao.perfil.id;
    setState(() {
      _gravando = true;
      _erro = null;
    });
    try {
      var r = p;
      if (!_salva) {
        if (p.favorita || p.pastas.isNotEmpty) {
          r = await repo.atualizarPublicacao(perfilId, p.id, favorita: false);
        }
      } else {
        final mudouPastas =
            !(_sel.length == p.pastas.length && _sel.containsAll(p.pastas));
        if (!p.salva && _sel.isEmpty) {
          r = await repo.salvarPublicacao(perfilId, p.id);
        }
        if (mudouPastas) {
          r = await repo.definirPastas(perfilId, p.id, _sel.toList()..sort());
        }
        if (!r.favorita) {
          r = await repo.atualizarPublicacao(perfilId, p.id, favorita: true);
        }
      }
      final sessao = _sessao;
      if (!mounted) return;
      Navigator.pop(context, identical(r, p) ? null : r);
      sessao.salvasAlteradas();
    } on ApiException catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _gravando = false);
    }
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
                      onChanged: (v) => setState(() {
                        _salva = v;
                        if (!v) _sel.clear();
                      }),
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
                                onSelected: (v) => setState(() {
                                  if (v) {
                                    _sel.add(x.id);
                                    _salva = true;
                                  } else {
                                    _sel.remove(x.id);
                                  }
                                }),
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
                  onPressed: _gravando ? null : _concluir,
                  child: const Text('Concluir'),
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
