import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constantes.dart';
import '../busca/busca_page.dart';
import '../perfil/perfil_page.dart';
import '../publicacoes/publicacoes_page.dart';
import '../resumo/resumo_page.dart';
import '../sessao/sessao_controller.dart';

/// Navegação principal: barra inferior no celular (< 700 px) e menu
/// lateral em telas maiores.
class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int _indice = 0;

  static const _paginas = [
    ResumoPage(),
    PublicacoesPage(),
    BuscaPage(),
    PerfilPage(),
  ];

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final naoLidas = sessao.perfil.naoLidas;

    Widget iconePublicacoes(bool selecionado) {
      final icone = Icon(selecionado ? Icons.inbox : Icons.inbox_outlined);
      if (naoLidas == 0) return icone;
      return Badge(
        label: Text(naoLidas > 99 ? '99+' : '$naoLidas'),
        child: icone,
      );
    }

    final destinos = <(Widget, Widget, String)>[
      (const Icon(Icons.today_outlined), const Icon(Icons.today), 'Hoje'),
      (iconePublicacoes(false), iconePublicacoes(true), 'Publicações'),
      (const Icon(Icons.travel_explore_outlined), const Icon(Icons.travel_explore), 'Buscar no PJe'),
      (const Icon(Icons.person_outline), const Icon(Icons.person), 'Perfil'),
    ];

    final conteudo = Column(children: [
      Expanded(child: IndexedStack(index: _indice, children: _paginas)),
      if (sessao.modoDemo) const _FaixaDemo(),
    ]);

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < Constantes.larguraMenuLateral) {
        return Scaffold(
          body: conteudo,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _indice,
            onDestinationSelected: (i) => setState(() => _indice = i),
            destinations: [
              for (final (icone, sel, rotulo) in destinos)
                NavigationDestination(icon: icone, selectedIcon: sel, label: rotulo),
            ],
          ),
        );
      }
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: _indice,
            onDestinationSelected: (i) => setState(() => _indice = i),
            labelType: NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Icon(Icons.gavel_rounded,
                  color: Theme.of(context).colorScheme.primary,
                  semanticLabel: Constantes.nomeApp),
            ),
            destinations: [
              for (final (icone, sel, rotulo) in destinos)
                NavigationRailDestination(
                    icon: icone, selectedIcon: sel, label: Text(rotulo)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: conteudo),
        ]),
      );
    });
  }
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
          child: Row(children: [
            Icon(Icons.info_outline, size: 18, color: cores.onTertiaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Modo demonstração: dados fictícios',
                  style: TextStyle(color: cores.onTertiaryContainer)),
            ),
            TextButton(
              onPressed: context.read<SessaoController>().abrirConfiguracao,
              child: const Text('Conectar ao servidor'),
            ),
          ]),
      ),
    );
  }
}
