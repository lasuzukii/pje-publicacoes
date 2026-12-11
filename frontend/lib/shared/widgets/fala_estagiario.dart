import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/estagiarios.dart';
import '../../core/voz.dart';
import '../../features/sessao/sessao_controller.dart';

/// Fala do estagiário: um balão de mensagem saindo da foto dele, como numa
/// conversa. [foto] troca a foto (ex.: a editável, no Hoje); sem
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
  });

  /// Primeira linha em destaque (ex.: "Olá, doutor Paulo.").
  final String? titulo;
  final String texto;
  final Key? chaveTexto;
  final Widget? foto;
  final double tamanhoFoto;
  final bool mostrarFoto;
  final bool grande;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = context.select<SessaoController, Estagiario>((s) => s.estagiario);
    final escuro = tema.brightness == Brightness.dark;
    final fundo = escuro ? tema.colorScheme.surfaceContainerHighest : e.tom;
    final frente = escuro
        ? tema.colorScheme.onSurface
        : const Color(0xFF1B2A4A);
    final larguraFoto = foto != null
        ? (tamanhoFoto < 48 ? 48.0 : tamanhoFoto)
        : tamanhoFoto;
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
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                  bottomLeft: Radius.circular(4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (titulo != null)
                    Text(
                      Voz.tratar(titulo!),
                      style:
                          (grande
                                  ? tema.textTheme.titleLarge
                                  : tema.textTheme.titleSmall)
                              ?.copyWith(
                                color: frente,
                                fontWeight: FontWeight.w700,
                              ),
                    ),
                  if (texto.isNotEmpty)
                    Text(
                      Voz.tratar(texto),
                      key: chaveTexto,
                      style:
                          (grande
                                  ? tema.textTheme.bodyLarge
                                  : tema.textTheme.bodyMedium)
                              ?.copyWith(color: frente),
                    ),
                ],
              ),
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
