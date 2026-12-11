import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/recarregar_ao_mudar.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/publicacao_card.dart';
import '../../shared/widgets/salvar.dart';
import '../exportar/exportador_pdf.dart';
import '../publicacoes/publicacao_detalhe_page.dart';
import '../sessao/sessao_controller.dart';

/// Tela inicial: "Resumo de hoje".
class ResumoPage extends StatefulWidget {
  const ResumoPage({super.key});

  @override
  State<ResumoPage> createState() => _ResumoPageState();
}

class _ResumoPageState extends State<ResumoPage> with RecarregarAoMudarDados {
  Resumo? _resumo;
  Object? _erro;
  bool _carregando = true;
  bool _sincronizando = false;
  DateTime? _data; // null = hoje

  SessaoController get _sessao => context.read<SessaoController>();

  @override
  Future<void> recarregar() async {
    final sessao = _sessao;
    final perfilId = sessao.perfil.id;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final r = await sessao.repo.resumo(perfilId, data: _data);
      if (!mounted || sessao.perfilOuNulo?.id != perfilId) return;
      setState(() => _resumo = r);
    } catch (e) {
      if (mounted) setState(() => _erro = e);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _sincronizar() async {
    final sessao = _sessao;
    setState(() => _sincronizando = true);
    try {
      final s = await sessao.repo.sincronizar(sessao.perfil.id, dias: 7);
      if (mounted) mostrarAviso(context, s.descricao);
      await sessao.dadosAlterados();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _sincronizando = false);
    }
  }

  Future<void> _escolherDia() async {
    final hoje = soData(DateTime.now());
    final escolhido = await showDatePicker(
      context: context,
      initialDate: _resumo?.data ?? hoje,
      firstDate: hoje.subtract(const Duration(days: 365)),
      lastDate: hoje,
      helpText: 'Ver resumo de outro dia',
    );
    if (escolhido == null) return;
    _data = soData(escolhido) == hoje ? null : escolhido;
    recarregar();
  }

