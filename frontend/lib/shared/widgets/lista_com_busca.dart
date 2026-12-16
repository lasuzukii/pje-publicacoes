import 'package:material_ui/material_ui.dart';

import '../../core/texto.dart';
import '../../data/models/publicacao.dart';

/// Quantos itens a lista mostra de cada vez. Ao rolar até perto do fim
/// (ou tocar em "Mostrar mais"), aparecem mais tantos.
const itensPorVez = 10;

/// A partir de quantos itens a lista ganha o campo "Buscar nesta lista".
/// Com poucos itens tudo cabe na tela e o campo só ocuparia espaço.
const itensParaBusca = itensPorVez;

/// Se [busca] combina com algum dos [textos]. Cada palavra digitada precisa
/// aparecer em algum texto, sem diferença de acento ou maiúscula. Números
/// são comparados só pelos dígitos: "0001234-56" acha "0001234562026...".
bool combinaBusca(String busca, Iterable<String> textos) {
  final palavras = normalizar(busca)
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (palavras.isEmpty) return true;
  final juntos = normalizar(textos.join('\n'));
  final digitos = somenteDigitos(textos.join(' '));
  for (final p in palavras) {
    if (juntos.contains(p)) continue;
    final d = somenteDigitos(p);
    // "123.456" ou "0001234-56": tem dígitos e só pontuação de número.
    if (d.isNotEmpty &&
        RegExp(r'^[\d.\-/]+$').hasMatch(p) &&
        digitos.contains(d)) {
      continue;
    }
    return false;
  }
  return true;
}

/// Os textos de uma publicação em que a busca da lista procura: número do
/// processo, partes, advogados, tribunal, classe, órgão e o texto.
Iterable<String> textosDaPublicacao(Publicacao p) => [
  p.numeroProcessoMascara,
  p.numeroProcesso,
  p.tribunal,
  p.classe,
  p.orgao,
  p.tipoComunicacao,
  p.tipoDocumento,
  for (final d in p.destinatarios) d.nome,
  for (final a in p.advogados) a.nome,
  p.nota,
  p.texto,
];

/// Campo do topo da lista: filtra a cada letra digitada, sem botão.
class CampoBuscaLista extends StatelessWidget {
  const CampoBuscaLista({
    super.key,
    required this.controller,
    required this.dica,
    this.aoMudar,
    this.margem = const EdgeInsets.fromLTRB(12, 8, 12, 6),
  });

  final TextEditingController controller;
  final String dica;
  final ValueChanged<String>? aoMudar;
  final EdgeInsets margem;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margem,
    child: TextField(
      controller: controller,
      onChanged: aoMudar,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: dica,
        prefixIcon: const Icon(Icons.search),
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Limpar busca',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    controller.clear();
                    aoMudar?.call('');
                  },
                ),
        ),
      ),
    ),
  );
}

/// Lista com rolagem própria que mostra [itensPorVez] itens de início e
/// mais [itensPorVez] cada vez que a pessoa rola até perto do fim. Fica
/// dentro de um `Expanded`: rolar a lista não rola a página.
class ListaAosPoucos extends StatefulWidget {
  const ListaAosPoucos({
    super.key,
    required this.total,
    required this.construir,
    this.cabecalho,
    this.rodape,
    this.controller,
    this.padding = const EdgeInsets.only(bottom: 24),
    this.reiniciar,
    this.aoChegarAoFim,
  });

  /// Quantos itens há (já filtrados).
  final int total;
  final IndexedWidgetBuilder construir;

  /// Rola junto, acima dos itens.
  final Widget? cabecalho;

  /// Aparece depois do último item, quando todos já estão à mostra (ex.:
  /// "Carregar mais" do servidor).
  final Widget? rodape;
  final ScrollController? controller;
  final EdgeInsets padding;

  /// Quando muda (ex.: o texto da busca), volta a mostrar só os primeiros
  /// e sobe para o topo.
  final Object? reiniciar;

  /// Chamado quando todos os itens já estão à mostra e a pessoa chega ao
  /// fim (ex.: pedir a próxima página ao servidor).
  final VoidCallback? aoChegarAoFim;

  @override
  State<ListaAosPoucos> createState() => _ListaAosPoucosState();
}

