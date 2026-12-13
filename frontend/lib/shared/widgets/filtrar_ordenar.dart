import 'package:material_ui/material_ui.dart';

import '../../core/categorias.dart';
import '../../core/formatos.dart';
import '../../data/models/filtros.dart';
import 'seletores.dart';

/// Explica a ordem por prazo (aparece acima da lista).
const textoOrdemPrazo =
    'Só as que têm prazo ou audiência ainda por vir, da mais próxima para a '
    'mais distante. Prazo em dias é estimado (dias úteis, sem feriados locais): confira no texto.';

/// Os dois botões das listas: "Filtrar" (com quantos filtros estão ligados)
/// e "Ordenar" (com a ordem atual). Cada um abre a sua janela.
class BotoesFiltrarOrdenar extends StatelessWidget {
  const BotoesFiltrarOrdenar({
    super.key,
    required this.filtrosLigados,
    required this.aoFiltrar,
    required this.ordem,
    required this.aoOrdenar,
  });

  final int filtrosLigados;
  final VoidCallback aoFiltrar;
  final OrdemPublicacoes ordem;
  final VoidCallback aoOrdenar;

  @override
  Widget build(BuildContext context) {
    Widget botao(
      String chave,
      IconData icone,
      String texto,
      bool ligado,
      VoidCallback aoTocar,
    ) => Expanded(
      child: ligado
          ? FilledButton.tonalIcon(
              key: Key(chave),
              onPressed: aoTocar,
              icon: Icon(icone, size: 18),
              label: Text(texto, overflow: TextOverflow.ellipsis),
            )
          : OutlinedButton.icon(
              key: Key(chave),
              onPressed: aoTocar,
              icon: Icon(icone, size: 18),
              label: Text(texto, overflow: TextOverflow.ellipsis),
            ),
    );
    return Row(
      children: [
        botao(
          'botao-filtrar',
          Icons.tune,
          filtrosLigados == 0 ? 'Filtrar' : 'Filtrar ($filtrosLigados)',
          filtrosLigados > 0,
          aoFiltrar,
        ),
        const SizedBox(width: 8),
        botao(
          'botao-ordenar',
          Icons.swap_vert,
          ordem == OrdemPublicacoes.dataDesc ? 'Ordenar' : ordem.curto,
          ordem != OrdemPublicacoes.dataDesc,
          aoOrdenar,
        ),
      ],
    );
  }
}

/// Janela "Ordenar". Devolve a ordem escolhida (null = fechou sem mudar).
Future<OrdemPublicacoes?> abrirOrdenar(
  BuildContext context,
  OrdemPublicacoes atual,
) => showModalBottomSheet<OrdemPublicacoes>(
  context: context,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (ctx) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      child: RadioGroup<OrdemPublicacoes>(
        groupValue: atual,
        onChanged: (o) => Navigator.pop(ctx, o),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Ordenar',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ),
            ),
            for (final o in OrdemPublicacoes.values)
              RadioListTile<OrdemPublicacoes>(
                key: Key('ordem-${o.api}'),
                value: o,
                title: Text(o.rotulo),
                subtitle: o == OrdemPublicacoes.prazo
                    ? const Text(textoOrdemPrazo)
                    : null,
              ),
          ],
        ),
      ),
    ),
  ),
);

/// Uma opção de advogado na janela "Filtrar" (escritório com colegas).
/// [id] null = todos do escritório.
class OpcaoAdvogado {
  const OpcaoAdvogado(this.id, this.nome, this.chave);
  final int? id;
  final String nome;
  final Key chave;
}

/// Escolha de advogado dentro da janela "Filtrar".
class EscolhaAdvogado {
  const EscolhaAdvogado({
    required this.opcoes,
    required this.escolhido,
    required this.aoEscolher,
  });
  final List<OpcaoAdvogado> opcoes;
  final int? escolhido;

  /// Chamado ao tocar em "Mostrar resultados".
  final ValueChanged<int?> aoEscolher;
}

/// Escolha de um ou mais advogados na janela "Filtrar" (vazio = todos).
class EscolhaAdvogados {
  const EscolhaAdvogados({
    required this.opcoes,
    required this.escolhidos,
    required this.aoEscolher,
  });
  final List<OpcaoAdvogado> opcoes;
  final Set<int> escolhidos;

  /// Chamado ao tocar em "Mostrar resultados".
  final ValueChanged<Set<int>> aoEscolher;
}

/// Janela "Filtrar": escritório (quem está em mais de um), advogado (em
/// escritório), categorias, período,
/// tribunal e não lidas.
/// [semTribunalEPeriodo] esconde o que não se aplica (ex.: na busca Geral,
/// que já tem esses campos no formulário). Devolve o filtro novo.
Future<FiltroPublicacoes?> abrirFiltrar(
  BuildContext context,
  FiltroPublicacoes atual, {
  bool semTribunalEPeriodo = false,
  bool mostrarNaoLidas = true,
  EscolhaAdvogados? advogado,
  EscolhaAdvogado? escritorio,
}) => showModalBottomSheet<FiltroPublicacoes>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (_) => _JanelaFiltrar(
    atual: atual,
    semTribunalEPeriodo: semTribunalEPeriodo,
    mostrarNaoLidas: mostrarNaoLidas,
    advogado: advogado,
    escritorio: escritorio,
  ),
);

