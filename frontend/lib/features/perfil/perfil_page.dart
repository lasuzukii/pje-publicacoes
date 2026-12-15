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
import '../../shared/widgets/foto_advogado.dart';
import '../sessao/sessao_controller.dart';
import 'perfil_form_page.dart';
import '../conta/conta_page.dart';
import '../conta/troca_de_conta.dart';
import '../../shared/widgets/logo_app.dart';

/// Aba "Configurações" (engrenagem), com três abas: "Advogados" (os que a
/// conta monitora: ver, editar, reler, parar de monitorar, monitorar mais um),
/// "Conta" (a pessoa: e-mail, outras pessoas neste aparelho, sair) e
/// "Estagiário e aparência".
class PerfilPage extends StatefulWidget {
  const PerfilPage({super.key});

  @override
  State<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends State<PerfilPage>
    with SingleTickerProviderStateMixin {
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

  Future<void> _excluir(Perfil alvo) async {
    final sessao = context.read<SessaoController>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Parar de monitorar ${alvo.nome}?'),
        content: const Text(
          'As anotações, as salvas e as marcações de leitura deste advogado '
          'serão apagadas do servidor. Não dá para desfazer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('perfil-excluir-confirmar'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Parar de monitorar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await sessao.excluirPerfil(alvo);
      if (!mounted) return;
      final aberto = sessao.perfilOuNulo;
      mostrarAviso(
        context,
        aberto == null
            ? 'Pronto, chefe. Parei de monitorar ${alvo.nome}.'
            : 'Parei de monitorar ${alvo.nome}. Agora você está vendo '
                  '${aberto.nome}.',
      );
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  void _abrirForm({Perfil? existente}) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PerfilFormPage(existente: existente)),
    );
  }

  late final TabController _abas = TabController(length: 3, vsync: this);
  int _pedidoVisto = 0;

  @override
  void dispose() {
    _abas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final perfil = sessao.perfil;
    final tema = Theme.of(context);

    // "Gerenciar advogados" no seletor do topo: abre a aba Advogados.
    if (sessao.pedidoConfiguracoes != _pedidoVisto) {
      _pedidoVisto = sessao.pedidoConfiguracoes;
      _abas.index = 0;
    }

    final cartao = Card(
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
                  Tooltip(
                    message: 'Mudar a foto',
                    child: InkWell(
                      key: const Key('perfil-foto'),
                      customBorder: const CircleBorder(),
                      onTap: () => escolherFotoDoAdvogado(context, perfil),
                      child: Stack(
                        children: [
                          FotoAdvogado(perfil, raio: 28),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: CircleAvatar(
                              radius: 10,
                              backgroundColor: tema.colorScheme.primary,
                              child: Icon(
                                Icons.photo_camera,
                                size: 12,
                                color: tema.colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Vendo agora',
                          style: tema.textTheme.labelMedium?.copyWith(
                            color: tema.colorScheme.primary,
                          ),
                        ),
                        Text(perfil.nome, style: tema.textTheme.titleLarge),
                        if (perfil.oab.isNotEmpty) Text('OAB ${perfil.oab}'),
                        if (perfil.email.isNotEmpty)
                          Text(perfil.email, style: tema.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Editar advogado',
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
    );

    final outros = [
      for (final p in sessao.perfisMonitorados)
        if (p.id != perfil.id) p,
    ];

    final abaAdvogados = ListView(
      key: const Key('perfil-lista-monitorar'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          sessao.logado
              ? 'Os advogados cujo Diário o estagiário lê para você. Troque '
                    'entre eles pelo nome no topo das abas.'
              : 'Acompanhe vários advogados e troque entre eles pelo nome no '
                    'topo das abas.',
          style: tema.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        cartao,
        ListTile(
          leading: _sincronizando
              ? const SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.update),
          title: Text(
            perfil.ultimaSincronizacao == null
                ? 'Ainda não li o Diário para este advogado'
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
        ListTile(
          key: const Key('perfil-excluir'),
          leading: Icon(
            Icons.person_off_outlined,
            color: tema.colorScheme.error,
          ),
          title: Text(
            'Parar de monitorar ${perfil.primeiroNome}',
            style: TextStyle(color: tema.colorScheme.error),
          ),
          onTap: () => _excluir(perfil),
        ),
        if (outros.isNotEmpty) ...[
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 4),
            child: Text(
              'Outros advogados que você monitora',
              style: tema.textTheme.titleSmall?.copyWith(
                color: tema.colorScheme.primary,
              ),
            ),
          ),
          for (final p in outros)
            ListTile(
              key: ValueKey('perfil-monitorado-${p.id}'),
              contentPadding: EdgeInsets.zero,
              leading: FotoAdvogado(p),
              title: Text(p.nome),
              subtitle: Text(
                [
                  if (p.oab.isNotEmpty) 'OAB ${p.oab}',
                  plural(p.naoLidas, 'não lida', 'não lidas'),
                ].join(' · '),
              ),
              onTap: () {
                sessao.escolherPerfil(p);
                mostrarAviso(context, 'Agora você está vendo ${p.nome}.');
              },
              trailing: PopupMenuButton<String>(
                tooltip: 'Opções de ${p.nome}',
                onSelected: (v) => switch (v) {
                  'abrir' => sessao.escolherPerfil(p),
                  _ => _excluir(p),
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'abrir',
                    child: Text('Ver este advogado'),
                  ),
                  PopupMenuItem(
                    value: 'excluir',
                    child: Text('Parar de monitorar'),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('perfil-monitorar-mais'),
          onPressed: () => _abrirForm(),
          icon: const Icon(Icons.person_add_alt_outlined),
          label: const Text('Monitorar advogado'),
        ),
      ],
    );

    final abaConta = ListView(
      key: const Key('perfil-lista-conta'),
      padding: const EdgeInsets.all(16),
      children: [
        if (sessao.conta case final conta?) ...[
          Text(
            'Sua conta é você: o e-mail com que você entra. Cada pessoa que '
            'usa este aparelho pode entrar com a própria conta.',
            style: tema.textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          ListTile(
            key: const Key('perfil-conta'),
            contentPadding: EdgeInsets.zero,
            leading: AvatarConta(membro: conta.eu),
            title: Text(conta.nome),
            subtitle: Text('Conectado como ${conta.eu.email}'),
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
            leading: const Icon(Icons.dns_outlined),
            title: const Text('Configuração do servidor'),
            subtitle: Text(
              sessao.modoDemo
                  ? 'Modo demonstração (dados fictícios)'
                  : sessao.servidor,
            ),
            onTap: sessao.abrirConfiguracao,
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

    return Scaffold(
      appBar: AppBar(
        leading: logoNaBarra(context),
        title: const Text('Configurações'),
        actions: const [BotaoAjuda(falas: Ajudas.perfil)],
        bottom: TabBar(
          controller: _abas,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(key: Key('perfil-aba-monitorar'), text: 'Advogados'),
            Tab(key: Key('perfil-aba-conta'), text: 'Conta'),
            Tab(
              key: Key('perfil-aba-personalizacao'),
              text: 'Estagiário e aparência',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _abas,
        children: [
          LarguraLimitada(child: abaAdvogados),
          LarguraLimitada(child: abaConta),
          const LarguraLimitada(child: _Personalizacao()),
        ],
      ),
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
        const Text(
          'O desenho vale para todos os advogados. A cor é de cada advogado '
          '(mude em Advogados, no lápis do advogado).',
        ),
        const SizedBox(height: 12),
        MontarEstagiario(
          valor: valor,
          mostrarCor: false,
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