class _ListaAosPoucosState extends State<ListaAosPoucos> {
  int _mostrando = itensPorVez;
  ScrollController? _proprio;
  ScrollController get _rolagem =>
      widget.controller ?? (_proprio ??= ScrollController());

  @override
  void initState() {
    super.initState();
    _rolagem.addListener(_aoRolar);
  }

  @override
  void didUpdateWidget(ListaAosPoucos antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.controller != widget.controller) {
      (antigo.controller ?? _proprio)?.removeListener(_aoRolar);
      _rolagem.addListener(_aoRolar);
    }
    if (antigo.reiniciar != widget.reiniciar) {
      _mostrando = itensPorVez;
      if (_rolagem.hasClients) _rolagem.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _rolagem.removeListener(_aoRolar);
    _proprio?.dispose();
    super.dispose();
  }

  bool _aguardando = false;

  void _aoRolar() {
    final r = _rolagem;
    if (!r.hasClients) return;
    final pos = r.position;
    if (pos.pixels < pos.maxScrollExtent - 200) return;
    if (_mostrando < widget.total) {
      // Um lote por quadro: vários eventos de rolagem seguidos não
      // revelam tudo de uma vez.
      if (_aguardando) return;
      _aguardando = true;
      setState(() => _mostrando += itensPorVez);
      WidgetsBinding.instance.addPostFrameCallback((_) => _aguardando = false);
    } else {
      widget.aoChegarAoFim?.call();
    }
  }

  void _mostrarMais() => setState(() => _mostrando += itensPorVez);

  @override
  Widget build(BuildContext context) {
    final vistos = _mostrando.clamp(0, widget.total);
    final faltam = widget.total - vistos;
    final extra = widget.cabecalho != null ? 1 : 0;
    return ListView.builder(
      controller: _rolagem,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: widget.padding,
      itemCount: extra + vistos + 1,
      itemBuilder: (context, i) {
        if (extra == 1 && i == 0) return widget.cabecalho!;
        final j = i - extra;
        if (j < vistos) return widget.construir(context, j);
        if (faltam > 0) {
          return _MostrarMais(
            vistos: vistos,
            total: widget.total,
            aoTocar: _mostrarMais,
          );
        }
        return widget.rodape ?? const SizedBox(height: 8);
      },
    );
  }
}

class _MostrarMais extends StatelessWidget {
  const _MostrarMais({
    required this.vistos,
    required this.total,
    required this.aoTocar,
  });
  final int vistos;
  final int total;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final proximos = (total - vistos).clamp(0, itensPorVez);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        children: [
          Text(
            'Mostrando $vistos de $total',
            key: const Key('lista-mostrando'),
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            key: const Key('lista-mostrar-mais'),
            onPressed: aoTocar,
            icon: const Icon(Icons.expand_more),
            label: Text('Mostrar mais $proximos'),
          ),
        ],
      ),
    );
  }
}

/// Campo de busca no topo e, abaixo, a lista com rolagem própria que mostra
/// [itensPorVez] por vez. O que fica acima ([topo]) não rola.
class ListaComBusca<T> extends StatefulWidget {
  const ListaComBusca({
    super.key,
    required this.itens,
    required this.textos,
    required this.construir,
    required this.dica,
    this.chaveCampo,
    this.chaveLista,
    this.topo,
    this.cabecalho,
    this.vazio,
    this.aoAtualizar,
    this.chaveAtualizar,
    this.padding = const EdgeInsets.only(bottom: 24),
    this.sempreComBusca = false,
  });

  final List<T> itens;

  /// Os textos de cada item em que a busca procura.
  final Iterable<String> Function(T) textos;
  final Widget Function(BuildContext, T) construir;
  final String dica;
  final Key? chaveCampo;
  final Key? chaveLista;

  /// Fixo acima do campo (não rola).
  final Widget? topo;

  /// Rola junto, acima dos itens.
  final Widget? cabecalho;

  /// Mostrado quando a lista não tem itens (sem busca).
  final Widget? vazio;

  /// Puxar para atualizar.
  final Future<void> Function()? aoAtualizar;
  final Key? chaveAtualizar;
  final EdgeInsets padding;

  /// Mostra o campo mesmo com poucos itens.
  final bool sempreComBusca;

  @override
  State<ListaComBusca<T>> createState() => _ListaComBuscaState<T>();
}

