import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../shared/widgets/escolha_estagiario.dart';
import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../core/voz.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/painel_detalhe.dart';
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
        title: Text(_data == null ? 'Hoje' : 'Resumo do dia'),
        actions: [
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
      return const Carregando(mensagem: 'Um instante, chefe. Separando o resumo...');
    }
    if (_erro != null && r == null) {
      return EstadoErro(erro: _erro!, aoTentarDeNovo: recarregar);
    }
    if (r == null) return const SizedBox.shrink();
    final offline = context.watch<SessaoController>().offline;
    final lista = RefreshIndicator(
      onRefresh: recarregar,
      child: LarguraLimitada(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _Cabecalho(
              resumo: r,
              outroDia: _data != null,
              sincronizando: _sincronizando,
              offline: offline,
              aoEscolherDia: _escolherDia,
              aoBuscarNovas: _sincronizar,
              aoVoltarParaHoje: () {
                _data = null;
                recarregar();
              },
            ),
            if (_carregando) const LinearProgressIndicator(),
            if (r.publicacoes.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: EstadoVazio(
                  icone: Icons.inbox_outlined,
                  titulo: _data == null
                      ? 'Nada novo no Diário hoje'
                      : 'Nada saiu no Diário neste dia',
                  texto: 'Quando sair algo com seu nome ou OAB, eu separo aqui. '
                      'O resumo fica pronto toda manhã.',
                ),
              )
            else
              for (final p in r.publicacoes)
                PublicacaoCard(
                  key: ValueKey('resumo-${p.id}'),
                  publicacao: p,
                  selecionado: estaAberta(context, p),
                  aoTocar: () =>
                      abrirDetalhe(context, p, aoAlterar: _publicacaoAlterada),
                  acao: BotaoSalvar(publicacao: p, aoMudar: _publicacaoAlterada),
                ),
          ],
        ),
      ),
    );
    return ListaComDetalhe(lista: lista);
  }
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho({
    required this.resumo,
    required this.outroDia,
    required this.sincronizando,
    required this.offline,
    required this.aoEscolherDia,
    required this.aoBuscarNovas,
    required this.aoVoltarParaHoje,
  });

  final Resumo resumo;
  final bool outroDia;
  final bool sincronizando;
  final bool offline;
  final VoidCallback aoEscolherDia;
  final VoidCallback aoBuscarNovas;
  final VoidCallback aoVoltarParaHoje;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final estagiario = context.watch<SessaoController>().estagiario;
    final enviado = resumo.enviadoEmailEm;
    final comDestaque = resumo.publicacoes
        .where((p) => encontrarDestaque(p.texto) != null)
        .length;
    final cinza = tema.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const FotoEstagiarioEditavel(tamanho: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(Voz.saudacao(context.watch<SessaoController>().perfil.primeiroNome), style: tema.textTheme.headlineSmall),
              Text(
                  '${estagiario.nome}, ${estagiario.seuEstagiario} · '
                  '${dataLonga(resumo.data)}',
                  style: tema.textTheme.bodySmall?.copyWith(color: cinza)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Text(
          Voz.resumo(
            total: resumo.total,
            novas: resumo.novas,
            comDestaque: comDestaque,
            outroDia: outroDia,
          ),
          key: const Key('resumo-frase'),
          style: tema.textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            key: const Key('resumo-dia'),
            onPressed: aoEscolherDia,
            icon: const Icon(Icons.calendar_month_outlined, size: 18),
            label: Text(outroDia
                ? dataCurta(resumo.data)
                : 'Hoje, ${DateFormat("d 'de' MMM", localeApp).format(resumo.data)}'),
          ),
          Tooltip(
            message: offline
                ? 'Sem internet, chefe. Busco quando a conexão voltar.'
                : 'Leio o Diário de novo agora',
            child: OutlinedButton.icon(
              key: const Key('resumo-buscar-novas'),
              onPressed: sincronizando || offline ? null : aoBuscarNovas,
              icon: sincronizando
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.sync, size: 18),
              label: const Text('Buscar novas'),
            ),
          ),
          if (outroDia)
            TextButton.icon(
              onPressed: aoVoltarParaHoje,
              icon: const Icon(Icons.today, size: 18),
              label: const Text('Voltar para hoje'),
            ),
        ]),
        if (resumo.geradoEm != null || enviado != null) ...[
          const SizedBox(height: 8),
          Text(
            [
              if (resumo.geradoEm != null) 'Resumo das ${hora(resumo.geradoEm!)}',
              if (enviado != null) 'enviado por e-mail às ${hora(enviado)}',
            ].join(' · '),
            style: tema.textTheme.bodySmall?.copyWith(color: cinza),
          ),
        ],
      ]),
    );
  }
}
