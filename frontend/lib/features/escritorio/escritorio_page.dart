import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/perfil.dart';
import '../../shared/widgets/estados.dart';
import '../conta/conta_page.dart';
import '../conta/troca_de_conta.dart';
import '../notificacoes/notificacoes_page.dart';
import '../perfil/perfil_form_page.dart';
import '../sessao/sessao_controller.dart';

/// Aba "Escritório" (com login): "Advogados" (quem é do escritório, convites,
/// mais advogados nesta conta e outras contas neste computador) e
/// "Notificações" (menções com @).
///
/// Os três jeitos convivem no mesmo escritório: uma pessoa monitora vários
/// advogados com um e-mail só; duas pessoas alternam as contas no mesmo
/// computador; ou cada um usa o próprio e-mail no próprio computador.
class EscritorioPage extends StatelessWidget {
  const EscritorioPage({super.key});

  @override
  Widget build(BuildContext context) {
    final naoLidas = context.select<SessaoController, int>(
      (s) => s.notificacoesNaoLidas,
    );
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Escritório'),
          bottom: TabBar(
            tabs: [
              const Tab(key: Key('escritorio-advogados'), text: 'Advogados'),
              Tab(
                key: const Key('escritorio-notificacoes'),
                child: Badge(
                  isLabelVisible: naoLidas > 0,
                  offset: const Offset(14, -6),
                  label: Text(naoLidas > 99 ? '99+' : '$naoLidas'),
                  child: const Text(
                    'Notificações',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
        body: const TabBarView(
          children: [_Advogados(), NotificacoesPage(embutida: true)],
        ),
      ),
    );
  }
}

class _Advogados extends StatelessWidget {
  const _Advogados();

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final conta = sessao.conta;
    final tema = Theme.of(context);
    if (conta == null) return const Carregando();
    final donos = {
      for (final m in conta.escritorio.membros)
        if (m.perfilId != null) m.perfilId!: m,
    };
    final monitorados = {for (final p in sessao.perfisMonitorados) p.id};
    final atual = sessao.perfilOuNulo?.id;

    String quem(Perfil p) {
      final dono = donos[p.id];
      if (dono != null && dono.id == conta.id) return 'Você';
      if (dono == null && sessao.eMeuAdvogado(p)) return 'Você';
      if (dono != null) return '${dono.nome} · ${dono.email}';
      return 'Monitorado com este e-mail';
    }

    return LarguraLimitada(
      largura: 640,
      child: ListView(
        key: const Key('escritorio-lista'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Advogados',
              style: tema.textTheme.titleSmall?.copyWith(
                color: tema.colorScheme.primary,
              ),
            ),
          ),
          for (final p in sessao.perfis)
            ListTile(
              key: ValueKey('escritorio-advogado-${p.id}'),
              leading: CircleAvatar(
                child: Text(p.nome.isEmpty ? '?' : p.nome[0].toUpperCase()),
              ),
              title: Text(p.nome),
              subtitle: Text(
                [if (p.oab.isNotEmpty) 'OAB ${p.oab}', quem(p)].join(' · '),
              ),
              trailing: p.id == atual
                  ? const Chip(label: Text('Aberto'))
                  : monitorados.contains(p.id)
                  ? const Icon(Icons.swap_horiz)
                  : null,
              // os advogados desta conta abrem aqui; os colegas com e-mail
              // próprio aparecem na aba Buscar, com filtro por advogado
              onTap: p.id != atual && monitorados.contains(p.id)
                  ? () {
                      sessao.escolherPerfil(p);
                      mostrarAviso(context, 'Perfil de ${p.nome} aberto.');
                    }
                  : null,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: OutlinedButton.icon(
              key: const Key('escritorio-monitorar-mais'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PerfilFormPage()),
              ),
              icon: const Icon(Icons.person_add_alt_outlined),
              label: const Text('Monitorar mais um advogado com este e-mail'),
            ),
          ),
          const Divider(),
          const ContaPage(soEscritorio: true),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Neste computador',
              style: tema.textTheme.titleSmall?.copyWith(
                color: tema.colorScheme.primary,
              ),
            ),
          ),
          const TrocaDeConta(),
        ],
      ),
    );
  }
}