class _ListaComBuscaState<T> extends State<ListaComBusca<T>> {
  final _busca = TextEditingController();
  String _texto = '';

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final todos = widget.itens;
    final itens = _texto.trim().isEmpty
        ? todos
        : [
            for (final x in todos)
              if (combinaBusca(_texto, widget.textos(x))) x,
          ];
    final comCampo =
        widget.sempreComBusca ||
        todos.length > itensParaBusca ||
        _texto.isNotEmpty;
    Widget lista;
    if (todos.isEmpty && widget.vazio != null) {
      lista = ListView(
        key: widget.chaveLista,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: widget.padding,
        children: [?widget.cabecalho, widget.vazio!],
      );
    } else {
      lista = ListaAosPoucos(
        key: widget.chaveLista,
        total: itens.length,
        reiniciar: _texto,
        padding: widget.padding,
        cabecalho: itens.isEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?widget.cabecalho,
                  _NadaNaBusca(texto: _texto),
                ],
              )
            : widget.cabecalho,
        construir: (context, i) => widget.construir(context, itens[i]),
      );
    }
    if (widget.aoAtualizar != null) {
      lista = RefreshIndicator(
        key: widget.chaveAtualizar,
        onRefresh: widget.aoAtualizar!,
        child: lista,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?widget.topo,
        if (comCampo)
          CampoBuscaLista(
            key: widget.chaveCampo,
            controller: _busca,
            dica: widget.dica,
            aoMudar: (v) => setState(() => _texto = v),
          ),
        Expanded(child: lista),
      ],
    );
  }
}

class _NadaNaBusca extends StatelessWidget {
  const _NadaNaBusca({required this.texto});
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
    child: Column(
      children: [
        Icon(
          Icons.search_off,
          size: 36,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 8),
        Text(
          'Nada com "${texto.trim()}" nesta lista, chefe.',
          key: const Key('lista-nada-na-busca'),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

/// Lista dentro de outra (ex.: os processos de um cliente em Salvas). Com
/// até [itensPorVez] itens, mostra todos, sem campo. Com mais, ganha o campo
/// "Buscar" (filtra a cada letra) e uma caixa de altura fixa com rolagem
/// própria, que mostra [itensPorVez] por vez: rolar ali não rola a página.
class ListaInternaComBusca<T> extends StatefulWidget {
  const ListaInternaComBusca({
    super.key,
    required this.itens,
    required this.textos,
    required this.construir,
    required this.dica,
    this.chaveCampo,
    this.chaveLista,
    this.alturaMaxima = 420,
  });

  final List<T> itens;
  final Iterable<String> Function(T) textos;
  final Widget Function(BuildContext, T) construir;
  final String dica;
  final Key? chaveCampo;
  final Key? chaveLista;

  /// Altura da caixa com rolagem própria (no máximo metade da tela).
  final double alturaMaxima;

  @override
  State<ListaInternaComBusca<T>> createState() =>
      _ListaInternaComBuscaState<T>();
}

class _ListaInternaComBuscaState<T> extends State<ListaInternaComBusca<T>> {
  final _busca = TextEditingController();
  String _texto = '';

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final todos = widget.itens;
    if (todos.length <= itensPorVez && _texto.isEmpty) {
      return Column(
        key: widget.chaveLista,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final x in todos) widget.construir(context, x)],
      );
    }
    final itens = _texto.trim().isEmpty
        ? todos
        : [
            for (final x in todos)
              if (combinaBusca(_texto, widget.textos(x))) x,
          ];
    final altura = widget.alturaMaxima
        .clamp(160.0, MediaQuery.sizeOf(context).height * 0.5)
        .toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CampoBuscaLista(
          key: widget.chaveCampo,
          controller: _busca,
          dica: widget.dica,
          margem: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          aoMudar: (v) => setState(() => _texto = v),
        ),
        SizedBox(
          height: altura,
          child: ListaAosPoucos(
            key: widget.chaveLista,
            total: itens.length,
            reiniciar: _texto,
            padding: EdgeInsets.zero,
            cabecalho: itens.isEmpty ? _NadaNaBusca(texto: _texto) : null,
            construir: (context, i) => widget.construir(context, itens[i]),
          ),
        ),
      ],
    );
  }
}
