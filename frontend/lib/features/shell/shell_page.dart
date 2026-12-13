import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constantes.dart';
import '../../core/erros.dart';
import '../../core/link_app.dart';
import '../../shared/widgets/estados.dart';
import '../publicacoes/publicacao_detalhe_page.dart';
import '../../shared/widgets/escolha_estagiario.dart';
import '../busca/busca_page.dart';
import '../escritorio/escritorio_page.dart';
import '../perfil/perfil_page.dart';
import '../publicacoes/publicacoes_page.dart';
import '../../core/formatos.dart';
import '../resumo/resumo_page.dart';
import '../salvas/salvas_page.dart';
import '../sessao/sessao_controller.dart';

/// Navegação principal: barra inferior no celular (< 700 px) e menu
/// lateral em telas maiores.
class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> with WidgetsBindingObserver {
  int _indice = 0;
  int _pedidoVisto = 0;
  int _pedidoConfigVisto = 0;
  static const _indiceBusca = 3;

  static const _paginas = [
    ResumoPage(),
    PublicacoesPage(),
    // As pastas abrem dentro da aba: o menu continua à esquerda (ou embaixo).
    _AbaComNavegacao(child: SalvasPage()),
    BuscaPage(),
    PerfilPage(),
  ];

  /// Com login: aba Escritório (advogados e notificações) antes do Perfil.
  static const _paginasComConta = [
    ResumoPage(),
    PublicacoesPage(),
    _AbaComNavegacao(child: SalvasPage()),
    BuscaPage(),
    EscritorioPage(),
    PerfilPage(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Versão web aberta pelo "Abrir no app" do e-mail: vai direto à publicação.
    final id = kIsWeb ? publicacaoNoEndereco(Uri.base) : null;
    if (id != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _abrirDoLink(id));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// App voltou para a frente: confere se alguém mencionou a pessoa.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) {
      final sessao = context.read<SessaoController>();
      sessao.atualizarNotificacoes();
      sessao.lerDiarioSozinho();
    }
  }

  void _irPara(int i) {
    setState(() => _indice = i);
    context.read<SessaoController>().atualizarNotificacoes();
  }

  Future<void> _abrirDoLink(int id) async {
    final sessao = context.read<SessaoController>();
    try {
      final p = await sessao.repo.obterPublicacao(sessao.perfil.id, id);
      if (mounted) await abrirDetalhe(context, p);
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final naoLidas = sessao.perfil.naoLidas;

    // Alteração feita sem internet que o servidor recusou: avisa uma vez.
    final aviso = sessao.pegarAvisoFila();
    if (aviso != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) mostrarAviso(context, aviso, erro: true);
      });
    }

    // "Procurar no Diário oficial" vindo de outra aba.
    if (sessao.pedidoBusca != _pedidoVisto) {
      _pedidoVisto = sessao.pedidoBusca;
      _indice = _indiceBusca;
    }

    // Ponto (sem número): o total de não lidas difere do "novas hoje" da
    // tela Hoje e confundia.
    Widget iconePublicacoes(bool selecionado) {
      final icone = Icon(selecionado ? Icons.manage_search : Icons.search);
      if (naoLidas == 0) return icone;
      return Badge(
        smallSize: 9,
        backgroundColor: Theme.of(context).colorScheme.primary,
        child: Semantics(
          label: plural(naoLidas, 'não lida', 'não lidas'),
          child: icone,
        ),
      );
    }

    final destinos = <(Widget, Widget, String)>[
      (
        const Icon(Icons.today_outlined),
        const Icon(Icons.today),
        'Novidades',
      ),
      (iconePublicacoes(false), iconePublicacoes(true), 'Publicações'),
      (
        const Icon(Icons.bookmarks_outlined),
        const Icon(Icons.bookmarks),
        'Salvas',
      ),
      (
        const Icon(Icons.travel_explore_outlined),
        const Icon(Icons.travel_explore),
        'Buscar no Diário',
      ),
      if (sessao.logado)
        (
          _iconeEscritorio(false, sessao.notificacoesNaoLidas),
          _iconeEscritorio(true, sessao.notificacoesNaoLidas),
          'Escritório',
        ),
      (
        const Icon(Icons.settings_outlined),
        const Icon(Icons.settings),
        'Configurações',
      ),
    ];
    final paginas = sessao.logado ? _paginasComConta : _paginas;
    // "Gerenciar advogados" no seletor do topo: vai para Configurações.
    if (sessao.pedidoConfiguracoes != _pedidoConfigVisto) {
      _pedidoConfigVisto = sessao.pedidoConfiguracoes;
      _indice = paginas.length - 1;
    }
    if (_indice >= paginas.length) _indice = paginas.length - 1;

    final conteudo = Column(
      children: [
        Expanded(
          child: IndexedStack(index: _indice, children: paginas),
        ),
        if (sessao.offline) const _FaixaOffline(),
        if (sessao.modoDemo) const _FaixaDemo(),
      ],
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < Constantes.larguraMenuLateral) {
          return Scaffold(
            body: conteudo,
            bottomNavigationBar: NavigationBar(
              selectedIndex: _indice,
              onDestinationSelected: _irPara,
              destinations: [
                for (final (icone, sel, rotulo) in destinos)
                  NavigationDestination(
                    icon: icone,
                    selectedIcon: sel,
                    label: rotulo,
                  ),
              ],
            ),
          );
        }
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: _indice,
                onDestinationSelected: _irPara,
                labelType: NavigationRailLabelType.all,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: const FotoEstagiario(tamanho: 48),
                ),
                destinations: [
                  for (final (icone, sel, rotulo) in destinos)
                    NavigationRailDestination(
                      icon: icone,
                      selectedIcon: sel,
                      label: Text(rotulo),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: conteudo),
            ],
          ),
        );
      },
    );
  }
}

