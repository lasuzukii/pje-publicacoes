import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/link_app.dart';
import '../../data/models/conta.dart';
import '../../shared/widgets/estados.dart';
import '../publicacoes/encaminhar.dart';
import '../sessao/sessao_controller.dart';

/// Foto da pessoa (Google) ou a inicial do nome.
class AvatarConta extends StatelessWidget {
  const AvatarConta({super.key, required this.membro, this.raio = 20});
  final Membro membro;
  final double raio;

  @override
  Widget build(BuildContext context) {
    final foto = membro.fotoUrl;
    final inicial = membro.nome.trim().isEmpty
        ? '?'
        : membro.nome.trim()[0].toUpperCase();
    return CircleAvatar(
      radius: raio,
      foregroundImage: foto == null || foto.isEmpty ? null : NetworkImage(foto),
      onForegroundImageError: foto == null || foto.isEmpty ? null : (_, _) {},
      child: Text(inicial),
    );
  }
}

/// Minha conta: dados, OAB, escritório, convites e "Sair".
class ContaPage extends StatefulWidget {
  const ContaPage({super.key, this.soEscritorio = false});

  /// Só a parte do escritório (equipe, convites), sem tela própria: usada na
  /// aba Escritório.
  final bool soEscritorio;

  @override
  State<ContaPage> createState() => _ContaPageState();
}

class _ContaPageState extends State<ContaPage> {
  late final SessaoController _sessao = context.read<SessaoController>();
  List<Convite> _pendentes = const [];
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      await _sessao.recarregarConta();
      final conta = _sessao.conta;
      if (conta != null && conta.dono) {
        final lista = await _sessao.contaRepo.listarConvites();
        if (mounted) setState(() => _pendentes = lista);
      }
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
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
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: Text(botao),
          ),
        ],
      ),
    );
  }

  Future<void> _convidar() async {
    final email = await _pedirTexto(
      titulo: 'Convidar advogado',
      rotulo: 'E-mail da pessoa',
      teclado: TextInputType.emailAddress,
      ajuda: 'A pessoa entra no app com este e-mail, cadastra a OAB dela e '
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

  /// "Criar escritório": dá nome ao escritório; depois é só convidar.
  Future<void> _criarEscritorio() async {
    final conta = _sessao.conta;
    if (conta == null) return;
    final nome = await _pedirTexto(
      titulo: 'Criar escritório',
      rotulo: 'Nome do escritório',
      inicial: conta.escritorio.nome,
      ajuda: 'Depois convide os advogados pelo e-mail de cada um.',
      botao: 'Criar',
    );
    if (nome == null || nome.length < 2) return;
    await _fazer(() async {
      _sessao.definirConta(
        await _sessao.contaRepo.atualizarEscritorio(
          nome: nome,
          tipo: 'escritorio',
        ),
      );
    }, ok: 'Escritório criado. Agora convide os advogados.');
  }

  /// Texto do convite para mandar por WhatsApp, e-mail ou copiar.
  String _textoConvite(Convite c) {
    final conta = _sessao.conta!;
    final servidor = _sessao.servidor;
    return [
      '${conta.nome} convidou você para o escritório '
          '"${conta.escritorio.nome}" no Digníssimo Estagiário.',
      'Entre no app com o e-mail ${c.email} e use o código ${c.codigo} '
          '(Perfil > Minha conta > Tenho um código de convite).',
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
                      'esse e-mail e toca em "Tenho um código de convite":',
          ),
          const SizedBox(height: 12),
          SelectableText(
            c.codigo,
            key: const Key('convite-codigo'),
            style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
              letterSpacing: 3,
            ),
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

  Future<void> _sairDaConta() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair da conta?'),
        content: const Text(
          'Seus dados continuam guardados no servidor. É só entrar de novo '
          'para ver tudo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await _sessao.sair();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final sessao = context.watch<SessaoController>();
    final conta = sessao.conta;
    if (conta == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Minha conta')),
        body: const Carregando(),
      );
    }
    final esc = conta.escritorio;
    final perfisValidos = {for (final p in sessao.perfis) p.id};
    final pessoais = <Widget>[
              ListTile(
                leading: AvatarConta(membro: conta.eu, raio: 24),
                title: Text(conta.nome, style: tema.textTheme.titleMedium),
                subtitle: Text(conta.eu.email),
                trailing: IconButton(
                  tooltip: 'Mudar meu nome',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () async {
                    final nome = await _pedirTexto(
                      titulo: 'Seu nome',
                      rotulo: 'Nome',
                      inicial: conta.nome,
                      ajuda: 'Aparece nas anotações que você fizer.',
                    );
                    if (nome == null || nome.length < 2) return;
                    await _fazer(() async => _sessao.definirConta(
                      await _sessao.contaRepo.atualizar(nome: nome),
                    ));
                  },
                ),
              ),
              if (sessao.perfis.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: DropdownButtonFormField<int?>(
                    key: const Key('conta-minha-oab'),
                    initialValue: perfisValidos.contains(conta.perfilId)
                        ? conta.perfilId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Minha OAB',
                      helperText: 'O resumo do dia abre nas publicações dela.',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('Nenhuma')),
                      for (final p in sessao.perfis)
                        DropdownMenuItem(value: p.id, child: Text(p.nome)),
                    ],
                    onChanged: (v) => _fazer(() async => _sessao.definirConta(
                      await _sessao.contaRepo.atualizar(
                        perfilId: v,
                        mudarPerfil: true,
                      ),
                    )),
                  ),
                ),
              const Divider(),
    ];
    final escritorio = <Widget>[
              _Titulo(esc.individual ? 'Conta individual' : 'Escritório'),
              ListTile(
                leading: Icon(
                  esc.individual
                      ? Icons.person_outline
                      : Icons.apartment_outlined,
                ),
                title: Text(esc.nome),
                subtitle: Text(
                  esc.individual
                      ? 'Só você vê estas publicações. Crie um escritório '
                            'e convide outros advogados.'
                      : '${esc.membros.length} '
                            '${esc.membros.length == 1 ? 'advogado' : 'advogados'}. '
                            'Cada um fica no próprio perfil e vê as '
                            'publicações e anotações dos colegas na aba '
                            'Buscar.',
                ),
                trailing: conta.dono
                    ? IconButton(
                        tooltip: 'Mudar o nome',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () async {
                          final nome = await _pedirTexto(
                            titulo: 'Nome do escritório',
                            rotulo: 'Nome',
                            inicial: esc.nome,
                          );
                          if (nome == null || nome.length < 2) return;
                          await _fazer(() async => _sessao.definirConta(
                            await _sessao.contaRepo.atualizarEscritorio(
                              nome: nome,
                            ),
                          ));
                        },
                      )
                    : null,
              ),
              if (!esc.individual)
                for (final m in esc.membros)
                  ListTile(
                    leading: AvatarConta(membro: m),
                    title: Text(m.nome),
                    subtitle: Text(
                      [m.email, if (m.dono) 'administra'].join(' · '),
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
              if (conta.dono && esc.individual)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: FilledButton.icon(
                    key: const Key('conta-criar-escritorio'),
                    onPressed: _criarEscritorio,
                    icon: const Icon(Icons.apartment_outlined),
                    label: const Text('Criar escritório'),
                  ),
                ),
              if (conta.dono)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: OutlinedButton.icon(
                    key: const Key('conta-convidar'),
                    onPressed: _convidar,
                    icon: const Icon(Icons.person_add_alt_outlined),
                    label: const Text('Convidar advogado'),
                  ),
                ),
              const ConvitesRecebidos(),
              if (!conta.dono)
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Sair do escritório'),
                  subtitle: const Text(
                    'Você volta para uma conta individual, sem as '
                    'publicações do escritório.',
                  ),
                  onTap: () => _fazer(() async {
                    await _sessao.contaRepo.removerMembro(conta.id);
                    final nova = await _sessao.contaRepo.obter();
                    await _sessao.contaMudouDeEscritorio(nova);
                    if (mounted && !widget.soEscritorio) {
                      Navigator.of(this.context).pop();
                    }
                  }),
                ),
    ];
    if (widget.soEscritorio) {
      return AbsorbPointer(
        absorbing: _ocupado,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: escritorio,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Minha conta')),
      body: LarguraLimitada(
        largura: 640,
        child: AbsorbPointer(
          absorbing: _ocupado,
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              ...pessoais,
              ...escritorio,
              const Divider(),
              ListTile(
                key: const Key('conta-sair'),
                leading: Icon(Icons.logout, color: tema.colorScheme.error),
                title: Text(
                  'Sair da conta',
                  style: TextStyle(color: tema.colorScheme.error),
                ),
                onTap: _sairDaConta,
              ),
            ],
          ),
        ),
      ),
    );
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

