import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../data/models/conta.dart';
import '../../data/models/perfil.dart';
import '../../shared/widgets/estados.dart';
import '../conta/conta_page.dart';
import '../notificacoes/notificacoes_page.dart';
import '../perfil/perfil_form_page.dart';
import '../publicacoes/encaminhar.dart';
import '../../shared/widgets/foto_advogado.dart';
import '../sessao/sessao_controller.dart';
import '../../shared/widgets/logo_app.dart';

/// A partir desta largura, o escritório e as notificações ficam lado a lado.
const _larguraLadoALado = 900.0;

/// Aba "Escritório" (com login).
///
/// Um escritório é um grupo de pessoas que juntam alguns dos advogados que
/// monitoram para ver as publicações e anotações umas das outras.
/// - Sem escritório: "Criar escritório" e "Entrar com código".
/// - Com um: abre direto no escritório.
/// - Com mais de um: primeiro um cartão por escritório; tocar abre.
///
/// Dentro do escritório: Pessoas, Advogados e o botão "Adicionar" (convidar
/// com código ou pôr meus advogados). No computador as notificações ficam
/// ao lado; no celular, numa aba.
class EscritorioPage extends StatefulWidget {
  const EscritorioPage({super.key});

  @override
  State<EscritorioPage> createState() => _EscritorioPageState();
}

class _EscritorioPageState extends State<EscritorioPage> {
  late final SessaoController _sessao = context.read<SessaoController>();