/// Escritório, com o número de menções ainda não vistas.
Widget _iconeEscritorio(bool selecionado, int naoLidas) {
  final icone = Icon(selecionado ? Icons.apartment : Icons.apartment_outlined);
  if (naoLidas == 0) return icone;
  return Badge(
    key: const Key('selo-notificacoes'),
    label: Text(naoLidas > 99 ? '99+' : '$naoLidas'),
    child: Semantics(
      label: plural(naoLidas, 'notificação nova', 'notificações novas'),
      child: icone,
    ),
  );
}

class _FaixaDemo extends StatelessWidget {
  const _FaixaDemo();

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Material(
      color: cores.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Icon(
              Icons.info_outline,
              size: 18,
              color: cores.onTertiaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Demonstração: dados fictícios',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cores.onTertiaryContainer),
              ),
            ),
            TextButton(
              onPressed: context.read<SessaoController>().abrirConfiguracao,
              child: const Text('Conectar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Sem conexão, mostrando dados salvos em ..." + tentar de novo.
class _FaixaOffline extends StatefulWidget {
  const _FaixaOffline();

  @override
  State<_FaixaOffline> createState() => _FaixaOfflineState();
}

class _FaixaOfflineState extends State<_FaixaOffline> {
  bool _tentando = false;

  Future<void> _tentar() async {
    setState(() => _tentando = true);
    final ok = await context.read<SessaoController>().tentarReconectar();
    if (!mounted) return;
    setState(() => _tentando = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Conexão de volta. Dados atualizados.' : 'Ainda sem conexão.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final cores = Theme.of(context).colorScheme;
    final quando = sessao.salvoEm;
    final pend = sessao.pendentes;
    // Curta para caber em uma ou duas linhas no celular pequeno.
    final texto = StringBuffer('Sem internet')
      ..write(
        quando == null
            ? ''
            : ' · dados de ${DateFormat('dd/MM, HH:mm').format(quando)}',
      );
    if (pend > 0) {
      texto.write(
        ' · ${plural(pend, 'alteração na fila', 'alterações na fila')}',
      );
    }
    return Material(
      color: cores.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Icon(Icons.wifi_off, size: 18, color: cores.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto.toString(),
                key: const Key('faixa-offline'),
                style: TextStyle(color: cores.onErrorContainer),
              ),
            ),
            TextButton(
              onPressed: _tentando ? null : _tentar,
              child: const Text('Tentar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aba com navegação própria: as telas abertas a partir dela ficam dentro da
/// aba, com o menu do app visível. O "voltar" do sistema volta dentro da aba.
class _AbaComNavegacao extends StatefulWidget {
  const _AbaComNavegacao({required this.child});
  final Widget child;

  @override
  State<_AbaComNavegacao> createState() => _AbaComNavegacaoState();
}

class _AbaComNavegacaoState extends State<_AbaComNavegacao> {
  final _navegador = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => NavigatorPopHandler(
    onPopWithResult: (_) => _navegador.currentState?.maybePop(),
    child: Navigator(
      key: _navegador,
      onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => widget.child),
    ),
  );
}
