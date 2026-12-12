import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/ajudas.dart';
import '../../shared/widgets/ajuda.dart';
import '../../core/constantes.dart';
import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/formatos.dart';
import '../../data/models/perfil.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/escolha_estagiario.dart';
import '../sessao/sessao_controller.dart';
import 'perfil_form_page.dart';
import '../conta/conta_page.dart';
import '../conta/troca_de_conta.dart';

/// Aba "Perfil": dados do advogado, sincronização, troca de perfil e
/// configurações.
class PerfilPage extends StatefulWidget {
  const PerfilPage({super.key});

  @override
  State<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends State<PerfilPage> {
  bool _sincronizando = false;

  Future<void> _sincronizar(int dias) async {
    final sessao = context.read<SessaoController>();
    setState(() => _sincronizando = true);
    try {
      final s = await sessao.repo.sincronizar(sessao.perfil.id, dias: dias);
      if (mounted) {
        mostrarAviso(
          context,
          '${s.descricao} (${plural(s.encontradas, 'encontrada', 'encontradas')} em $dias dias)',
        );
      }
      await sessao.dadosAlterados();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _sincronizando = false);
    }
  }

  Future<void> _escolherSincronizacao() async {
    final dias = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Reler o Diário dos últimos...'),
        children: [
          for (final d in const [7, 30, 60, 90])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, d),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('$d dias'),
              ),
            ),
        ],
      ),
    );
    if (dias != null) _sincronizar(dias);
  }

  Future<void> _excluir() async {
    final sessao = context.read<SessaoController>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir perfil?'),
        content: Text(
          'O perfil de ${sessao.perfil.nome} e as anotações, favoritos e '
          'marcações de leitura dele serão apagados do servidor. '
          'Não dá para desfazer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await sessao.excluirPerfilAtual();
      if (mounted) mostrarAviso(context, 'Perfil excluído.');
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  void _abrirForm({Perfil? existente}) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PerfilFormPage(existente: existente)),
    );
  }

  void _editarEstagiario() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const EscolherEstagiarioPage()),
  );

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final perfil = sessao.perfil;
    final tema = Theme.of(context);
    final outros = sessao.perfisMonitorados
        .where((p) => p.id != perfil.id)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil'),
        actions: const [BotaoAjuda(falas: Ajudas.perfil)],
      ),
      body: LarguraLimitada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              key: const Key('perfil-cartao-perfil'),
              elevation: 0,
              color: tema.colorScheme.surfaceContainerHighest,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _abrirForm(existente: perfil),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  perfil.nome,
                                  style: tema.textTheme.titleLarge,
                                ),
                                if (perfil.oab.isNotEmpty)
                                  Text('OAB ${perfil.oab}'),
                                if (perfil.email.isNotEmpty)
                                  Text(
                                    perfil.email,
                                    style: tema.textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Editar perfil',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _abrirForm(existente: perfil),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        children: [
                          Text(
                            plural(
                              perfil.total,
                              'publicação encontrada',
                              'publicações encontradas',
                            ),
                            key: const Key('perfil-encontradas'),
                          ),
                          Text(
                            plural(perfil.naoLidas, 'não lida', 'não lidas'),
                          ),
                          Text(
                            'Salvas: ${perfil.salvas}',
                            key: const Key('perfil-salvas'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        perfil.email.isNotEmpty && perfil.receberEmail
                            ? 'Resumo diário por e-mail: todo dia às ${perfil.resumoHora}'
                            : 'Resumo diário por e-mail: desligado',
                        style: tema.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Estagiário separado do perfil: tela própria para nome,
            // desenho e cor.
            Card(
              key: const Key('perfil-cartao-estagiario'),
              elevation: 0,
              color: tema.colorScheme.surfaceContainerHighest,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _editarEstagiario,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      RostoEstagiario(sessao.estagiario, tamanho: 64),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sessao.estagiario.feminino
                                  ? 'Sua estagiária'
                                  : 'Seu estagiário',
                              style: tema.textTheme.labelLarge?.copyWith(
                                color: tema.colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              sessao.estagiario.nome,
                              style: tema.textTheme.titleLarge,
                            ),
                            Text(
                              'Cor ${sessao.estagiario.corPrincipal.nome}',
                              style: tema.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('perfil-estagiario'),
                        tooltip: 'Editar estagiário',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: _editarEstagiario,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: _sincronizando
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.update),
              title: Text(
                perfil.ultimaSincronizacao == null
                    ? 'Ainda não li o Diário para este perfil'
                    : 'Última atualização: ${dataHora(perfil.ultimaSincronizacao!)}',
                key: const Key('perfil-ultima-atualizacao'),
              ),
              subtitle: Text(
                sessao.offline
                    ? 'Sem internet, chefe. Atualizo quando a conexão voltar.'
                    : 'Toque para reler um período maior',
              ),
              enabled: !_sincronizando && !sessao.offline,
              onTap: _escolherSincronizacao,
            ),
            const Divider(),
            // Advogados monitorados por esta conta (os colegas com e-mail
            // próprio aparecem na aba Buscar, com filtro por advogado).
            if (outros.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  'Trocar de perfil',
                  style: tema.textTheme.titleSmall,
                ),
              ),
              for (final p in outros)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(p.nome),
                  subtitle: Text(
                    [
                      if (p.oab.isNotEmpty) 'OAB ${p.oab}',
                      plural(p.naoLidas, 'não lida', 'não lidas'),
                    ].join(' · '),
                  ),
                  onTap: () {
                    sessao.escolherPerfil(p);
                    mostrarAviso(context, 'Perfil de ${p.nome} selecionado.');
                  },
                ),
            ],
            ListTile(
              key: const Key('perfil-monitorar-mais'),
              leading: const Icon(Icons.person_add_alt_outlined),
              title: const Text('Monitorar mais um advogado'),
              subtitle: Text(
                sessao.logado
                    ? 'Acompanhe outro advogado com este mesmo e-mail'
                    : 'Acompanhar outro advogado',
              ),
              onTap: () => _abrirForm(),
            ),
            if (sessao.logado) const TrocaDeConta(),
            const Divider(),
            const _Aparencia(),
            if (sessao.conta case final conta?) ...[
              ListTile(
                key: const Key('perfil-conta'),
                leading: AvatarConta(membro: conta.eu),
                title: Text(conta.nome),
                subtitle: Text(
                  conta.escritorio.individual
                      ? conta.eu.email
                      : '${conta.eu.email} · ${conta.escritorio.nome}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ContaPage()),
                ),
              ),
              ListTile(
                key: const Key('perfil-sair'),
                leading: const Icon(Icons.logout),
                title: const Text('Sair da conta'),
                onTap: sessao.sair,
              ),
            ],
            // Com login o servidor é sempre o padrão: a tela só serve para
            // chave de acesso (administração) e para o modo demonstração.
            if (sessao.conta == null)
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                title: const Text('Configuração do servidor'),
                subtitle: Text(
                  sessao.modoDemo
                      ? 'Modo demonstração (dados fictícios)'
                      : sessao.servidor,
                ),
                onTap: sessao.abrirConfiguracao,
              ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: tema.colorScheme.error,
              ),
              title: Text(
                'Excluir este perfil',
                style: TextStyle(color: tema.colorScheme.error),
              ),
              onTap: _excluir,
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                '${Constantes.nomeApp} · versão ${Constantes.versaoApp}',
                style: tema.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modo claro/escuro e tamanho da letra (valem para este aparelho).
