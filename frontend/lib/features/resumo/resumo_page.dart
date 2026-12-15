import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/ajudas.dart';
import '../../shared/widgets/ajuda.dart';
import '../../core/erros.dart';
import '../../shared/widgets/escolha_estagiario.dart';
import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../core/voz.dart';
import '../../data/models/perfil.dart';
import '../../data/models/publicacao.dart';
import '../../data/models/respostas.dart';
import '../../shared/painel_detalhe.dart';
import '../../shared/recarregar_ao_mudar.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/lista_com_busca.dart';
import '../../shared/widgets/fala_estagiario.dart';
import '../../shared/widgets/publicacao_card.dart';
import '../../shared/widgets/salvar.dart';
import '../exportar/acoes_selecao.dart';
import '../exportar/exportador_pdf.dart';
import '../../shared/selecao.dart';
import '../publicacoes/publicacao_detalhe_page.dart';
import '../sessao/sessao_controller.dart';
import '../../shared/widgets/seletor_advogado.dart';
import '../../shared/widgets/logo_app.dart';

/// Tela inicial: "Últimas 24h" (ou o resumo de outro dia).
class ResumoPage extends StatefulWidget {
  const ResumoPage({super.key});

  @override
  State<ResumoPage> createState() => _ResumoPageState();
}

