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
    if (!telaLarga(context)) {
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