  /// Com mais de um escritório: mostra os cartões até a pessoa escolher.
  bool _escolhendo = true;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _recarregar();
  }

  Future<void> _recarregar() async {
    try {
      await _sessao.recarregarConta();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _fazer(Future<void> Function() acao, {String? ok}) async {
    setState(() => _ocupado = true);
    try {
      await acao();
      if (ok != null && mounted) mostrarAviso(context, ok);
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _escolher(EscritorioDaConta e) => _fazer(() async {
    await _sessao.abrirEscritorio(e.id);
    setState(() => _escolhendo = false);
  });

  Future<void> _criar() async {
    final nome = await pedirTexto(
      context,
      titulo: 'Criar escritório',
      rotulo: 'Nome do escritório',
      ajuda:
          'Depois toque em "Adicionar" para convidar pessoas e pôr seus '
          'advogados nele.',
      botao: 'Criar',
    );
    if (nome == null || nome.length < 2) return;
    await _fazer(() async {
      await _sessao.criarEscritorio(nome);
      setState(() => _escolhendo = false);
    }, ok: 'Escritório criado. Toque em "Adicionar" para chamar as pessoas.');
  }

  @override
  Widget build(BuildContext context) {
    final conta = context.watch<SessaoController>().conta;
    if (conta == null) return const Scaffold(body: Carregando());
    final escritorios = conta.escritoriosDeVerdade;
    final aberto = !conta.escritorio.individual;
    final varios = escritorios.length > 1;

    final acoesGerais = [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: OutlinedButton.icon(
          key: const Key('conta-criar-escritorio'),
          onPressed: _ocupado ? null : _criar,
          icon: const Icon(Icons.add_business_outlined),
          label: const Text('Criar escritório'),
        ),
      ),
      const ConvitesRecebidos(botaoEntrar: true),
    ];

    // Sem escritório, ou escolhendo entre vários: uma página só, sem abas.
    if (escritorios.isEmpty || !aberto || (varios && _escolhendo)) {
      return Scaffold(
        appBar: AppBar(
          leading: logoNaBarra(context),
          title: const Text('Escritório'),
          actions: [_SeloNotificacoes(aoAbrir: () => _abrirNotificacoes())],
        ),
        body: LarguraLimitada(
          largura: 640,
          child: AbsorbPointer(
            absorbing: _ocupado,
            child: RefreshIndicator(
              onRefresh: _recarregar,
              child: ListView(
                key: const Key('escritorio-lista'),
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  if (escritorios.isEmpty || !aberto && !varios)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Text(
                        'Um escritório junta pessoas que querem ver as '
                        'publicações e anotações umas das outras. Crie um e '
                        'convide os colegas com um código, ou entre com o '
                        'código que recebeu.',
                      ),
                    )
                  else ...[
                    const _Titulo('Seus escritórios'),
                    for (final e in escritorios)
                      Card(
                        key: ValueKey('escritorio-cartao-${e.id}'),
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: const Icon(Icons.apartment_outlined),
                          title: Text(e.nome),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (e.notificacoesNaoLidas > 0)
                                Badge(
                                  key: ValueKey('escritorio-avisos-${e.id}'),
                                  label: Text('${e.notificacoesNaoLidas}'),
                                  child: const Icon(
                                    Icons.notifications_outlined,
                                  ),
                                ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                          onTap: _ocupado ? null : () => _escolher(e),
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  ...acoesGerais,
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Dentro de um escritório.
    final voltar = varios
        ? IconButton(
            key: const Key('escritorio-voltar'),
            tooltip: 'Seus escritórios',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => setState(() => _escolhendo = true),
          )
        : null;
    final detalhe = _DetalheEscritorio(
      ocupado: _ocupado,
      fazer: _fazer,
      aoRecarregar: _recarregar,
      rodape: varios ? const [] : acoesGerais,
      aoSair: () => setState(() => _escolhendo = true),
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= _larguraLadoALado) {
          return Scaffold(
            appBar: AppBar(
              leading: voltar,
              automaticallyImplyLeading: false,
              title: Text(conta.escritorio.nome),
            ),
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 5, child: detalhe),
                const VerticalDivider(width: 1),
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          'Notificações',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const Expanded(
                        key: Key('escritorio-notificacoes-lado'),
                        child: NotificacoesPage(embutida: true),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        final naoLidas = context.select<SessaoController, int>(
          (s) => s.notificacoesNaoLidas,
        );
        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              leading: voltar,
              automaticallyImplyLeading: false,
              title: Text(conta.escritorio.nome),
              bottom: TabBar(
                tabs: [
                  const Tab(
                    key: Key('escritorio-advogados'),
                    text: 'Escritório',
                  ),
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
            body: TabBarView(
              children: [detalhe, const NotificacoesPage(embutida: true)],
            ),
          ),
        );
      },
    );
  }

  /// Sem escritório aberto: as menções antigas abrem numa página própria.
  Future<void> _abrirNotificacoes() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const NotificacoesPage()));
}

/// Sino com o número de menções (na página sem escritório aberto).
class _SeloNotificacoes extends StatelessWidget {
  const _SeloNotificacoes({required this.aoAbrir});
  final VoidCallback aoAbrir;

  @override
  Widget build(BuildContext context) {
    final n = context.select<SessaoController, int>(
      (s) => s.notificacoesNaoLidas,
    );
    return IconButton(
      tooltip: 'Notificações',
      onPressed: aoAbrir,
      icon: Badge(
        isLabelVisible: n > 0,
        label: Text(n > 99 ? '99+' : '$n'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

/// O escritório aberto: nome, "Adicionar", pessoas e advogados.
class _DetalheEscritorio extends StatefulWidget {
  const _DetalheEscritorio({
    required this.ocupado,
    required this.fazer,
    required this.aoRecarregar,
    required this.rodape,
    required this.aoSair,
  });

  final bool ocupado;
  final Future<void> Function(Future<void> Function() acao, {String? ok}) fazer;
  final Future<void> Function() aoRecarregar;
  final List<Widget> rodape;
  final VoidCallback aoSair;

  @override
  State<_DetalheEscritorio> createState() => _DetalheEscritorioState();
}

class _DetalheEscritorioState extends State<_DetalheEscritorio> {
  late final SessaoController _sessao = context.read<SessaoController>();
  List<Convite> _pendentes = const [];

  @override
  void initState() {
    super.initState();
    _carregarPendentes();
  }

  /// Convites por e-mail da versão anterior que ainda não foram aceitos.
  Future<void> _carregarPendentes() async {
    final conta = _sessao.conta;
    if (conta == null || !conta.dono) return;
    try {
      final lista = await _sessao.contaRepo.listarConvites();
      if (mounted) setState(() => _pendentes = lista);
    } on ApiException {
      // só informativo
    }
  }

  Future<void> _renomear(Escritorio esc) async {
    final nome = await pedirTexto(
      context,
      titulo: 'Nome do escritório',
      rotulo: 'Nome',
      inicial: esc.nome,
    );
    if (nome == null || nome.length < 2) return;
    await widget.fazer(
      () async => _sessao.definirConta(
        await _sessao.contaRepo.atualizarEscritorio(nome: nome),
      ),
    );
  }

  Future<void> _adicionar() async {
    final escolha = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Adicionar ao escritório',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
            ),
            ListTile(
              key: const Key('adicionar-convidar'),
              leading: const Icon(Icons.vpn_key_outlined),
              title: const Text('Convidar pessoas'),
              subtitle: const Text(
                'Um código para copiar e mandar. Quem tiver o código entra.',
              ),
              onTap: () => Navigator.pop(ctx, 'convidar'),
            ),
            ListTile(
              key: const Key('adicionar-advogados'),
              leading: const Icon(Icons.balance),
              title: const Text('Adicionar meus advogados'),
              subtitle: const Text(
                'Escolha quais advogados que você monitora entram aqui',
              ),
              onTap: () => Navigator.pop(ctx, 'advogados'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (escolha) {
      case 'convidar':
        await mostrarCodigoDoEscritorio(context);
      case 'advogados':
        await escolherMeusAdvogados(context);
    }
  }

  /// Pergunta antes de tirar ou cancelar, com o nome de quem sai.
  Future<bool> _confirmar(String titulo, String texto, String botao) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(titulo),
          content: Text(texto),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('escritorio-confirmar'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(botao),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _tirarAdvogado(AdvogadoDoEscritorio a) async {
    if (!await _confirmar(
      'Tirar ${a.nome} do escritório?',
      'As publicações dele deixam de aparecer para o escritório. '
          'Ele continua monitorado por quem o acompanha.',
      'Tirar',
    )) {
      return;
    }
    await widget.fazer(() async {
      await _sessao.contaRepo.tirarAdvogado(a.perfilId);
      await widget.aoRecarregar();
      await _sessao.recarregarPerfis();
    }, ok: '${a.nome} saiu do escritório (continua monitorado).');
  }

  Future<void> _tirarPessoa(Membro m) async {
    if (!await _confirmar(
      'Tirar ${m.nome} do escritório?',
      '${m.nome} deixa de ver as publicações e anotações daqui. '
          'Dá para convidar de novo depois.',
      'Tirar',
    )) {
      return;
    }
    await widget.fazer(() async {
      await _sessao.contaRepo.removerMembro(m.id);
      await widget.aoRecarregar();
    }, ok: '${m.nome} saiu do escritório.');
  }

  Future<void> _sair(Conta conta) async {
    if (!await _confirmar(
      'Sair de ${conta.escritorio.nome}?',
      'Você deixa de ver as publicações e anotações deste escritório. '
          'Para voltar, vai precisar do código de novo.',
      'Sair',
    )) {
      return;
    }
    await widget.fazer(() async {
      await _sessao.contaRepo.removerMembro(conta.id);
      await _sessao.contaMudouDeEscritorio(await _sessao.contaRepo.obter());
      widget.aoSair();
    });
  }

  /// Só quem criou. Pergunta antes, explicando o que some e o que fica.
  Future<void> _excluir(Conta conta) async {
    final esc = conta.escritorio;
    final outras = esc.membros.where((m) => m.id != conta.id).length;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final cores = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: Icon(Icons.delete_forever_outlined, color: cores.error),
          title: Text('Excluir ${esc.nome}?'),
          content: Text(
            [
              if (outras > 0)
                'Todas as pessoas saem do escritório '
                    '(${outras == 1 ? '1 pessoa além de você' : '$outras pessoas além de você'}) '
                    'e deixam de ver as publicações e anotações umas das '
                    'outras.',
              'O código de convite deixa de valer.',
              'Os advogados não são apagados: cada um continua com quem o '
                  'monitora, com as publicações, anotações e anexos.',
              'Não dá para desfazer.',
            ].join('\n\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('escritorio-excluir-confirmar'),
              style: FilledButton.styleFrom(
                backgroundColor: cores.error,
                foregroundColor: cores.onError,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Excluir escritório'),
            ),
          ],
        );
      },
    );
    if (confirmou != true) return;
    await widget.fazer(() async {
      await _sessao.contaMudouDeEscritorio(
        await _sessao.contaRepo.excluirEscritorio(esc.id),
      );
      widget.aoSair();
    }, ok: '${esc.nome} foi excluído.');
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final conta = sessao.conta!;
    final esc = conta.escritorio;
    final tema = Theme.of(context);
    final meus = {for (final p in sessao.perfisMonitorados) p.id};

    return LarguraLimitada(
      largura: 640,
      child: AbsorbPointer(
        absorbing: widget.ocupado,
        child: RefreshIndicator(
          onRefresh: () async {
            await widget.aoRecarregar();
            await _carregarPendentes();
          },
          child: ListView(
            key: const Key('escritorio-detalhe'),
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              ListTile(
                key: const Key('escritorio-nome'),
                leading: const Icon(Icons.apartment_outlined),
                title: Text(esc.nome, style: tema.textTheme.titleMedium),
                subtitle: Text(
                  '${esc.membros.length} '
                  '${esc.membros.length == 1 ? 'pessoa' : 'pessoas'} · '
                  '${esc.advogados.length} '
                  '${esc.advogados.length == 1 ? 'advogado' : 'advogados'}',
                ),
                trailing: conta.dono
                    ? IconButton(
                        tooltip: 'Mudar o nome',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _renomear(esc),
                      )
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: FilledButton.icon(
                  key: const Key('escritorio-adicionar'),
                  onPressed: _adicionar,
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar'),
                ),
              ),
              const _Titulo('Pessoas'),
              for (final m in esc.membros)
                ListTile(
                  key: ValueKey('escritorio-membro-${m.id}'),
                  leading: AvatarConta(membro: m),
                  title: Text(m.id == conta.id ? '${m.nome} (você)' : m.nome),
                  subtitle: Text(m.email),
                  trailing: conta.dono && !m.dono
                      ? IconButton(
                          tooltip: 'Tirar do escritório',
                          icon: const Icon(Icons.person_remove_outlined),
                          onPressed: () => _tirarPessoa(m),
                        )
                      : null,
                ),
              for (final c in _pendentes)
                ListTile(
                  leading: const Icon(Icons.schedule_send_outlined),
                  title: Text(c.email),
                  subtitle: Text('Convite pendente · código ${c.codigo}'),
                  trailing: IconButton(
                    tooltip: 'Cancelar convite',
                    icon: const Icon(Icons.close),
                    onPressed: () async {
                      if (!await _confirmar(
                        'Cancelar o convite de ${c.email}?',
                        'O código deste convite deixa de valer.',
                        'Cancelar convite',
                      )) {
                        return;
                      }
                      await widget.fazer(() async {
                        await _sessao.contaRepo.cancelarConvite(c.id);
                        await _carregarPendentes();
                      });
                    },
                  ),
                ),
              const _Titulo('Advogados'),
              if (esc.advogados.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                    'Nenhum advogado ainda. Toque em "Adicionar" e escolha '
                    'quais dos seus advogados entram no escritório.',
                  ),
                ),
              for (final a in esc.advogados)
                ListTile(
                  key: ValueKey('escritorio-advogado-${a.perfilId}'),
                  leading: AvatarInicial(
                    nome: a.nome,
                    foto: imagemDaFoto(a.foto),
                    cor: _corDoAdvogado(context, a.perfilId),
                  ),
                  title: Text(a.nome),
                  subtitle: Text(
                    [
                      if (a.oab.isNotEmpty) 'OAB ${a.oab}',
                      if (a.monitoradoPorId == conta.id)
                        'monitorado por você'
                      else if (a.monitoradoPorNome.isNotEmpty)
                        'monitorado por ${a.monitoradoPorNome}',
                    ].join(' · '),
                  ),
                  trailing: conta.dono || meus.contains(a.perfilId)
                      ? IconButton(
                          tooltip: 'Tirar do escritório',
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => _tirarAdvogado(a),
                        )
                      : null,
                ),
              const SizedBox(height: 12),
              ...widget.rodape,
              if (!conta.dono)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: TextButton.icon(
                      key: const Key('escritorio-sair'),
                      onPressed: () => _sair(conta),
                      icon: const Icon(Icons.logout),
                      label: Text('Sair de ${esc.nome}'),
                    ),
                  ),
                ),
              if (conta.dono && !esc.individual)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: TextButton.icon(
                      key: const Key('escritorio-excluir'),
                      style: TextButton.styleFrom(
                        foregroundColor: tema.colorScheme.error,
                      ),
                      onPressed: () => _excluir(conta),
                      icon: const Icon(Icons.delete_outline),
                      label: Text('Excluir ${esc.nome}'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Convidar pessoas": o código do escritório, grande, para copiar ou
/// mandar. Quem administra pode trocar o código (o antigo deixa de valer).
Future<void> mostrarCodigoDoEscritorio(BuildContext context) async {
  final sessao = context.read<SessaoController>();
  var conta = sessao.conta!;
  if (conta.escritorio.codigo == null) {
    try {
      await sessao.recarregarConta();
      conta = sessao.conta!;
    } on ApiException catch (e) {
      if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
      return;
    }
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialogo) {
        final c = sessao.conta!;
        final codigo = c.escritorio.codigo ?? '';
        final legivel = codigo.length == 8
            ? '${codigo.substring(0, 4)}-${codigo.substring(4)}'
            : codigo;
        final texto = [
          '${c.nome} convidou você para o escritório "${c.escritorio.nome}" '
              'no Digníssimo Estagiário.',
          'Entre no app, abra Escritório > "Entrar com código" e digite: '
              '$legivel',
          if (sessao.servidor.startsWith('https://'))
            '${sessao.servidor}/#/convite/$codigo',
        ].join('\n\n');
        return AlertDialog(
          title: const Text('Convidar pessoas'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Quem tiver este código entra no escritório. Mande só para '
                'quem você quer aqui.',
              ),
              const SizedBox(height: 16),
              Center(
                child: SelectableText(
                  legivel,
                  key: const Key('convite-codigo'),
                  style: Theme.of(ctx).textTheme.headlineMedium
                      ?.copyWith(letterSpacing: 3, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    key: const Key('convite-copiar'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: codigo));
                      if (ctx.mounted) {
                        mostrarAviso(ctx, 'Copiei o código, chefe.');
                      }
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Copiar código'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('convite-enviar'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      compartilharTexto(
                        context,
                        texto,
                        assunto:
                            'Convite para o escritório ${c.escritorio.nome}',
                        titulo: 'Enviar convite',
                        avisoCopia: 'Copiei o convite, chefe.',
                      );
                    },
                    icon: const Icon(Icons.send_outlined),
                    label: const Text('Enviar'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            if (c.dono)
              TextButton(
                key: const Key('convite-novo-codigo'),
                onPressed: () async {
                  try {
                    sessao.definirConta(await sessao.contaRepo.novoCodigo());
                    setStateDialogo(() {});
                  } on ApiException catch (e) {
                    if (ctx.mounted) mostrarAviso(ctx, e.mensagem, erro: true);
                  }
                },
                child: const Text('Gerar novo código'),
              ),
            FilledButton.tonal(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Pronto'),
            ),
          ],
        );
      },
    ),
  );
}

/// "Adicionar meus advogados": marca quais dos advogados que a pessoa
/// monitora entram no escritório aberto. [aposEntrar] muda o texto (logo
/// depois de entrar com um código).
Future<void> escolherMeusAdvogados(
  BuildContext context, {
  bool aposEntrar = false,
}) async {
  final sessao = context.read<SessaoController>();
  final conta = sessao.conta;
  if (conta == null || conta.escritorio.individual) return;
  final jaNoEscritorio = {
    for (final a in conta.escritorio.advogados) a.perfilId,
  };
  final livres = [
    for (final p in sessao.perfisMonitorados)
      if (!jaNoEscritorio.contains(p.id)) p,
  ];
  if (aposEntrar && livres.isEmpty) return;
  final marcados = <int>{
    if (aposEntrar)
      for (final p in livres)
        if (p.id == conta.perfilId) p.id,
  };
  final escolha = await showDialog<Object>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialogo) => AlertDialog(
        title: Text(
          aposEntrar
              ? 'Quer pôr seus advogados em ${conta.escritorio.nome}?'
              : 'Adicionar meus advogados',
        ),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(
                livres.isEmpty
                    ? 'Todos os advogados que você monitora já estão neste '
                          'escritório.'
                    : 'Os colegas passam a ver as publicações e anotações '
                          'dos advogados marcados.',
              ),
              const SizedBox(height: 8),
              for (final Perfil p in livres)
                CheckboxListTile(
                  key: ValueKey('meu-advogado-${p.id}'),
                  contentPadding: EdgeInsets.zero,
                  value: marcados.contains(p.id),
                  onChanged: (v) => setStateDialogo(
                    () =>
                        v == true ? marcados.add(p.id) : marcados.remove(p.id),
                  ),
                  title: Text(p.nome),
                  subtitle: p.oab.isEmpty ? null : Text('OAB ${p.oab}'),
                ),
              TextButton.icon(
                key: const Key('meus-advogados-monitorar'),
                onPressed: () => Navigator.pop(ctx, 'novo'),
                icon: const Icon(Icons.person_add_alt_outlined),
                label: const Text('Monitorar advogado'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(aposEntrar ? 'Agora não' : 'Cancelar'),
          ),
          FilledButton(
            key: const Key('meus-advogados-ok'),
            onPressed: marcados.isEmpty
                ? null
                : () => Navigator.pop(ctx, marcados.toList()),
            child: const Text('Adicionar'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (escolha == 'novo') {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PerfilFormPage()));
    return;
  }
  if (escolha is! List<int>) return;
  try {
    sessao.definirConta(await sessao.contaRepo.adicionarAdvogados(escolha));
    await sessao.recarregarPerfis();
    if (context.mounted) {
      mostrarAviso(
        context,
        escolha.length == 1
            ? 'Advogado adicionado ao escritório.'
            : '${escolha.length} advogados adicionados ao escritório.',
      );
    }
  } on ApiException catch (e) {
    if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
  }
}

/// Caixa com um campo de texto (nome do escritório etc.).
Future<String?> pedirTexto(
  BuildContext context, {
  required String titulo,
  required String rotulo,
  String inicial = '',
  String? ajuda,
  String botao = 'Salvar',
}) {
  final ctl = TextEditingController(text: inicial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: TextField(
        key: const Key('escritorio-texto'),
        controller: ctl,
        autofocus: true,
        decoration: InputDecoration(
          labelText: rotulo,
          helperText: ajuda,
          helperMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('escritorio-texto-ok'),
          onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
          child: Text(botao),
        ),
      ],
    ),
  );
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Text(
      texto,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

/// Cor do estagiário do advogado, se ele é um dos perfis desta pessoa;
/// senão nulo (o avatar usa a cor principal do tema).
Color? _corDoAdvogado(BuildContext context, int perfilId) {
  for (final p in context.read<SessaoController>().perfis) {
    if (p.id == perfilId) return p.estagiario.cor;
  }
  return null;
}
