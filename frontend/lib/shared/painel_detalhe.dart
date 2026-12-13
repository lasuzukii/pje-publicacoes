import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models/publicacao.dart';
import '../features/publicacoes/publicacao_detalhe_page.dart';
import '../features/sessao/sessao_controller.dart';
import 'widgets/acao_topo.dart';
import 'widgets/divisao_arrastavel.dart';
import 'widgets/estados.dart';

/// A partir desta largura, lista e detalhe ficam lado a lado.
/// (Com o menu lateral, a janela precisa de uns 940 px, o que cabe em
/// notebooks e no navegador com zoom.)
const larguraListaDetalhe = 860.0;

/// Publicação aberta no painel ao lado da lista (computador).
class PainelDetalhe extends ChangeNotifier {
  Publicacao? _aberta;
  ValueChanged<Publicacao>? _aoAlterar;

  Publicacao? get aberta => _aberta;

  /// Anotação a mostrar ao abrir (vindo de uma notificação).
  int? _anotacao;

  void abrir(
    Publicacao p,
    ValueChanged<Publicacao>? aoAlterar, {
    int? anotacao,
  }) {
    _aberta = p;
    _aoAlterar = aoAlterar;
    _anotacao = anotacao;
    notifyListeners();
  }

  void fechar() {
    _aberta = null;
    notifyListeners();
  }

  void _alterou(Publicacao p) {
    _aberta = p;
    _aoAlterar?.call(p);
  }

  /// Painel do cartão que acabou de ser tocado (ver [tocarCartao]).
  static PainelDetalhe? _doToque;

  /// O painel da tela atual, se ela estiver mostrando lista e detalhe juntos.
  /// Funciona com o contexto da própria tela (acima da lista) porque o
  /// cartão tocado avisa qual painel está em volta dele.
  static PainelDetalhe? ativo(BuildContext context) {
    final doToque = _doToque;
    _doToque = null;
    return context.getInheritedWidgetOfExactType<_PainelEscopo>()?.notifier ??
        doToque;
  }

  /// Chamado pelo cartão: guarda o painel em volta dele e executa [acao].
  static void tocarCartao(BuildContext contextoDoCartao, VoidCallback acao) {
    _doToque = contextoDoCartao
        .getInheritedWidgetOfExactType<_PainelEscopo>()
        ?.notifier;
    try {
      acao();
    } finally {
      _doToque = null;
    }
  }
}

class _PainelEscopo extends InheritedNotifier<PainelDetalhe> {
  const _PainelEscopo({required PainelDetalhe painel, required super.child})
    : super(notifier: painel);
}

/// Em telas largas: lista à esquerda e a publicação tocada à direita.
/// Em telas estreitas: só a lista (tocar abre a tela de detalhe).
class ListaComDetalhe extends StatefulWidget {
  const ListaComDetalhe({super.key, required this.lista, this.vazio});

  final Widget lista;

  /// O que mostrar à direita antes de escolher uma publicação.
  final Widget? vazio;

  @override
  State<ListaComDetalhe> createState() => _ListaComDetalheState();
}

class _ListaComDetalheState extends State<ListaComDetalhe> {
  final _painel = PainelDetalhe();

  @override
  void dispose() {
    _painel.dispose();
    super.dispose();
  }

  /// Advogado que a lista mostra; trocou, o painel fecha (era de outro).
  String? _deQuem;

  @override
  Widget build(BuildContext context) {
    final deQuem = context.select<SessaoController, String>(
      (s) => '${s.perfilOuNulo?.id}:${s.todosOsAdvogados}',
    );
    if (_deQuem != null && _deQuem != deQuem && _painel.aberta != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _painel.fechar();
      });
    }
    _deQuem = deQuem;
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < larguraListaDetalhe) return widget.lista;
        return _PainelEscopo(
          painel: _painel,
          child: DivisaoArrastavel(
            nome: 'lista-detalhe',
            // Larga o bastante para os botões do topo mostrarem o nome.
            fracaoInicial: .45,
            esquerda: LayoutBuilder(
              builder: (context, c) => RotulosTopo(
                cabem: c.maxWidth >= RotulosTopo.larguraMinima,
                child: widget.lista,
              ),
            ),
            direita: ListenableBuilder(
              listenable: _painel,
              builder: (context, _) {
                final p = _painel.aberta;
                if (p == null) {
                  return widget.vazio ??
                      const EstadoVazio(
                        icone: Icons.article_outlined,
                        titulo: 'Escolha uma publicação, patrão',
                        texto: 'Ela abre aqui ao lado, com o texto completo.',
                      );
                }
                return PublicacaoDetalhePage(
                  key: ValueKey('painel-${p.id}'),
                  publicacao: p,
                  embutido: true,
                  anotacaoEmDestaque: _painel._anotacao,
                  aoAlterar: _painel._alterou,
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Marca o cartão aberto no painel (computador).
bool estaAberta(BuildContext context, Publicacao p) {
  final painel = context
      .dependOnInheritedWidgetOfExactType<_PainelEscopo>()
      ?.notifier;
  return painel?.aberta?.id == p.id;
}
