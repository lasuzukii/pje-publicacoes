import 'package:material_ui/material_ui.dart';

import '../../core/erros.dart';
import '../../data/models/publicacao.dart';
import '../lista_paginada.dart';
import '../painel_detalhe.dart';
import '../selecao.dart';
import 'publicacao_card.dart';
import 'salvar.dart';

/// Lista com "Carregar mais" no fim. O cabeçalho rola junto.
class ListaPublicacoes extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    final sel = selecao;
    if (sel == null) return _lista(context);
    return ListenableBuilder(
      listenable: sel,
      builder: (context, _) => _lista(context),
    );
  }

  Widget _lista(BuildContext context) {
    final sel = selecao;
    final itens = ordenar?.call(lista.itens) ?? lista.itens;
    final extra = (cabecalho != null ? 1 : 0);
    return ListView.builder(
      controller: controller,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: extra + itens.length + 1,
      itemBuilder: (context, i) {
        if (cabecalho != null && i == 0) return cabecalho!;
        final j = i - extra;
        if (j < itens.length) {
          final p = itens[j];
          return PublicacaoCard(
            key: ValueKey('pub-${p.id}'),
            publicacao: p,
            aoTocar: () => aoTocar(p),
            mostrarEstado: mostrarEstado,
            selecionado: estaAberta(context, p),
            marcada: sel != null && sel.ativa ? sel.contem(p) : null,
            aoMarcar: sel == null ? null : () => sel.alternar(p),
            acao:
                acaoDoItem?.call(p) ??
                (aoSalvar == null
                    ? null
                    : BotaoSalvar(publicacao: p, aoMudar: aoSalvar!)),
          );
        }
        return _Rodape(lista: lista);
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