class _ResumoPageState extends State<ResumoPage> with RecarregarAoMudarDados {
  Resumo? _resumo;
  Object? _erro;
  bool _carregando = true;
  final _selecao = SelecaoPublicacoes();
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
      final r = await sessao.repo.resumo(
        perfilId,
        data: _data,
        todosMeus: sessao.todosOsAdvogados,
      );
      if (!mounted || sessao.perfilOuNulo?.id != perfilId) return;
      setState(() => _resumo = r);
    } catch (e) {
      if (mounted) setState(() => _erro = e);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  StreamSubscription<Publicacao>? _alteracoes;

  @override
  void initState() {
    super.initState();
    // Mudou em outra aba (lida, salva, anotação): troca o cartão aqui também.
    _alteracoes = _sessao.alteracoes.listen((p) {
      if (mounted && (_resumo?.publicacoes.any((x) => x.id == p.id) ?? false)) {
        _publicacaoAlterada(p);
      }
    });
  }

  @override
  void dispose() {
    _alteracoes?.cancel();
    _selecao.dispose();
    super.dispose();
  }

  /// Botão "Atualizar" ou arrastar para baixo: lê o Diário desde o último
  /// aviso diário até agora (sem internet, só recarrega). Em outro dia, só
  /// recarrega aquele dia.
  Future<void> _atualizar() =>
      _sessao.offline || _data != null ? recarregar() : _sincronizar();

  bool _lendoDiario = false;

  Future<void> _sincronizar() async {
    if (_lendoDiario) return;
    final sessao = _sessao;
    // "Todos": lê o Diário de cada advogado
    final perfis = sessao.todosOsAdvogados
        ? [for (final p in sessao.perfisMonitorados) p.id]
        : [sessao.perfil.id];
    setState(() => _lendoDiario = true);
    try {
      var novas = 0;
      for (final id in perfis) {
        novas += (await sessao.repo.sincronizar(id, desdeAviso: true)).novas;
      }
      if (mounted) {
        mostrarAviso(context, Sincronizacao(novas: novas).descricao);
      }
      await sessao.dadosAlterados();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _lendoDiario = false);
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

  /// Marca como lidas exatamente as publicações da lista na tela (em
  /// "Novidades" elas podem ser de dias diferentes).
  Future<void> _marcarTodas() async {
    final sessao = _sessao;
    final perfilId = sessao.perfil.id;
    final alvo = [
      for (final p in _resumo?.publicacoes ?? const <Publicacao>[])
        if (p.salva && !p.lida) p,
    ];
    try {
      var n = 0;
      for (final p in alvo) {
        sessao.publicacaoAlterada(
          await sessao.repo.atualizarPublicacao(
            p.perfilId ?? perfilId,
            p.id,
            lida: true,
          ),
        );
        n++;
      }
      if (mounted) {
        mostrarAviso(
          context,
          plural(
            n,
            'publicação marcada como lida',
            'publicações marcadas como lidas',
          ),
        );
      }
      await sessao.dadosAlterados();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _enviarEmail() async {
    final sessao = _sessao;
    try {
      // Novidades (sem dia escolhido): só o que chegou desde o último aviso diário.
      await sessao.repo.enviarResumo(
        sessao.perfil.id,
        data: _data,
        todosMeus: _data == null && sessao.todosOsAdvogados,
      );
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
      subtitulo: [
        perfil.nome,
        if (perfil.oab.isNotEmpty) 'OAB ${perfil.oab}',
      ].join(' · '),
      publicacoes: r.publicacoes,
      baixarOriginal: context.read<SessaoController>().baixarOriginal,
    );
  }

  void _publicacaoAlterada(Publicacao p) {
    final r = _resumo;
    if (r == null) return;
    final pubs = [for (final x in r.publicacoes) x.id == p.id ? p : x];
    setState(
      () => _resumo = Resumo(
        perfilId: r.perfilId,
        data: r.data,
        total: r.total,
        novas: pubs.where((x) => !x.lida).length,
        geradoEm: r.geradoEm,
        enviadoEmailEm: r.enviadoEmailEm,
        publicacoes: pubs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    final perfil = sessao.perfil;
    final offline = sessao.offline;
    final r = _resumo;
    // No computador, a barra fica na coluna da lista (ver ListaComDetalhe).
    return ListaComDetalhe(
      lista: Scaffold(
        appBar: AppBar(
          leading: logoNaBarra(context),
          title: Text(_data == null ? 'Novidades' : 'Resumo do dia'),
          bottom: const BarraAdvogado(),
          actions: [
            const BotaoAjuda(falas: Ajudas.hoje),
            BotaoSelecionar(selecao: _selecao),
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
                  child: Text(
                    perfil.email.isEmpty
                        ? 'Enviar por e-mail (cadastre um e-mail no perfil)'
                        : 'Enviar resumo por e-mail',
                  ),
                ),
              ],
            ),
          ],
        ),
        bottomNavigationBar: BarraSelecao(
          selecao: _selecao,
          titulo: _data == null
              ? 'Novidades'
              : 'Resumo de ${dataCurta(_data!)}',
          todas: () => _resumo?.publicacoes ?? const [],
          aoAlterar: (_) => recarregar(),
        ),
        body: ListenableBuilder(
          listenable: _selecao,
          builder: (_, _) => _corpo(r),
        ),
      ),
    );
  }

  Widget _corpo(Resumo? r) {
    if (_carregando && r == null) {
      return const Carregando(
        mensagem: 'Um instante, chefe. Separando o resumo...',
      );
    }
    if (_erro != null && r == null) {
      return EstadoErro(erro: _erro!, aoTentarDeNovo: recarregar);
    }
    if (r == null) return const SizedBox.shrink();
    final cabecalho = _Cabecalho(
      resumo: r,
      outroDia: _data != null,
      aoEscolherDia: _escolherDia,
      lendoDiario: _lendoDiario,
      aoAtualizar: _sessao.offline ? null : _sincronizar,
      aoVoltarParaHoje: () {
        _data = null;
        recarregar();
      },
    );
    if (r.publicacoes.isEmpty) {
      return RefreshIndicator(
        key: const Key('resumo-atualizar'),
        onRefresh: _atualizar,
        child: LarguraLimitada(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              cabecalho,
              if (_carregando) const LinearProgressIndicator(),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: EstadoVazio(
                  icone: Icons.inbox_outlined,
                  titulo: _data == null
                      ? 'Nada novo por enquanto'
                      : 'Nada saiu no Diário neste dia',
                  texto:
                      _data == null && achadasNoCadastro(_sessao.perfil, r) > 0
                      ? 'As que achei nos últimos 30 dias estão na aba '
                            'Buscar. Daqui para frente, separo aqui o que sair '
                            'a cada dia.'
                      : 'Quando sair algo com seu nome ou OAB, eu separo '
                            'aqui. O resumo fica pronto toda manhã.',
                ),
              ),
            ],
          ),
        ),
      );
    }
    // O cabeçalho fica parado; a lista rola sozinha, 10 por vez, com a
    // busca no topo. Em tela baixa (celular pequeno) o cabeçalho ocuparia
    // quase tudo: aí ele rola junto com a lista e só a busca fica parada.
    final topo = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [cabecalho, if (_carregando) const LinearProgressIndicator()],
    );
    return LayoutBuilder(
      builder: (context, c) {
        final baixa = c.maxHeight < 620;
        return LarguraLimitada(
          child: ListaComBusca<Publicacao>(
            cabecalho: baixa ? topo : null,
            chaveLista: const Key('resumo-lista'),
            chaveCampo: const Key('busca-resumo'),
            chaveAtualizar: const Key('resumo-atualizar'),
            aoAtualizar: _atualizar,
            dica: 'Buscar por processo, parte ou palavra',
            topo: baixa ? null : topo,
            itens: r.publicacoes,
            textos: textosDaPublicacao,
            construir: (_, p) =>
                // Builder: o contexto do cartão fica dentro do painel ao lado,
                // para o cartão aberto aparecer destacado no computador.
                Builder(
                  key: ValueKey('resumo-${p.id}'),
                  builder: (context) => PublicacaoCard(
                    publicacao: p,
                    selecionado: estaAberta(context, p),
                    marcada: _selecao.ativa ? _selecao.contem(p) : null,
                    aoMarcar: () => _selecao.alternar(p),
                    aoTocar: () => abrirDetalhe(
                      context,
                      p,
                      aoAlterar: _publicacaoAlterada,
                    ),
                    acao: BotaoSalvar(
                      publicacao: p,
                      aoMudar: _publicacaoAlterada,
                    ),
                  ),
                ),
          ),
        );
      },
    );
  }
}

