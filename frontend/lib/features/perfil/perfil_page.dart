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

/// Aba "Perfil" (configurações), com três abas: "Conta" (advogado aberto,
/// conta, adicionar conta, sair), "Monitorar advogados" e "Personalização"
/// (estagiário e aparência).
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

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final perfil = sessao.perfil;
    final tema = Theme.of(context);

    final abaConta = ListView(
      key: const Key('perfil-lista-conta'),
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
                            Text(perfil.nome, style: tema.textTheme.titleLarge),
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
                      Text(plural(perfil.naoLidas, 'não lida', 'não lidas')),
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
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const ContaPage())),
          ),
          const TrocaDeConta(),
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
          leading: Icon(Icons.delete_outline, color: tema.colorScheme.error),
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
    );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Perfil'),
          actions: const [BotaoAjuda(falas: Ajudas.perfil)],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(key: Key('perfil-aba-conta'), text: 'Conta'),
              Tab(
                key: Key('perfil-aba-monitorar'),
                text: 'Monitorar advogados',
              ),
              Tab(
                key: Key('perfil-aba-personalizacao'),
                text: 'Personalização',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            LarguraLimitada(child: abaConta),
            LarguraLimitada(child: _Monitorar(aoNovo: () => _abrirForm())),
            const LarguraLimitada(child: _Personalizacao()),
          ],
        ),
      ),
    );
  }
}

/// Advogados que esta conta acompanha: trocar de um para outro e monitorar
/// mais um. (Os colegas do escritório ficam na aba Escritório.)
class _Monitorar extends StatelessWidget {
  const _Monitorar({required this.aoNovo});
  final VoidCallback aoNovo;

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final tema = Theme.of(context);
    final atual = sessao.perfilOuNulo?.id;
    return ListView(
      key: const Key('perfil-lista-monitorar'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            sessao.logado
                ? 'Acompanhe vários advogados com este mesmo e-mail e troque '
                      'entre eles com um toque.'
                : 'Acompanhe vários advogados e troque entre eles com um '
                      'toque.',
            style: tema.textTheme.bodyMedium,
          ),
        ),
        for (final p in sessao.perfisMonitorados)
          ListTile(
            key: ValueKey('perfil-monitorado-${p.id}'),
            leading: CircleAvatar(
              child: Text(p.nome.isEmpty ? '?' : p.nome[0].toUpperCase()),
            ),
            title: Text(p.nome),
            subtitle: Text(
              [
                if (p.oab.isNotEmpty) 'OAB ${p.oab}',
                plural(p.naoLidas, 'não lida', 'não lidas'),
              ].join(' · '),
            ),
            trailing: p.id == atual
                ? const Chip(label: Text('Aberto'))
                : const Icon(Icons.swap_horiz),
            onTap: p.id == atual
                ? null
                : () {
                    sessao.escolherPerfil(p);
                    mostrarAviso(context, 'Perfil de ${p.nome} aberto.');
                  },
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: OutlinedButton.icon(
            key: const Key('perfil-monitorar-mais'),
            onPressed: aoNovo,
            icon: const Icon(Icons.person_add_alt_outlined),
            label: const Text('Monitorar mais um advogado'),
          ),
        ),
      ],
    );
  }
}

/// Desenho e cor do estagiário, e a aparência do app.
class _Personalizacao extends StatefulWidget {
  const _Personalizacao();

  @override
  State<_Personalizacao> createState() => _PersonalizacaoState();
}

class _PersonalizacaoState extends State<_Personalizacao> {
  Estagiario? _valor;
  bool _salvando = false;

  Future<void> _salvar(Estagiario e) async {
    final sessao = context.read<SessaoController>();
    setState(() => _salvando = true);
    try {
      await sessao.escolherEstagiario(e);
      if (!mounted) return;
      setState(() => _valor = null);
      mostrarAviso(context, '${e.titulo} às suas ordens, chefe.');
    } on ApiException catch (erro) {
      if (mounted) mostrarAviso(context, erro.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final valor = _valor ?? sessao.estagiario;
    final mudou = valor != sessao.estagiario;
    return ListView(
      key: const Key('perfil-lista-personalizacao'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Escolha seu estagiário',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        const Text('O desenho e a cor valem para o app e para o e-mail.'),
        const SizedBox(height: 12),
        MontarEstagiario(
          valor: valor,
          aoMudar: (e) => setState(() => _valor = e),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('estagiario-salvar'),
          style: FilledButton.styleFrom(
            backgroundColor: valor.cor,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: _salvando || !mudou ? null : () => _salvar(valor),
          child: const Text('Salvar'),
        ),
        const SizedBox(height: 8),
        const _Aparencia(),
      ],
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
