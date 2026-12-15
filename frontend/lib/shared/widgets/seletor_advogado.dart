import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/formatos.dart';
import '../../data/models/perfil.dart';
import '../../features/perfil/perfil_form_page.dart';
import '../../features/sessao/sessao_controller.dart';
import 'foto_advogado.dart';

/// "Vendo: Dra. Maria Souza · OAB 123456/SP ▾" no topo das abas que mostram
/// as publicações de um advogado. Diz de quem é o Diário na tela e troca de
/// advogado. (Trocar de pessoa/conta fica em Configurações > Conta, com a foto
/// e o e-mail: advogado tem balança, pessoa tem rosto.)
class BarraAdvogado extends StatelessWidget implements PreferredSizeWidget {
  const BarraAdvogado({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final perfil = context.select<SessaoController, Perfil?>(
      (s) => s.perfilOuNulo,
    );
    final todos = context.select<SessaoController, bool>(
      (s) => s.todosOsAdvogados,
    );
    if (perfil == null) return const SizedBox(height: 52);
    final rotulo = todos
        ? 'Todos os advogados'
        : perfil.oab.isEmpty
        ? perfil.nome
        : '${perfil.nome} · OAB ${perfil.oab}';
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        child: Semantics(
          button: true,
          label: 'Vendo as publicações de $rotulo. Trocar de advogado',
          excludeSemantics: true,
          child: Material(
            color: cores.secondaryContainer,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('seletor-advogado'),
              onTap: () => escolherAdvogado(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 42),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!todos && perfil.foto != null)
                        FotoAdvogado(perfil, raio: 13)
                      else
                        Icon(
                          Icons.balance,
                          size: 20,
                          color: cores.onSecondaryContainer,
                        ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          rotulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tema.textTheme.titleMedium?.copyWith(
                            color: cores.onSecondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_drop_down,
                        color: cores.onSecondaryContainer,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lista dos advogados desta conta para trocar, mais "Monitorar advogado" e
/// "Gerenciar advogados".
Future<void> escolherAdvogado(BuildContext context) async {
  final sessao = context.read<SessaoController>();
  final escolha = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (ctx) {
      final atual = sessao.perfilOuNulo?.id;
      final meus = sessao.perfisMonitorados;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .8,
          ),
          child: ListView(
            key: const Key('seletor-advogado-lista'),
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  'Advogados que você monitora',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
              if (meus.length > 1)
                ListTile(
                  key: const Key('seletor-advogado-todos'),
                  leading: Icon(
                    sessao.todosOsAdvogados
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: sessao.todosOsAdvogados
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  title: const Text('Todos os advogados'),
                  subtitle: const Text(
                    'Novidades e Publicações de todos juntos',
                  ),
                  selected: sessao.todosOsAdvogados,
                  onTap: () => Navigator.pop(ctx, 'todos'),
                ),
              for (final p in meus)
                ListTile(
                  key: ValueKey('seletor-advogado-${p.id}'),
                  leading: Icon(
                    p.id == atual && !sessao.todosOsAdvogados
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: p.id == atual && !sessao.todosOsAdvogados
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  title: Text(p.nome),
                  subtitle: Text(
                    [
                      if (p.oab.isNotEmpty) 'OAB ${p.oab}',
                      plural(p.naoLidas, 'não lida', 'não lidas'),
                    ].join(' · '),
                  ),
                  selected: p.id == atual && !sessao.todosOsAdvogados,
                  onTap: () => Navigator.pop(ctx, p),
                ),
              const Divider(),
              ListTile(
                key: const Key('seletor-monitorar'),
                leading: const Icon(Icons.person_add_alt_outlined),
                title: const Text('Monitorar advogado'),
                onTap: () => Navigator.pop(ctx, 'novo'),
              ),
              ListTile(
                key: const Key('seletor-gerenciar'),
                leading: const Icon(Icons.settings_outlined),
                title: const Text('Gerenciar advogados'),
                onTap: () => Navigator.pop(ctx, 'gerenciar'),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (!context.mounted) return;
  switch (escolha) {
    case 'todos':
      sessao.verTodosOsAdvogados(true);
    case final Perfil p when p.id != sessao.perfilOuNulo?.id:
      await sessao.escolherPerfil(p);
    case final Perfil _:
      sessao.verTodosOsAdvogados(false);
    case 'novo':
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const PerfilFormPage()));
    case 'gerenciar':
      sessao.pedirConfiguracoes();
  }
}
