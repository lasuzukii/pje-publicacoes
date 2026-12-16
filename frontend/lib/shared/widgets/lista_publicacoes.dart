import 'package:material_ui/material_ui.dart';

import '../../core/erros.dart';
import '../../data/models/publicacao.dart';
import '../lista_paginada.dart';
import '../painel_detalhe.dart';
import '../selecao.dart';
import 'lista_com_busca.dart';
import 'publicacao_card.dart';
import 'salvar.dart';

/// Lista com rolagem própria que mostra [itensPorVez] publicações por vez
/// (mais ao rolar) e "Carregar mais" do servidor no fim. O cabeçalho rola
/// junto. Com [buscaLocal], um campo no topo filtra a cada letra o que já
/// está carregado.
class ListaPublicacoes extends StatefulWidget {
  const ListaPublicacoes({
    super.key,
    required this.lista,
    required this.aoTocar,
    this.cabecalho,
    this.mostrarEstado = true,
    this.acaoDoItem,
    this.aoSalvar,
    this.controller,
    this.ordenar,
    this.selecao,
    this.buscaLocal = false,
    this.reiniciar,
  });

  final ListaPaginada lista;
  final void Function(Publicacao) aoTocar;
  final Widget? cabecalho;
  final bool mostrarEstado;
  final Widget? Function(Publicacao)? acaoDoItem;

  /// Se informado, cada cartão ganha o botão "Salvar" (pastas).
  final ValueChanged<Publicacao>? aoSalvar;
  final ScrollController? controller;

  /// Reordena/filtra os itens carregados (ex.: ordem por prazo na busca ao vivo).
  final List<Publicacao> Function(List<Publicacao>)? ordenar;

  /// Seleção de várias (segurar o dedo num cartão).
  final SelecaoPublicacoes? selecao;

  /// Campo "Buscar nesta lista" no topo, que filtra o que já veio.
  final bool buscaLocal;

  /// Quando muda (ex.: nova pesquisa), volta aos 10 primeiros.
  final Object? reiniciar;

  @override
  State<ListaPublicacoes> createState() => _ListaPublicacoesState();
}

class _ListaPublicacoesState extends State<ListaPublicacoes> {
  final _busca = TextEditingController();
  String _texto = '';

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sel = widget.selecao;
    if (sel == null) return _comBusca(context);
    return ListenableBuilder(
      listenable: sel,
      builder: (context, _) => _comBusca(context),
    );
  }

  Widget _comBusca(BuildContext context) {
    final todos = widget.lista.itens;
    final campo =
        widget.buscaLocal &&
        (todos.length > itensParaBusca || _texto.isNotEmpty);
    if (!campo) return _lista(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CampoBuscaLista(
          key: const Key('busca-na-lista'),
          controller: _busca,
          dica: 'Buscar nesta lista: processo, parte ou palavra',
          aoMudar: (v) => setState(() => _texto = v),
        ),
        Expanded(child: _lista(context)),
      ],
    );
  }

  Widget _lista(BuildContext context) {
    final sel = widget.selecao;
    final lista = widget.lista;
    var itens = widget.ordenar?.call(lista.itens) ?? lista.itens;
    final buscando = widget.buscaLocal && _texto.trim().isNotEmpty;
    if (buscando) {
      itens = [
        for (final p in itens)
          if (combinaBusca(_texto, textosDaPublicacao(p))) p,
      ];
    }
    final nada = buscando && itens.isEmpty
        ? Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
            child: Text(
              'Nada com "${_texto.trim()}" no que já carreguei, chefe.',
              key: const Key('lista-nada-na-busca'),
              textAlign: TextAlign.center,
            ),
          )
        : null;
    return ListaAosPoucos(
      controller: widget.controller,
      total: itens.length,
      reiniciar: (widget.reiniciar, _texto),
      aoChegarAoFim: lista.temMais ? lista.carregarMais : null,
      cabecalho: nada == null
          ? widget.cabecalho
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [?widget.cabecalho, nada],
            ),
      rodape: _Rodape(lista: lista),
      construir: (context, j) {
        final p = itens[j];
        return PublicacaoCard(
          key: ValueKey('pub-${p.id}'),
          publicacao: p,
          aoTocar: () => widget.aoTocar(p),
          mostrarEstado: widget.mostrarEstado,
          selecionado: estaAberta(context, p),
          marcada: sel != null && sel.ativa ? sel.contem(p) : null,
          aoMarcar: sel == null ? null : () => sel.alternar(p),
          acao:
              widget.acaoDoItem?.call(p) ??
              (widget.aoSalvar == null
                  ? null
                  : BotaoSalvar(publicacao: p, aoMudar: widget.aoSalvar!)),
        );
      },
    );
  }
}

class _Rodape extends StatelessWidget {
  const _Rodape({required this.lista});
  final ListaPaginada lista;

  @override
  Widget build(BuildContext context) {
    if (lista.carregandoMais) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (lista.erroMais != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(mensagemDeErro(lista.erroMais!), textAlign: TextAlign.center),
            TextButton(
              onPressed: lista.carregarMais,
              child: const Text('Tentar de novo'),
            ),
          ],
        ),
      );
    }
    if (lista.temMais) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: OutlinedButton.icon(
            onPressed: lista.carregarMais,
            icon: const Icon(Icons.expand_more),
            label: const Text('Carregar mais'),
          ),
        ),
      );
    }
    return const SizedBox(height: 8);
  }
}