/// Convites que a pessoa recebeu e "Tenho um código de convite".
/// Aparece na Minha conta e no primeiro acesso.
class ConvitesRecebidos extends StatefulWidget {
  const ConvitesRecebidos({super.key});

  @override
  State<ConvitesRecebidos> createState() => _ConvitesRecebidosState();
}

class _ConvitesRecebidosState extends State<ConvitesRecebidos> {
  bool _ocupado = false;

  /// Código do link do convite (versão web aberta pelo e-mail), uma vez só.
  static bool _linkUsado = false;

  @override
  void initState() {
    super.initState();
    final codigo = kIsWeb && !_linkUsado ? conviteNoEndereco(Uri.base) : null;
    if (codigo != null) {
      _linkUsado = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _digitarCodigo(codigo);
      });
    }
  }

  Future<void> _aceitar(String codigo) async {
    final sessao = context.read<SessaoController>();
    setState(() => _ocupado = true);
    try {
      final conta = await sessao.contaRepo.aceitarConvite(codigo);
      await sessao.contaMudouDeEscritorio(conta);
      if (mounted) {
        mostrarAviso(context, 'Você entrou no escritório ${conta.escritorio.nome}.');
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _digitarCodigo([String inicial = '']) async {
    final ctl = TextEditingController(text: inicial);
    final codigo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Código de convite'),
        content: TextField(
          key: const Key('convite-digitar'),
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Código',
            helperText: 'Vale para o e-mail com que você entrou.',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: const Text('Entrar no escritório'),
          ),
        ],
      ),
    );
    if (codigo != null && codigo.isNotEmpty) await _aceitar(codigo);
  }

  @override
  Widget build(BuildContext context) {
    final conta = context.watch<SessaoController>().conta;
    if (conta == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in conta.convitesRecebidos)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              leading: const Icon(Icons.mark_email_unread_outlined),
              title: Text('Convite do escritório ${c.escritorio}'),
              subtitle: const Text(
                'Você passa a ver as publicações e anotações de lá.',
              ),
              trailing: FilledButton(
                onPressed: _ocupado ? null : () => _aceitar(c.codigo),
                child: const Text('Entrar'),
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton.icon(
              key: const Key('convite-tenho-codigo'),
              onPressed: _ocupado ? null : () => _digitarCodigo(),
              icon: const Icon(Icons.vpn_key_outlined),
              label: const Text('Tenho um código de convite'),
            ),
          ),
        ),
      ],
    );
  }
}
