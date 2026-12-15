import 'package:material_ui/material_ui.dart';

import '../../core/constantes.dart';

/// Logo do Digníssimo Estagiário (documento em "D"), com o miolo claro para
/// ler bem no tema claro e no escuro. Gerado por `design/logo/gerar.py`.
class LogoApp extends StatelessWidget {
  const LogoApp({super.key, this.tamanho = 32});

  final double tamanho;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/logo/logo.png',
      key: const Key('logo-app'),
      width: tamanho,
      height: tamanho,
      filterQuality: FilterQuality.medium,
      semanticLabel: Constantes.nomeApp,
    );
  }
}

/// Logo à esquerda do título nas abas principais do celular, onde não há
/// menu lateral. No computador (menu lateral) e em telas com "voltar": nada.
Widget? logoNaBarra(BuildContext context) {
  final estreita =
      MediaQuery.sizeOf(context).width < Constantes.larguraMenuLateral;
  final podeVoltar = ModalRoute.of(context)?.canPop ?? false;
  if (!estreita || podeVoltar) return null;
  return const Padding(
    padding: EdgeInsets.all(12),
    child: LogoApp(tamanho: 28),
  );
}
