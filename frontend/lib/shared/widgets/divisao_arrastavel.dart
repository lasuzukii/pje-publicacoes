import 'package:material_ui/material_ui.dart';

/// Duas colunas com uma divisória que dá para arrastar (mouse ou dedo) para
/// deixar a da esquerda maior ou menor. A posição fica guardada por [nome]
/// enquanto o app está aberto.
class DivisaoArrastavel extends StatefulWidget {
  const DivisaoArrastavel({
    super.key,
    required this.nome,
    required this.esquerda,
    required this.direita,
    this.fracaoInicial = .42,
    this.minimo = 300,
  });

  final String nome;
  final Widget esquerda;
  final Widget direita;
  final double fracaoInicial;

  /// Largura mínima de cada lado.
  final double minimo;

  static final _posicoes = <String, double>{};

  @override
  State<DivisaoArrastavel> createState() => _DivisaoArrastavelState();
}

class _DivisaoArrastavelState extends State<DivisaoArrastavel> {
  late double _fracao =
      DivisaoArrastavel._posicoes[widget.nome] ?? widget.fracaoInicial;

  void _mover(double fracao) {
    setState(() => _fracao = fracao);
    DivisaoArrastavel._posicoes[widget.nome] = fracao;
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final total = c.maxWidth;
        final min = widget.minimo.clamp(0.0, total / 2);
        final largura = (_fracao * total).clamp(min, total - min);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: largura, child: widget.esquerda),
            Semantics(
              label: 'Arrastar para mudar a largura das colunas',
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  key: Key('divisao-${widget.nome}'),
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: (d) => _mover(
                    ((largura + d.delta.dx).clamp(min, total - min)) / total,
                  ),
                  onDoubleTap: () => _mover(widget.fracaoInicial),
                  child: SizedBox(
                    width: 9,
                    child: Center(
                      child: Container(width: 1, color: cores.outlineVariant),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: widget.direita),
          ],
        );
      },
    );
  }
}
