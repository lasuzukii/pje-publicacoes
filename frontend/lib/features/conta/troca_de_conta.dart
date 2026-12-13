import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/login.dart';
import '../../shared/widgets/estados.dart';
import '../sessao/sessao_controller.dart';
import 'conta_page.dart';

/// Várias contas no mesmo aparelho, cada uma com o seu e-mail: lista as
/// outras contas que já entraram aqui ("Trocar") e "Adicionar conta".
/// A conta aberta continua guardada para voltar com um toque.
class TrocaDeConta extends StatelessWidget {
  const TrocaDeConta({super.key});

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final outras = sessao.outrasContas;
    final tema = Theme.of(context);
    return Column(
      key: const Key('troca-de-conta'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (outras.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              'Outras pessoas neste aparelho',
              style: tema.textTheme.titleSmall,
            ),
          ),
        for (final c in outras)
          ListTile(
            key: ValueKey('trocar-conta-${c.id}'),
            leading: AvatarConta(membro: c.eu),
            title: Text(c.nome),
            subtitle: Text(c.eu.email),
            trailing: const Icon(Icons.swap_horiz),
            onTap: () => _trocar(context, c.id, c.nome),
          ),
        ListTile(
          key: const Key('entrar-outra-conta'),
          leading: const Icon(Icons.person_add_outlined),
          title: const Text('Adicionar outra conta'),
          subtitle: const Text(
            'Outra pessoa usa este aparelho? Cada uma entra com o próprio '
            'e-mail e troca com um toque. Para acompanhar mais um advogado, '
            'use "Monitorar advogado".',
          ),
          onTap: () => entrarComOutraConta(context),
        ),
      ],
    );
  }

  Future<void> _trocar(BuildContext context, String id, String nome) async {
    final sessao = context.read<SessaoController>();
    Navigator.of(context).popUntil((r) => r.isFirst);
    try {
      await sessao.trocarConta(id);
    } on ApiException catch (e) {
      if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }
}

/// Escolhe Google ou e-mail e entra com outra conta, sem sair da atual.
Future<void> entrarComOutraConta(BuildContext context) async {
  final sessao = context.read<SessaoController>();
  final provedor = await showModalBottomSheet<ProvedorLogin>(
    context: context,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Adicionar conta', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text(
              'A conta aberta agora fica guardada: dá para voltar para ela '
              'no Perfil, aba Conta.',
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('outra-conta-google'),
              onPressed: () => Navigator.pop(ctx, ProvedorLogin.google),
              icon: const Icon(Icons.account_circle_outlined),
              label: const Text('Entrar com Google'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('outra-conta-email'),
              onPressed: () => Navigator.pop(ctx, ProvedorLogin.email),
              icon: const Icon(Icons.mail_outline),
              label: const Text('Entrar com e-mail'),
            ),
          ],
        ),
      ),
    ),
  );
  if (provedor == null || !context.mounted) return;
  try {
    await sessao.entrarComOutraConta(provedor);
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  } on LoginCancelado {
    // fechou a janela: continua na conta atual
  } on ApiException catch (e) {
    if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
  }
}
