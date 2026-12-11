import 'package:material_ui/material_ui.dart';

/// A partir desta largura, os botões do topo mostram o nome ao lado do ícone.
const larguraRotulosTopo = 900.0;

bool telaLarga(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= larguraRotulosTopo;

/// Botão do topo da tela: só ícone no celular; ícone e nome curto no
/// computador, onde não dá para adivinhar o que o ícone faz.
class AcaoTopo extends StatelessWidget {
  const AcaoTopo({
    super.key,
    required this.icone,
    required this.rotulo,
    required this.dica,
    required this.aoTocar,
    this.selecionado = false,
  });

  final IconData icone;
  final String rotulo;
  final String dica;
  final VoidCallback? aoTocar;
  final bool selecionado;

  @override
  Widget build(BuildContext context) {
    if (!RotulosTopo.mostrar(context)) {
      return IconButton(
        tooltip: dica,
        isSelected: selecionado,
        icon: Icon(icone),
        onPressed: aoTocar,
      );
    }
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Tooltip(
        message: dica,
        child: TextButton.icon(
          style: selecionado
              ? TextButton.styleFrom(backgroundColor: cores.primaryContainer)
              : null,
          onPressed: aoTocar,
          icon: Icon(icone),
          label: Text(rotulo),
        ),
      ),
    );
  }
}

/// Diz aos botões do topo se cabem os nomes. No computador, a barra fica
/// na coluna da lista (mais estreita que a tela): lá quem decide é a
/// largura da coluna.
class RotulosTopo extends InheritedWidget {
  const RotulosTopo({super.key, required this.cabem, required super.child});

  final bool cabem;

  /// Largura de coluna a partir da qual os nomes cabem ao lado dos ícones.
  static const larguraMinima = 560.0;

  static bool mostrar(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RotulosTopo>()?.cabem ??
      telaLarga(context);

  @override
  bool updateShouldNotify(RotulosTopo old) => old.cabem != cabem;
}