class _Aparencia extends StatelessWidget {
  const _Aparencia();

  static const _tamanhos = [
    (0.9, 'Pequena'),
    (1.0, 'Normal'),
    (1.15, 'Grande'),
    (1.3, 'Maior'),
  ];

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final tema = Theme.of(context);
    final atual = sessao.tamanhoLetra;
    final letra = _tamanhos
        .map((t) => t.$1)
        .reduce((a, b) => (a - atual).abs() <= (b - atual).abs() ? a : b);
    return Card(
      key: const Key('perfil-aparencia'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Aparência',
              style: tema.textTheme.titleMedium?.copyWith(
                color: tema.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<ThemeMode>(
                key: const Key('perfil-tema'),
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('Automático'),
                    icon: Icon(Icons.brightness_auto_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Claro'),
                    icon: Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Escuro'),
                    icon: Icon(Icons.dark_mode_outlined),
                  ),
                ],
                selected: {sessao.modoTema},
                onSelectionChanged: (v) => sessao.escolherModoTema(v.first),
              ),
            ),
            const SizedBox(height: 16),
            Text('Tamanho da letra', style: tema.textTheme.bodyMedium),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<double>(
                key: const Key('perfil-letra'),
                showSelectedIcon: false,
                segments: [
                  for (final (v, nome) in _tamanhos)
                    ButtonSegment(value: v, label: Text(nome)),
                ],
                selected: {letra},
                onSelectionChanged: (v) => sessao.escolherTamanhoLetra(v.first),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Vale só para este aparelho.',
              style: tema.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
