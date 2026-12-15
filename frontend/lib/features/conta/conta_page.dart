import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/link_app.dart';
import '../../data/models/conta.dart';
import '../../shared/widgets/estados.dart';
import '../sessao/sessao_controller.dart';
import '../escritorio/escritorio_page.dart';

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

/// Minha conta: nome, OAB e "Sair". O escritório fica na aba Escritório.
class ContaPage extends StatefulWidget {
  const ContaPage({super.key});

  @override
  State<ContaPage> createState() => _ContaPageState();
}

class _ContaPageState extends State<ContaPage> {
  late final SessaoController _sessao = context.read<SessaoController>();
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      await _sessao.recarregarConta();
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
            await _fazer(
              () async => _sessao.definirConta(
                await _sessao.contaRepo.atualizar(nome: nome),
              ),
            );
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
            onChanged: (v) => _fazer(
              () async => _sessao.definirConta(
                await _sessao.contaRepo.atualizar(
                  perfilId: v,
                  mudarPerfil: true,
                ),
              ),
            ),
          ),
        ),
      const Divider(),
    ];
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

/// Convites que a pessoa recebeu e "Tenho um código de convite".
/// Aparece na Minha conta e no primeiro acesso.
class ConvitesRecebidos extends StatefulWidget {
  const ConvitesRecebidos({super.key, this.botaoEntrar = false});

  /// Na aba Escritório: botão "Entrar em escritório" no lugar do link
  /// "Tenho um código de convite".
  final bool botaoEntrar;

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
        mostrarAviso(
          context,
          'Você entrou no escritório ${conta.escritorio.nome}.',
        );
        final nav = Navigator.of(context);
        nav.popUntil((r) => r.isFirst);
        // os advogados continuam seus: pergunta quais entram no escritório
        if (sessao.etapa == EtapaSessao.pronto) {
          await escolherMeusAdvogados(nav.context, aposEntrar: true);
        }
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
        title: const Text('Entrar com código'),
        content: TextField(
          key: const Key('convite-digitar'),
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Código do escritório',
            helperText: 'Peça o código a alguém do escritório.',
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
        if (widget.botaoEntrar)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: OutlinedButton.icon(
              key: const Key('escritorio-entrar'),
              onPressed: _ocupado ? null : () => _digitarCodigo(),
              icon: const Icon(Icons.login),
              label: const Text('Entrar com código'),
            ),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextButton.icon(
                key: const Key('convite-tenho-codigo'),
                onPressed: _ocupado ? null : () => _digitarCodigo(),
                icon: const Icon(Icons.vpn_key_outlined),
                label: const Text('Tenho um código de escritório'),
              ),
            ),
          ),
      ],
    );
  }
}
