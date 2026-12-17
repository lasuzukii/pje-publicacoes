import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/estagiarios.dart';
import '../../core/voz.dart';
import '../../features/sessao/sessao_controller.dart';
import '../../core/raios.dart';

/// Fala do estagiário: um balão na cor escolhida saindo da foto dele, como
/// numa conversa. [foto] troca a foto (ex.: a editável, no Hoje); sem
/// [mostrarFoto] fica só o balão alinhado com a foto de cima.
class FalaEstagiario extends StatelessWidget {
  const FalaEstagiario({
    super.key,
    this.titulo,
    required this.texto,
    this.chaveTexto,
    this.foto,
    this.tamanhoFoto = 36,
    this.mostrarFoto = true,
    this.grande = false,
    this.fotoDentro = false,
  });

  /// Primeira linha em destaque (ex.: "Olá, chefe Paulo.").
  final String? titulo;
  final String texto;
  final Key? chaveTexto;
  final Widget? foto;
  final double tamanhoFoto;
  final bool mostrarFoto;
  final bool grande;

  /// Foto dentro do balão, que ocupa a largura toda (alinhado com os
  /// cartões e o seletor de advogado). Usado no topo de Novidades.
  final bool fotoDentro;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = context.select<SessaoController, Estagiario>((s) => s.estagiario);
    // Balão na cor escolhida, com texto branco (todas passam de 4,5:1).
    final fundo = e.cor;
    const frente = Colors.white;
    final larguraFoto = foto != null
        ? (tamanhoFoto < 48 ? 48.0 : tamanhoFoto)
        : tamanhoFoto;
    final textos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (titulo != null)
          Text(
            Voz.tratar(titulo!),
            style:
                (grande ? tema.textTheme.titleLarge : tema.textTheme.titleSmall)
                    ?.copyWith(color: frente, fontWeight: FontWeight.w700),
          ),
        if (texto.isNotEmpty)
          Text(
            Voz.tratar(texto),
            key: chaveTexto,
            style:
                (grande ? tema.textTheme.bodyLarge : tema.textTheme.bodyMedium)
                    ?.copyWith(color: frente),
          ),
      ],
    );
    if (fotoDentro) {
      return Semantics(
        container: true,
        label: '${e.nome} diz',
        child: Container(
          key: const Key('fala-estagiario'),
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: fundo,
            borderRadius: Raios.bBalao,
          ),
          child: Row(
            children: [
              foto ?? RostoEstagiario(e, tamanho: tamanhoFoto),
              const SizedBox(width: 12),
              Expanded(child: textos),
            ],
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      label: '${e.nome} diz',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (mostrarFoto)
            foto ?? RostoEstagiario(e, tamanho: tamanhoFoto)
          else
            SizedBox(width: larguraFoto),
          // Rabinho do balão, apontando para a foto.
          CustomPaint(
            size: const Size(8, 12),
            painter: _Rabinho(fundo, mostrar: mostrarFoto),
          ),
          Flexible(
            child: Container(
              key: const Key('fala-estagiario'),
              padding: EdgeInsets.fromLTRB(
                12,
                grande ? 10 : 8,
                12,
                grande ? 10 : 8,
              ),
              decoration: BoxDecoration(
                color: fundo,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(Raios.balao),
                  topRight: Radius.circular(Raios.balao),
                  bottomRight: Radius.circular(Raios.balao),
                  bottomLeft: Radius.circular(Raios.pequeno),
                ),
              ),
              child: textos,
            ),
          ),
        ],
      ),
    );
  }
}

class _Rabinho extends CustomPainter {
  _Rabinho(this.cor, {required this.mostrar});
  final Color cor;
  final bool mostrar;

  @override
  void paint(Canvas canvas, Size size) {
    if (!mostrar) return;
    final p = Path()
      ..moveTo(size.width, 0)
      ..lineTo(0, size.height)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(p, Paint()..color = cor);
  }

  @override
  bool shouldRepaint(_Rabinho old) => old.cor != cor || old.mostrar != mostrar;
}
