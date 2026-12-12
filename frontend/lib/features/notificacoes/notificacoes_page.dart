import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/conta.dart';
import '../../shared/widgets/estados.dart';
import '../publicacoes/publicacao_detalhe_page.dart';
import '../sessao/sessao_controller.dart';

/// Aba "Notificações": quando um colega do escritório menciona você com @
/// numa anotação, o aviso aparece aqui. Tocar abre a publicação já no
/// comentário.
class NotificacoesPage extends StatefulWidget {
  const NotificacoesPage({super.key, this.embutida = false});

  /// Dentro da aba Escritório (sem barra própria).
  final bool embutida;

  @override
  State<NotificacoesPage> createState() => _NotificacoesPageState();
}

class _NotificacoesPageState extends State<NotificacoesPage> {
  List<Notificacao> _itens = const [];
  bool _carregando = true;
  Object? _erro;
  int _versaoVista = -1;

  SessaoController get _sessao => context.read<SessaoController>();

  Future<void> _carregar() async {
    if (!_sessao.logado) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final pag = await _sessao.contaRepo.listarNotificacoes();
      if (!mounted) return;
      _sessao.definirNotificacoesNaoLidas(pag.naoLidas);
      setState(() => _itens = pag.itens);
    } on ApiException catch (e) {
      if (mounted) setState(() => _erro = e);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _abrir(Notificacao n) async {
    final sessao = _sessao;
    if (!n.lida) {
      setState(
        () => _itens = [
          for (final x in _itens) x.id == n.id ? x.copyWith(lida: true) : x,
        ],
      );
      sessao.definirNotificacoesNaoLidas(
        _itens.where((x) => !x.lida).length,
      );
      try {
        await sessao.contaRepo.marcarNotificacaoLida(n.id);
      } on ApiException {
        // marca de novo na próxima vez
      }
    }
    try {
      final p = await sessao.repo.obterPublicacao(
        sessao.perfil.id,
        n.publicacaoId,
      );
      if (mounted) {
        await abrirDetalhe(context, p, anotacao: n.anotacaoId);
      }
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _marcarTodas() async {
    try {
      await _sessao.contaRepo.marcarTodasNotificacoesLidas();
      if (!mounted) return;
      setState(
        () => _itens = [for (final x in _itens) x.copyWith(lida: true)],
      );
      _sessao.definirNotificacoesNaoLidas(0);
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Chegou notificação nova (conferida ao trocar de aba): recarrega.
    final v = context.select<SessaoController, int>(
      (s) => s.versaoNotificacoes,
    );
    if (v != _versaoVista) {
      _versaoVista = v;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _carregar();
      });
    }
    final temNaoLidas = _itens.any((n) => !n.lida);
    if (widget.embutida) {
      return LarguraLimitada(
        child: Column(
          children: [
            if (temNaoLidas)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('notificacoes-todas-lidas'),
                  onPressed: _marcarTodas,
                  child: const Text('Marcar todas como lidas'),
                ),
              ),
            Expanded(child: _corpo()),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificações'),
        actions: [
          if (temNaoLidas)
            TextButton(
              key: const Key('notificacoes-todas-lidas'),
              onPressed: _marcarTodas,
              child: const Text('Marcar todas como lidas'),
            ),
        ],
      ),
      body: LarguraLimitada(child: _corpo()),
    );
  }

  Widget _corpo() {
    if (_carregando && _itens.isEmpty) {
      return const Carregando(mensagem: 'Carregando notificações...');
    }
    if (_erro != null && _itens.isEmpty) {
      return EstadoErro(erro: _erro!, aoTentarDeNovo: _carregar);
    }
    if (_itens.isEmpty) {
      return RefreshIndicator(
        onRefresh: _carregar,
        child: ListView(
          children: const [
            SizedBox(height: 48),
            EstadoVazio(
              icone: Icons.notifications_none,
              titulo: 'Nenhuma notificação, chefe',
              texto:
                  'Quando um colega do escritório mencionar você com @ numa '
                  'anotação, o aviso aparece aqui.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView.separated(
        key: const Key('notificacoes-lista'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _itens.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) => _ItemNotificacao(
          notificacao: _itens[i],
          aoTocar: () => _abrir(_itens[i]),
        ),
      ),
    );
  }
}

class _ItemNotificacao extends StatelessWidget {
  const _ItemNotificacao({required this.notificacao, required this.aoTocar});

  final Notificacao notificacao;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final n = notificacao;
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final quem = n.autorNome.isEmpty ? 'Um colega' : n.autorNome;
    final inicial = quem.trim().isEmpty ? '?' : quem.trim()[0].toUpperCase();
    return ListTile(
      key: ValueKey('notificacao-${n.id}'),
      onTap: aoTocar,
      leading: Badge(
        isLabelVisible: !n.lida,
        smallSize: 10,
        backgroundColor: cores.primary,
        child: CircleAvatar(child: Text(inicial)),
      ),
      title: Text(
        '$quem mencionou você',
        style: tema.textTheme.titleSmall?.copyWith(
          fontWeight: n.lida ? FontWeight.w500 : FontWeight.w800,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (n.titulo.isNotEmpty)
            Text(n.titulo, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (n.texto.isNotEmpty)
            Text(
              '"${n.texto}"',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.bodyMedium,
            ),
          if (n.criadaEm != null)
            Text(
              dataHora(n.criadaEm!),
              style: tema.textTheme.bodySmall?.copyWith(
                color: cores.onSurfaceVariant,
              ),
            ),
        ],
      ),
      isThreeLine: true,
    );
  }
}