/// No dia em que o perfil foi criado, quantas publicações o cadastro já
/// trouxe (para Hoje não parecer vazio). Fora desse dia, 0.
int achadasNoCadastro(Perfil perfil, Resumo resumo) {
  final criado = perfil.criadoEm;
  if (criado == null || resumo.total > 0) return 0;
  final c = criado.toLocal();
  final d = resumo.data;
  final mesmoDia = c.year == d.year && c.month == d.month && c.day == d.day;
  return mesmoDia ? perfil.total : 0;
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho({
    required this.resumo,
    required this.outroDia,
    required this.aoEscolherDia,
    required this.aoVoltarParaHoje,
    this.lendoDiario = false,
    this.aoAtualizar,
  });

  final Resumo resumo;
  final bool outroDia;
  final VoidCallback aoEscolherDia;
  final VoidCallback aoVoltarParaHoje;
  final bool lendoDiario;

  /// Nulo sem internet.
  final VoidCallback? aoAtualizar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final enviado = resumo.enviadoEmailEm;
    final comDestaque = resumo.publicacoes
        .where((p) => encontrarDestaque(p.texto) != null)
        .length;
    final cinza = tema.colorScheme.onSurfaceVariant;
    // Mesmo estilo e mesma altura para os dois botões, lado a lado.
    final estiloBotao = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      textStyle: tema.textTheme.labelLarge,
    );
    Widget rotulo(String texto) =>
        Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis);
    // Margem de 12 nos lados, a mesma do seletor de advogado e dos cartões.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FalaEstagiario(
            foto: const FotoEstagiario(tamanho: 44),
            tamanhoFoto: 44,
            fotoDentro: true,
            texto: Voz.resumo(
              total: resumo.total,
              novas: resumo.novas,
              comDestaque: comDestaque,
              outroDia: outroDia,
              achadasNoCadastro: achadasNoCadastro(
                context.watch<SessaoController>().perfil,
                resumo,
              ),
            ),
            chaveTexto: const Key('resumo-frase'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('resumo-dia'),
                  style: estiloBotao,
                  onPressed: aoEscolherDia,
                  icon: const Icon(Icons.calendar_month_outlined, size: 18),
                  label: outroDia
                      ? rotulo(dataCurta(resumo.data))
                      : _TextoQueCabe([
                          for (final curto in [false, true])
                            'Novidades (${textoJanela(inicioDaJanela(resumo), resumo.data, curto: curto)})',
                        ]),
                ),
              ),
              const SizedBox(width: 8),
              if (!outroDia)
                OutlinedButton.icon(
                  key: const Key('resumo-atualizar-diario'),
                  style: estiloBotao,
                  onPressed: lendoDiario ? null : aoAtualizar,
                  icon: lendoDiario
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh, size: 18),
                  label: rotulo(lendoDiario ? 'Lendo...' : 'Atualizar'),
                )
              else
                OutlinedButton.icon(
                  style: estiloBotao,
                  onPressed: aoVoltarParaHoje,
                  icon: const Icon(Icons.today, size: 18),
                  label: rotulo('Novidades'),
                ),
            ],
          ),
          if (!outroDia) ...[
            const SizedBox(height: 8),
            Text(
              '${textoAtualizado(resumo.atualizadoEm)}. '
              '${textoDesdeAviso(resumo.ultimoAviso)}',
              key: const Key('resumo-24h'),
              style: tema.textTheme.bodySmall?.copyWith(color: cinza),
            ),
          ] else if (resumo.geradoEm != null || enviado != null) ...[
            const SizedBox(height: 8),
            Text(
              [
                if (resumo.geradoEm != null)
                  'Resumo das ${hora(resumo.geradoEm!)}',
                if (enviado != null) 'enviado por e-mail às ${hora(enviado)}',
              ].join(' · '),
              style: tema.textTheme.bodySmall?.copyWith(color: cinza),
            ),
          ],
        ],
      ),
    );
  }
}

