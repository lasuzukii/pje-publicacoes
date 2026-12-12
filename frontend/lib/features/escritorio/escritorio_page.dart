import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../data/models/conta.dart';
import '../../data/models/perfil.dart';
import '../../shared/widgets/estados.dart';
import '../conta/conta_page.dart';
import '../notificacoes/notificacoes_page.dart';
import '../publicacoes/encaminhar.dart';
import '../sessao/sessao_controller.dart';

/// Aba "Escritório" (com login): "Advogados" e "Notificações" (menções com @).
///
/// Em "Advogados" ficam só os escritórios: criar, entrar (a pessoa pode estar
/// em mais de um) e, no escritório escolhido, a lista de advogados e o
/// convidar. Monitorar mais advogados e trocar de conta ficam no Perfil.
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

class _Advogados extends StatefulWidget {
  const _Advogados();

  @override
  State<_Advogados> createState() => _AdvogadosState();
}

class _AdvogadosState extends State<_Advogados> {
  late final SessaoController _sessao = context.read<SessaoController>();
  List<Convite> _pendentes = const [];
  bool _ocupado = false;

  /// Com mais de um escritório: mostra os cartões até a pessoa escolher.
  bool _escolhendo = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      await _sessao.recarregarConta();
      await _carregarPendentes();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _carregarPendentes() async {
    final conta = _sessao.conta;
    final lista = conta != null && conta.dono && !conta.escritorio.individual
        ? await _sessao.contaRepo.listarConvites()
        : const <Convite>[];
    if (mounted) setState(() => _pendentes = lista);
  }

  /// Roda uma ação mostrando o erro, se houver.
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