  Future<void> _marcarTodas() async {
    final sessao = _sessao;
    try {
      final n = await sessao.repo
          .marcarTodasLidas(sessao.perfil.id, data: _resumo?.data);
      if (mounted) {
        mostrarAviso(context, plural(n, 'publicação marcada como lida', 'publicações marcadas como lidas'));
      }
      await sessao.dadosAlterados();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _enviarEmail() async {
    final sessao = _sessao;
    try {
      await sessao.repo.enviarResumo(sessao.perfil.id, data: _resumo?.data);
      if (mounted) {
        mostrarAviso(context, 'Resumo enviado para ${sessao.perfil.email}.');
      }
      recarregar();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  void _baixarPdf() {
    final r = _resumo;
    if (r == null) return;
    final perfil = _sessao.perfil;
    ExportadorPdf.de(context).lista(
      context,
      titulo: 'Resumo de ${dataCurta(r.data)}',
      subtitulo: [perfil.nome, if (perfil.oab.isNotEmpty) 'OAB ${perfil.oab}'].join(' · '),
      publicacoes: r.publicacoes,
    );
  }

  void _publicacaoAlterada(Publicacao p) {
    final r = _resumo;
    if (r == null) return;
    final pubs = [for (final x in r.publicacoes) x.id == p.id ? p : x];
    setState(() => _resumo = Resumo(
          perfilId: r.perfilId,
          data: r.data,
          total: r.total,
          novas: pubs.where((x) => !x.lida).length,
          geradoEm: r.geradoEm,
          enviadoEmailEm: r.enviadoEmailEm,
          publicacoes: pubs,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final perfil = sessao.perfil;
    final offline = sessao.offline;
    final r = _resumo;
    return Scaffold(
      appBar: AppBar(
        title: Text(_data == null ? 'Resumo de hoje' : 'Resumo do dia'),
        actions: [
          IconButton(
            tooltip: 'Ver outro dia',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: _escolherDia,
          ),
          IconButton(
            tooltip: offline
                ? 'Sem internet: Atualizar volta quando a conexão voltar'
                : 'Atualizar (buscar novas no PJe)',
            onPressed: _sincronizando || offline ? null : _sincronizar,
            icon: _sincronizando
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (v) => switch (v) {
              'lidas' => _marcarTodas(),
              'pdf' => _baixarPdf(),
              _ => _enviarEmail(),
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pdf',
                enabled: r != null,
                child: const Text('Baixar PDF do resumo'),
              ),
              PopupMenuItem(
                value: 'lidas',
                enabled: (r?.novas ?? 0) > 0,
                child: const Text('Marcar todas do dia como lidas'),
              ),
              PopupMenuItem(
                value: 'email',
                enabled: perfil.email.isNotEmpty && r != null && !offline,
                child: Text(perfil.email.isEmpty
                    ? 'Enviar por e-mail (cadastre um e-mail no perfil)'
                    : 'Enviar resumo por e-mail'),
              ),
            ],
          ),
        ],
      ),
      body: _corpo(r),
    );
  }

  Widget _corpo(Resumo? r) {
    if (_carregando && r == null) {
      return const Carregando(mensagem: 'Carregando o resumo...');
    }
    if (_erro != null && r == null) {
      return EstadoErro(erro: _erro!, aoTentarDeNovo: recarregar);
    }
    if (r == null) return const SizedBox.shrink();
    return RefreshIndicator(
      onRefresh: recarregar,
      child: LarguraLimitada(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _Cabecalho(
              resumo: r,
              outroDia: _data != null,
              aoVoltarParaHoje: () {
                _data = null;
                recarregar();
              },
            ),
            if (_carregando) const LinearProgressIndicator(),
            if (r.publicacoes.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: EstadoVazio(
                  icone: Icons.inbox_outlined,
                  titulo: _data == null
                      ? 'Nenhuma publicação hoje'
                      : 'Nenhuma publicação neste dia',
                  texto: 'Quando sair algo com seu nome ou OAB no PJe, aparece '
                      'aqui. O resumo é montado todo dia às 07:00.',
                  acao: _data == null && !context.watch<SessaoController>().offline
                      ? FilledButton.icon(
                          onPressed: _sincronizando ? null : _sincronizar,
                          icon: const Icon(Icons.sync),
                          label: const Text('Buscar agora no PJe'),
                        )
                      : null,
                ),
              )
            else
              for (final p in r.publicacoes)
                PublicacaoCard(
                  key: ValueKey('resumo-${p.id}'),
                  publicacao: p,
                  aoTocar: () =>
                      abrirDetalhe(context, p, aoAlterar: _publicacaoAlterada),
                  acao: BotaoSalvar(publicacao: p, aoMudar: _publicacaoAlterada),
                ),
          ],
        ),
      ),
    );
  }
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho(
      {required this.resumo,
      required this.outroDia,
      required this.aoVoltarParaHoje});

  final Resumo resumo;
  final bool outroDia;
  final VoidCallback aoVoltarParaHoje;

  String _saudacao() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Bom dia';
    if (h < 18) return 'Boa tarde';
    return 'Boa noite';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final perfil = context.watch<SessaoController>().perfil;
    final enviado = resumo.enviadoEmailEm;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${_saudacao()}, ${perfil.primeiroNome}!',
            style: tema.textTheme.headlineSmall),
        const SizedBox(height: 2),
        Text(dataLonga(resumo.data),
            style: tema.textTheme.bodyMedium
                ?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: _Numero(
                  valor: resumo.total,
                  rotulo: resumo.total == 1 ? 'publicação' : 'publicações',
                  icone: Icons.article_outlined)),
          const SizedBox(width: 12),
          Expanded(
              child: _Numero(
                  valor: resumo.novas,
                  rotulo: resumo.novas == 1 ? 'nova' : 'novas',
                  icone: Icons.mark_email_unread_outlined,
                  destaque: resumo.novas > 0)),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (resumo.geradoEm != null)
            Text('Resumo das ${hora(resumo.geradoEm!)}',
                style: tema.textTheme.bodySmall),
          if (enviado != null)
            Text('· Enviado por e-mail às ${hora(enviado)}',
                style: tema.textTheme.bodySmall),
          if (outroDia)
            ActionChip(
              avatar: const Icon(Icons.today, size: 18),
              label: const Text('Voltar para hoje'),
              onPressed: aoVoltarParaHoje,
            ),
        ]),
      ]),
    );
  }
}

class _Numero extends StatelessWidget {
  const _Numero(
      {required this.valor,
      required this.rotulo,
      required this.icone,
      this.destaque = false});
  final int valor;
  final String rotulo;
  final IconData icone;
  final bool destaque;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Semantics(
      label: '$valor $rotulo',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: destaque ? cores.primaryContainer : cores.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Icon(icone, color: destaque ? cores.onPrimaryContainer : cores.onSurfaceVariant),
          const SizedBox(width: 10),
          Text('$valor',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: destaque ? cores.onPrimaryContainer : null,
                  fontWeight: FontWeight.w700)),
          const SizedBox(width: 6),
          Flexible(
              child: Text(rotulo,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: destaque ? cores.onPrimaryContainer : null))),
        ]),
      ),
    );
  }
}