/// Primeiro dia que a lista de Novidades cobre: ontem ou, se o último aviso
/// diário foi antes, o dia dele (a mesma conta do servidor, ver API.md).
DateTime inicioDaJanela(Resumo r) {
  final ontem = soData(r.data).subtract(const Duration(days: 1));
  final aviso = r.ultimoAviso;
  if (aviso == null) return ontem;
  final dia = soData(aviso.toLocal());
  return dia.isBefore(ontem) ? dia : ontem;
}

/// "14 - 15 de dezembro"; meses diferentes: "30 de nov. - 1 de dez.".
/// [curto] abrevia o mês também no mesmo mês ("14 - 15 de dez.").
String textoJanela(DateTime inicio, DateTime fim, {bool curto = false}) {
  final diaMes = DateFormat("d 'de' MMM", localeApp);
  if (inicio.year == fim.year && inicio.month == fim.month) {
    final mes = DateFormat(curto ? 'MMM' : 'MMMM', localeApp).format(fim);
    return inicio.day == fim.day
        ? '${fim.day} de $mes'
        : '${inicio.day} - ${fim.day} de $mes';
  }
  return '${diaMes.format(inicio)} - ${diaMes.format(fim)}';
}

/// Mostra o primeiro texto de [opcoes] que cabe numa linha; se nenhum
/// couber, o último com reticências.
class _TextoQueCabe extends StatelessWidget {
  const _TextoQueCabe(this.opcoes);
  final List<String> opcoes;

  @override
  Widget build(BuildContext context) {
    final estilo = DefaultTextStyle.of(context).style;
    final escala = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        final escolhido = opcoes.firstWhere((t) {
          final p = TextPainter(
            text: TextSpan(text: t, style: estilo),
            textDirection: Directionality.of(context),
            textScaler: escala,
            maxLines: 1,
          )..layout();
          final cabe = p.width <= c.maxWidth;
          p.dispose();
          return cabe;
        }, orElse: () => opcoes.last);
        return Text(escolhido, maxLines: 1, overflow: TextOverflow.ellipsis);
      },
    );
  }
}

/// "Atualizado às 10:42" (hoje), "Atualizado ontem às 22:10" ou com a data.
String textoAtualizado(DateTime? quando, {DateTime? agora}) {
  if (quando == null) return 'Ainda não li o Diário para você';
  final q = quando.toLocal();
  final hoje = soData(agora ?? DateTime.now());
  final dia = soData(q);
  if (dia == hoje) return 'Atualizado às ${hora(q)}';
  if (dia == hoje.subtract(const Duration(days: 1))) {
    return 'Atualizado ontem às ${hora(q)}';
  }
  return 'Atualizado em ${dataCurta(q)} às ${hora(q)}';
}

/// Explica o que entra na lista e o que o botão lê.
String textoDesdeAviso(DateTime? aviso, {DateTime? agora}) {
  if (aviso == null) return 'Atualizar lê o Diário desde o último aviso.';
  final a = aviso.toLocal();
  final hoje = soData(agora ?? DateTime.now());
  final dia = soData(a);
  final quando = dia == hoje
      ? 'hoje às ${hora(a)}'
      : dia == hoje.subtract(const Duration(days: 1))
      ? 'ontem às ${hora(a)}'
      : '${dataCurta(a)} às ${hora(a)}';
  return 'Atualizar lê o Diário desde o último aviso ($quando).';
}