  Future<String?> _pedirTexto({
    required String titulo,
    required String rotulo,
    String inicial = '',
    String? ajuda,
    TextInputType? teclado,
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
          keyboardType: teclado,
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

  Future<void> _criarEscritorio() async {
    final nome = await _pedirTexto(
      titulo: 'Criar escritório',
      rotulo: 'Nome do escritório',
      ajuda: 'Depois convide os advogados pelo e-mail de cada um.',
      botao: 'Criar',
    );
    if (nome == null || nome.length < 2) return;
    await _fazer(() async {
      await _sessao.criarEscritorio(nome);
      setState(() => _escolhendo = false);
      await _carregarPendentes();
    }, ok: 'Escritório criado. Agora convide os advogados.');
  }

  Future<void> _escolher(EscritorioDaConta e) => _fazer(() async {
    await _sessao.abrirEscritorio(e.id);
    setState(() => _escolhendo = false);
    await _carregarPendentes();
  });

  Future<void> _renomear(Escritorio esc) async {
    final nome = await _pedirTexto(
      titulo: 'Nome do escritório',
      rotulo: 'Nome',
      inicial: esc.nome,
    );
    if (nome == null || nome.length < 2) return;
    await _fazer(
      () async => _sessao.definirConta(
        await _sessao.contaRepo.atualizarEscritorio(nome: nome),
      ),
    );
  }

  Future<void> _convidar() async {
    final email = await _pedirTexto(
      titulo: 'Convidar advogado',
      rotulo: 'E-mail da pessoa',
      teclado: TextInputType.emailAddress,
      ajuda:
          'A pessoa entra no app com este e-mail, cadastra a OAB dela e '
          'passa a ver as publicações e anotações do escritório.',
      botao: 'Convidar',
    );
    if (email == null || email.isEmpty) return;
    await _fazer(() async {
      final c = await _sessao.contaRepo.convidar(email);
      await _carregar();
      if (mounted) await _mostrarCodigo(c);
    });
  }

  /// Texto do convite para mandar por WhatsApp, e-mail ou copiar.
  String _textoConvite(Convite c) {
    final conta = _sessao.conta!;
    final servidor = _sessao.servidor;
    return [
      '${conta.nome} convidou você para o escritório '
          '"${conta.escritorio.nome}" no Digníssimo Estagiário.',
      'Entre no app com o e-mail ${c.email} e use o código ${c.codigo} '
          '(Escritório > Entrar em escritório).',
      if (servidor.startsWith('https://')) '$servidor/#/convite/${c.codigo}',
    ].join('\n\n');
  }

  Future<void> _enviarConvite(Convite c) => compartilharTexto(
    context,
    _textoConvite(c),
    assunto: 'Convite para o escritório ${_sessao.conta?.escritorio.nome}',
    titulo: 'Enviar convite',
    avisoCopia: 'Copiei o convite, chefe.',
  );

  Future<void> _mostrarCodigo(Convite c) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Convite criado'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            c.emailEnviado
                ? 'Mandei o convite para ${c.email}. Se não chegar, passe '
                      'este código:'
                : 'Passe este código para ${c.email}. Ela entra no app com '
                      'esse e-mail e toca em "Entrar em escritório":',
          ),
          const SizedBox(height: 12),
          SelectableText(
            c.codigo,
            key: const Key('convite-codigo'),
            style: Theme.of(
              ctx,
            ).textTheme.headlineSmall?.copyWith(letterSpacing: 3),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: c.codigo)),
          child: const Text('Copiar código'),
        ),
        TextButton(
          key: const Key('convite-enviar'),
          onPressed: () {
            Navigator.pop(ctx);
            _enviarConvite(c);
          },
          child: const Text('Enviar convite'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Pronto'),
        ),
      ],
    ),
  );

  Future<void> _sairDoEscritorio(Conta conta) => _fazer(() async {
    await _sessao.contaRepo.removerMembro(conta.id);
    await _sessao.contaMudouDeEscritorio(await _sessao.contaRepo.obter());
    setState(() => _escolhendo = true);
    await _carregarPendentes();
  });

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final conta = sessao.conta;
    if (conta == null) return const Carregando();
    final escritorios = conta.escritoriosDeVerdade;
    final varios = escritorios.length > 1;
    final mostrarCartoes = varios && _escolhendo;
    final aberto = !conta.escritorio.individual;

    final filhos = <Widget>[
      if (escritorios.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'Você ainda não está em nenhum escritório. Crie um e convide os '
            'advogados, ou entre no escritório que convidou você.',
          ),
        )
      else if (mostrarCartoes) ...[
        const _Titulo('Seus escritórios'),
        for (final e in escritorios)
          Card(
            key: ValueKey('escritorio-cartao-${e.id}'),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(Icons.apartment_outlined),
              title: Text(e.nome),
              subtitle: Text(e.dono ? 'Você administra' : 'Você é membro'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _ocupado ? null : () => _escolher(e),
            ),
          ),
      ] else if (aberto)
        ..._lista(sessao, conta, varios),
      const SizedBox(height: 12),
      if (!mostrarCartoes || escritorios.isEmpty) ...[
        if (aberto && conta.dono)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: FilledButton.icon(
              key: const Key('conta-convidar'),
              onPressed: _convidar,
              icon: const Icon(Icons.person_add_alt_outlined),
              label: const Text('Convidar advogados'),
            ),
          ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: OutlinedButton.icon(
          key: const Key('conta-criar-escritorio'),
          onPressed: _criarEscritorio,
          icon: const Icon(Icons.add_business_outlined),
          label: const Text('Criar escritório'),
        ),
      ),
      const ConvitesRecebidos(botaoEntrar: true),
      if (aberto && !conta.dono && !mostrarCartoes)
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton.icon(
              key: const Key('escritorio-sair'),
              onPressed: () => _sairDoEscritorio(conta),
              icon: const Icon(Icons.logout),
              label: Text('Sair de ${conta.escritorio.nome}'),
            ),
          ),
        ),
    ];

    return LarguraLimitada(
      largura: 640,
      child: AbsorbPointer(
        absorbing: _ocupado,
        child: RefreshIndicator(
          onRefresh: _carregar,
          child: ListView(
            key: const Key('escritorio-lista'),
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: filhos,
          ),
        ),
      ),
    );
  }

  /// O escritório aberto: nome, advogados e convites pendentes.
  List<Widget> _lista(SessaoController sessao, Conta conta, bool varios) {
    final esc = conta.escritorio;
    final tema = Theme.of(context);
    final donos = {
      for (final m in esc.membros)
        if (m.perfilId != null) m.perfilId!: m,
    };
    final perfisPorId = {for (final p in sessao.perfis) p.id: p};
    // Perfis acompanhados no escritório que não são de ninguém.
    final semDono = [
      for (final p in sessao.perfis)
        if (!donos.containsKey(p.id)) p,
    ];

    String oab(Perfil? p) => p == null || p.oab.isEmpty ? '' : 'OAB ${p.oab}';

    return [
      if (varios)
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton.icon(
              key: const Key('escritorio-voltar'),
              onPressed: () => setState(() => _escolhendo = true),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Seus escritórios'),
            ),
          ),
        ),
      ListTile(
        key: const Key('escritorio-nome'),
        leading: const Icon(Icons.apartment_outlined),
        title: Text(esc.nome, style: tema.textTheme.titleMedium),
        subtitle: Text(
          '${esc.membros.length} '
          '${esc.membros.length == 1 ? 'advogado' : 'advogados'}',
        ),
        trailing: conta.dono
            ? IconButton(
                tooltip: 'Mudar o nome',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _renomear(esc),
              )
            : null,
      ),
      const _Titulo('Advogados'),
      for (final m in esc.membros)
        ListTile(
          key: ValueKey('escritorio-membro-${m.id}'),
          leading: AvatarConta(membro: m),
          title: Text(m.id == conta.id ? '${m.nome} (você)' : m.nome),
          subtitle: Text(
            [
              m.email,
              oab(perfisPorId[m.perfilId]),
              if (m.dono) 'administra',
            ].where((t) => t.isNotEmpty).join(' · '),
          ),
          trailing: conta.dono && !m.dono
              ? IconButton(
                  tooltip: 'Tirar do escritório',
                  icon: const Icon(Icons.person_remove_outlined),
                  onPressed: () => _fazer(() async {
                    await _sessao.contaRepo.removerMembro(m.id);
                    await _carregar();
                  }, ok: '${m.nome} saiu do escritório.'),
                )
              : null,
        ),
      for (final p in semDono)
        ListTile(
          key: ValueKey('escritorio-advogado-${p.id}'),
          leading: CircleAvatar(
            child: Text(p.nome.isEmpty ? '?' : p.nome[0].toUpperCase()),
          ),
          title: Text(p.nome),
          subtitle: Text(
            [
              oab(p),
              'Monitorado no escritório',
            ].where((t) => t.isNotEmpty).join(' · '),
          ),
        ),
      for (final c in _pendentes)
        ListTile(
          leading: const Icon(Icons.schedule_send_outlined),
          title: Text(c.email),
          subtitle: Text('Convite pendente · código ${c.codigo}'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Enviar convite de novo',
                icon: const Icon(Icons.send_outlined),
                onPressed: () => _enviarConvite(c),
              ),
              IconButton(
                tooltip: 'Cancelar convite',
                icon: const Icon(Icons.close),
                onPressed: () => _fazer(() async {
                  await _sessao.contaRepo.cancelarConvite(c.id);
                  await _carregar();
                }),
              ),
            ],
          ),
        ),
    ];
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Text(
      texto,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}