class _JanelaFiltrar extends StatefulWidget {
  const _JanelaFiltrar({
    required this.atual,
    required this.semTribunalEPeriodo,
    required this.mostrarNaoLidas,
    this.advogado,
    this.escritorio,
  });
  final FiltroPublicacoes atual;
  final bool semTribunalEPeriodo;
  final bool mostrarNaoLidas;
  final EscolhaAdvogados? advogado;

  /// Escritório aberto (sempre um; não sai no "Limpar").
  final EscolhaAdvogado? escritorio;

  @override
  State<_JanelaFiltrar> createState() => _JanelaFiltrarState();
}

class _JanelaFiltrarState extends State<_JanelaFiltrar> {
  late FiltroPublicacoes _f = widget.atual;
  late Set<int> _advogados = {...?widget.advogado?.escolhidos};
  late int? _escritorio = widget.escritorio?.escolhido;

  Future<void> _periodo() async {
    final r = await escolherPeriodo(context, inicio: _f.inicio, fim: _f.fim);
    if (r == null) return;
    setState(() => _f = _f.copyWith(inicio: () => r.start, fim: () => r.end));
  }

  Future<void> _tribunal() async {
    final t = await escolherTribunal(context, _f.tribunal);
    if (t == null) return;
    setState(() => _f = _f.copyWith(tribunal: t));
  }

  void _limpar() => setState(() {
    _advogados = {};
    _f = FiltroPublicacoes(
      q: _f.q,
      ordem: _f.ordem,
      pastaId: _f.pastaId,
      somenteFavoritas: _f.somenteFavoritas,
    );
  });

  void _aplicar() {
    widget.escritorio?.aoEscolher(_escritorio);
    widget.advogado?.aoEscolher(
      _escritorio == widget.escritorio?.escolhido ? _advogados : {},
    );
    Navigator.pop(context, _f);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                children: [
                  Text('Filtrar', style: tema.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (widget.escritorio case final e?) ...[
                    Text('Escritório', style: tema.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      key: const Key('filtro-escritorio'),
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final o in e.opcoes)
                          ChoiceChip(
                            key: o.chave,
                            label: Text(o.nome),
                            selected: _escritorio == o.id,
                            onSelected: (_) =>
                                setState(() => _escritorio = o.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (widget.advogado case final a?
                      when _escritorio == widget.escritorio?.escolhido) ...[
                    Text('Advogados', style: tema.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      'Escolha um, vários ou todos.',
                      style: tema.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      key: const Key('filtro-advogado'),
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          key: const Key('advogado-todos'),
                          label: const Text('Todos'),
                          selected: _advogados.isEmpty,
                          onSelected: (_) => setState(() => _advogados = {}),
                        ),
                        for (final o in a.opcoes)
                          if (o.id case final id?)
                            FilterChip(
                              key: o.chave,
                              label: Text(o.nome),
                              selected: _advogados.contains(id),
                              onSelected: (sim) => setState(() {
                                _advogados = {..._advogados};
                                sim
                                    ? _advogados.add(id)
                                    : _advogados.remove(id);
                                // todos marcados um a um = "Todos"
                                if (_advogados.length ==
                                    a.opcoes
                                        .where((x) => x.id != null)
                                        .length) {
                                  _advogados = {};
                                }
                              }),
                            ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text('Categoria', style: tema.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in Categoria.values)
                        FilterChip(
                          key: Key('filtro-categoria-${c.id}'),
                          avatar: _f.categorias.contains(c.id)
                              ? null
                              : CircleAvatar(backgroundColor: c.cor, radius: 6),
                          label: Text(c.nome),
                          selected: _f.categorias.contains(c.id),
                          onSelected: (v) => setState(() {
                            final novas = {..._f.categorias};
                            v ? novas.add(c.id) : novas.remove(c.id);
                            _f = _f.copyWith(categorias: novas);
                          }),
                        ),
                    ],
                  ),
                  if (!widget.semTribunalEPeriodo) ...[
                    const SizedBox(height: 16),
                    ListTile(
                      key: const Key('filtro-periodo'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.date_range),
                      title: const Text('Período'),
                      subtitle: Text(periodo(_f.inicio, _f.fim)),
                      trailing: _f.inicio == null
                          ? const Icon(Icons.chevron_right)
                          : IconButton(
                              tooltip: 'Remover período',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(
                                () => _f = _f.copyWith(
                                  inicio: () => null,
                                  fim: () => null,
                                ),
                              ),
                            ),
                      onTap: _periodo,
                    ),
                    ListTile(
                      key: const Key('filtro-tribunal'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.account_balance_outlined),
                      title: const Text('Tribunal'),
                      subtitle: Text(
                        _f.tribunal.isEmpty ? 'Todos' : _f.tribunal,
                      ),
                      trailing: _f.tribunal.isEmpty
                          ? const Icon(Icons.chevron_right)
                          : IconButton(
                              tooltip: 'Remover tribunal',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(
                                () => _f = _f.copyWith(tribunal: ''),
                              ),
                            ),
                      onTap: _tribunal,
                    ),
                  ],
                  if (widget.mostrarNaoLidas)
                    SwitchListTile(
                      key: const Key('filtro-nao-lidas'),
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.mark_email_unread_outlined),
                      title: const Text('Só as não lidas'),
                      value: _f.somenteNaoLidas,
                      onChanged: (v) =>
                          setState(() => _f = _f.copyWith(somenteNaoLidas: v)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  TextButton(
                    key: const Key('filtro-limpar'),
                    onPressed: _limpar,
                    child: const Text('Limpar'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      key: const Key('filtro-aplicar'),
                      onPressed: _aplicar,
                      child: const Text(
                        'Mostrar resultados',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
