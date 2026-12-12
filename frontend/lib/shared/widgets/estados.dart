import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/voz.dart';
import '../../features/sessao/sessao_controller.dart';
import 'fala_estagiario.dart';

class Carregando extends StatelessWidget {
  const Carregando({super.key, this.mensagem});
  final String? mensagem;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (mensagem != null) ...[
            const SizedBox(height: 16),
            Text(Voz.tratar(mensagem!), textAlign: TextAlign.center),
          ],
        ],
      ),
    ),
  );
}

/// Tela de estado vazio com ícone, título, explicação e ação opcional.
class EstadoVazio extends StatelessWidget {
  const EstadoVazio({
    super.key,
    required this.icone,
    required this.titulo,
    this.texto,
    this.acao,
  });

  final IconData icone;
  final String titulo;
  final String? texto;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, size: 40, color: tema.colorScheme.outline),
              const SizedBox(height: 12),
              // O estagiário conta o que aconteceu, num balão.
              FalaEstagiario(titulo: titulo, texto: texto ?? ''),
              if (acao != null) ...[const SizedBox(height: 20), acao!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Mostra um erro com "Tentar de novo" e, se a chave estiver errada,
/// um atalho para a Configuração (sem beco sem saída).
class EstadoErro extends StatelessWidget {
  const EstadoErro({super.key, required this.erro, this.aoTentarDeNovo});

  final Object erro;
  final VoidCallback? aoTentarDeNovo;

  @override
  Widget build(BuildContext context) {
    final chave = erro is ApiException && (erro as ApiException).chaveInvalida;
    return EstadoVazio(
      icone: chave ? Icons.key_off_outlined : Icons.cloud_off_outlined,
      titulo: chave ? 'Chave de acesso incorreta' : 'Não foi possível carregar',
      texto: mensagemDeErro(erro),
      acao: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          if (aoTentarDeNovo != null)
            FilledButton.icon(
              onPressed: aoTentarDeNovo,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar de novo'),
            ),
          if (chave)
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                context.read<SessaoController>().abrirConfiguracao();
              },
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Abrir Configuração'),
            ),
        ],
      ),
    );
  }
}

/// Limita a largura do conteúdo em telas grandes e centraliza.
class LarguraLimitada extends StatelessWidget {
  // Sem limite por padrão: no computador a página ocupa toda a largura.
  const LarguraLimitada({
    super.key,
    required this.child,
    this.largura = double.infinity,
  });
  final Widget child;
  final double largura;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: largura),
      child: child,
    ),
  );
}

void mostrarAviso(
  BuildContext context,
  String texto, {
  bool erro = false,
  String? rotuloAcao,
  VoidCallback? acao,
}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Text(Voz.tratar(texto)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: erro ? Theme.of(context).colorScheme.error : null,
      action: acao == null || rotuloAcao == null
          ? null
          : SnackBarAction(label: rotuloAcao, onPressed: acao),
    ),
  );
}
