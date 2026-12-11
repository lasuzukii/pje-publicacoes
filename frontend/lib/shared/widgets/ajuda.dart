import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../features/sessao/sessao_controller.dart';
import 'fala_estagiario.dart';

/// Botão "?" no topo de cada página: o estagiário aparece e explica, em
/// balões de conversa, como a página funciona. As explicações ficam aqui
/// para a página em si ficar limpa.
class BotaoAjuda extends StatelessWidget {
  const BotaoAjuda({super.key, required this.falas, this.chave = 'ajuda'});

  /// Uma fala por balão.
  final List<String> falas;
  final String chave;

  @override
  Widget build(BuildContext context) => IconButton(
        key: Key(chave),
        tooltip: 'Ajuda',
        icon: const Icon(Icons.help_outline),
        onPressed: () => mostrarAjuda(context, falas),
      );
}

Future<void> mostrarAjuda(BuildContext context, List<String> falas) {
  final sessao = context.read<SessaoController>();
  return showDialog<void>(
    context: context,
    builder: (ctx) => ChangeNotifierProvider.value(
      value: sessao,
      child: Dialog(
        key: const Key('ajuda-janela'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 20, 16, 8),
                  children: [
                    for (var i = 0; i < falas.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        // A foto só na última fala, como numa conversa.
                        child: FalaEstagiario(
                          texto: falas[i],
                          mostrarFoto: i == falas.length - 1,
                          tamanhoFoto: 40,
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const Key('ajuda-entendi'),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Entendi'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
