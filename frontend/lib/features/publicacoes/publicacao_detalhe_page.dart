import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../core/tema.dart';
import '../../core/texto.dart';
import '../../core/voz.dart';
import '../../data/models/pasta.dart';
import '../../data/models/publicacao.dart';
import '../../shared/painel_detalhe.dart';
import '../../shared/widgets/estados.dart';
import '../../shared/widgets/salvar.dart';
import '../exportar/exportador_pdf.dart';
import '../sessao/sessao_controller.dart';

/// Abre o detalhe. [aoAlterar] recebe a publicação sempre que ela mudar
/// (lida, favorita, nota, salva), para a lista de origem se atualizar.
/// No computador, dentro de uma [ListaComDetalhe], abre no painel ao lado.
Future<void> abrirDetalhe(BuildContext context, Publicacao p,
    {ValueChanged<Publicacao>? aoAlterar}) async {
  final painel = PainelDetalhe.ativo(context);
  if (painel != null) {
    painel.abrir(p, aoAlterar);
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => PublicacaoDetalhePage(publicacao: p, aoAlterar: aoAlterar),
  ));
}

class PublicacaoDetalhePage extends StatefulWidget {
  const PublicacaoDetalhePage(
      {super.key,
      required this.publicacao,
      this.aoAlterar,
      this.embutido = false});

  final Publicacao publicacao;
  final ValueChanged<Publicacao>? aoAlterar;

  /// Mostrada no painel ao lado da lista (computador): sem botão voltar.
  final bool embutido;

  @override
  State<PublicacaoDetalhePage> createState() => _PublicacaoDetalhePageState();
}

class _PublicacaoDetalhePageState extends State<PublicacaoDetalhePage> {
  late Publicacao _p = widget.publicacao;
  late final _nota = TextEditingController(text: widget.publicacao.nota);
  List<Pasta> _pastas = const [];
  Timer? _timerNota;
  late String _notaSalva = widget.publicacao.nota.trim();
  _EstadoNota _estadoNota = _EstadoNota.parada;

  late SessaoController _sessao;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sessao = context.read<SessaoController>();
  }
  int? get _perfilId => _sessao.perfilOuNulo?.id;

  Future<void> _carregarPastas() async {
    final id = _perfilId;
    if (id == null) return;
    try {
      final l = await _sessao.repo.listarPastas(id);
      if (mounted) setState(() => _pastas = l);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _carregarPastas();
    });
    // Abrir = ler. Marca como lida em segundo plano.
    if (_p.salva && !_p.lida) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _alterar(lida: true, silencioso: true);
      });
    }
  }

  @override
  void dispose() {
    _timerNota?.cancel();
    final pendente = _nota.text.trim();
    final id = _perfilId;
    if (pendente != _notaSalva && _p.salva && id != null) {
      // Saiu da tela com texto não salvo: salva em segundo plano.
      final aoAlterar = widget.aoAlterar;
      _sessao.repo
          .atualizarPublicacao(id, _p.id, nota: pendente)
          .then((nova) => aoAlterar?.call(nova), onError: (_) {});
    }
    _nota.dispose();
    super.dispose();
  }

  /// A anotação salva sozinha 1 s depois que a pessoa para de digitar.
  void _notaMudou(String _) {
    _timerNota?.cancel();
    setState(() => _estadoNota = _EstadoNota.digitando);
    _timerNota = Timer(const Duration(seconds: 1), _salvarNota);
  }

  Future<void> _salvarNota() async {
    final texto = _nota.text.trim();
    if (texto == _notaSalva) {
      if (mounted) setState(() => _estadoNota = _EstadoNota.salva);
      return;
    }
    if (mounted) setState(() => _estadoNota = _EstadoNota.salvando);
    final ok = await _alterar(nota: texto, silencioso: true);
    if (!mounted) return;
    setState(() {
      if (ok) _notaSalva = texto;
      _estadoNota = ok ? _EstadoNota.salva : _EstadoNota.erro;
    });
  }

  void _aplicar(Publicacao nova) {
    widget.aoAlterar?.call(nova);
    if (!mounted) return;
    setState(() => _p = nova);
  }

  Future<bool> _alterar(
      {bool? lida, bool? favorita, String? nota, bool silencioso = false}) async {
    final id = _perfilId;
    if (id == null) return false;
    final sessao = _sessao;
    try {
      final nova = await sessao.repo
          .atualizarPublicacao(id, _p.id, lida: lida, favorita: favorita, nota: nota);
      _aplicar(nova);
      sessao.atualizarContadores();
      if (!silencioso && mounted) {
        mostrarAviso(
            context,
            nota != null
                ? 'Anotação salva.'
                : (lida! ? 'Marcada como lida.' : 'Marcada como não lida.'));
      }
      return true;
    } on ApiException catch (e) {
      if (mounted && !silencioso) mostrarAviso(context, e.mensagem, erro: true);
      return false;
    }
  }

  Future<void> _salvar() async {
    final antes = _p;
    final nova = await abrirFolhaSalvar(context, antes);
    if (nova == null || !mounted) return;
    _aplicar(nova);
    avisarSalva(context, antes, nova);
    _sessao.atualizarContadores();
    _carregarPastas();
  }

  void _baixarPdf() => ExportadorPdf.de(context).publicacao(context, _p);

  Future<void> _copiarProcesso() async {
    await Clipboard.setData(ClipboardData(text: _p.processo));
    if (mounted) mostrarAviso(context, 'Número do processo copiado, chefe.');
  }

  Future<void> _abrirNoPje() async {
    final uri = Uri.tryParse(_p.link);
    final ok = uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      mostrarAviso(context, 'Não consegui abrir o link do PJe, chefe.',
          erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final fixas = CoresFixas.de(context);
    final p = _p;
    final temPerfil = _perfilId != null;
    final destaque = encontrarDestaque(p.texto);
    final estagiario = context.watch<SessaoController>().estagiario;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embutido,
        title: const Text('Publicação'),
        actions: [
          IconButton(
            key: const Key('detalhe-pdf'),
            tooltip: 'Baixar PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _baixarPdf,
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (v) => switch (v) {
              'lida' => _alterar(lida: !p.lida),
              'copiar' => _copiarProcesso(),
              'abrir' => _abrirNoPje(),
              'pdf' => _baixarPdf(),
              _ => null,
            },
            itemBuilder: (_) => [
              if (p.salva)
                PopupMenuItem(
                  value: 'lida',
                  child: Text(p.lida ? 'Marcar como não lida' : 'Marcar como lida'),
                ),
              const PopupMenuItem(
                  value: 'copiar', child: Text('Copiar nº do processo')),
              const PopupMenuItem(value: 'pdf', child: Text('Baixar PDF')),
              if (p.link.isNotEmpty)
                const PopupMenuItem(value: 'abrir', child: Text('Abrir no PJe')),
            ],
          ),
        ],
      ),
      bottomNavigationBar: _BarraAcoes(
        aoCopiar: _copiarProcesso,
        aoAbrir: p.link.isEmpty ? null : _abrirNoPje,
        aoSalvar: temPerfil ? _salvar : null,
        salva: p.favorita,
      ),
      body: LarguraLimitada(
        largura: 760,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              _Etiqueta(p.tribunal, fundo: cores.primaryContainer,
                  frente: cores.onPrimaryContainer),
              _Etiqueta(dataCurta(p.dataDisponibilizacao)),
              if (p.salva) _Etiqueta(p.lida ? 'Lida' : 'Não lida'),
              for (final x in _pastas.where((x) => p.pastas.contains(x.id)))
                Chip(
                    avatar: CorPasta(x),
                    label: Text(x.nome),
                    visualDensity: VisualDensity.compact),
            ]),
            const SizedBox(height: 10),
            Text(p.titulo.isEmpty ? 'Publicação' : p.titulo,
                style: tema.textTheme.headlineSmall),
            for (final d in p.destinatarios)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: nomeProprio(d.nome),
                      style: tema.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w500)),
                  if (d.poloDescricao.isNotEmpty)
                    TextSpan(
                        text: ' · ${d.poloDescricao.toLowerCase()}',
                        style: tema.textTheme.bodyMedium
                            ?.copyWith(color: cores.onSurfaceVariant)),
                ])),
              ),
            if (destaque != null) ...[
              const SizedBox(height: 14),
              Container(
                key: const Key('detalhe-destaque'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: fixas.prazoFundo,
                    borderRadius: BorderRadius.circular(14)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  RostoEstagiario(estagiario, tamanho: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(destaque.rotulo,
                              style: tema.textTheme.titleMedium?.copyWith(
                                  color: fixas.prazoTexto,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(Voz.confiraNoTexto,
                              style: tema.textTheme.bodySmall
                                  ?.copyWith(color: fixas.prazoTexto)),
                        ]),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
              decoration: BoxDecoration(
                color: fixas.cartao,
                border: Border.all(color: fixas.borda),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Processo',
                            style: tema.textTheme.labelMedium
                                ?.copyWith(color: cores.onSurfaceVariant)),
                        SelectableText(p.processo,
                            style: tema.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ])),
                      ]),
                ),
                IconButton(
                  tooltip: 'Copiar nº do processo',
                  icon: const Icon(Icons.copy),
                  onPressed: _copiarProcesso,
                ),
              ]),
            ),
            const SizedBox(height: 18),
            Text('Texto da publicação',
                style: tema.textTheme.labelLarge
                    ?.copyWith(color: cores.onSurfaceVariant)),
            const SizedBox(height: 6),
            SelectableText(p.texto.isEmpty ? '(sem texto)' : p.texto,
                style: tema.textTheme.bodyLarge?.copyWith(height: 1.55)),
            const SizedBox(height: 12),
            _Info('Órgão', p.orgao),
            _Info('Classe', p.classe),
            if (p.advogados.isNotEmpty)
              _Info('Advogados', [
                for (final a in p.advogados)
                  [nomeProprio(a.nome), if (a.oab.isNotEmpty) a.oab].join(' · ')
              ].join('\n')),
            if (p.salva) ...[
              const SizedBox(height: 18),
              Text('Minha anotação',
                  style: tema.textTheme.labelLarge
                      ?.copyWith(color: cores.onSurfaceVariant)),
              const SizedBox(height: 6),
              TextField(
                key: const Key('detalhe-nota'),
                controller: _nota,
                minLines: 2,
                maxLines: 6,
                onChanged: _notaMudou,
                onTapOutside: (_) {
                  if (_estadoNota == _EstadoNota.digitando) {
                    _timerNota?.cancel();
                    _salvarNota();
                  }
                },
                decoration: const InputDecoration(
                  hintText: 'Ex.: prazo até 25/12, falar com o cliente',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                switch (_estadoNota) {
                  _EstadoNota.parada => 'Eu salvo sozinho enquanto você escreve.',
                  _EstadoNota.digitando => 'Anotando...',
                  _EstadoNota.salvando => 'Salvando...',
                  _EstadoNota.salva => 'Anotação salva.',
                  _EstadoNota.erro =>
                    'Não consegui salvar a anotação. Tento de novo quando você voltar a escrever.',
                },
                style: tema.textTheme.bodySmall?.copyWith(
                    color: _estadoNota == _EstadoNota.erro
                        ? cores.error
                        : cores.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _EstadoNota { parada, digitando, salvando, salva, erro }

/// Ações sempre à mão, no rodapé.
class _BarraAcoes extends StatelessWidget {
  const _BarraAcoes(
      {required this.aoCopiar,
      required this.aoAbrir,
      required this.aoSalvar,
      required this.salva});
  final VoidCallback aoCopiar;
  final VoidCallback? aoAbrir;
  final VoidCallback? aoSalvar;
  final bool salva;

  @override
  Widget build(BuildContext context) {
    final fixas = CoresFixas.de(context);
    const altura = Size.fromHeight(48);
    return Material(
      color: fixas.cartao,
      child: SafeArea(
        top: false,
        child: Container(
          decoration:
              BoxDecoration(border: Border(top: BorderSide(color: fixas.borda))),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('detalhe-copiar'),
                style: OutlinedButton.styleFrom(minimumSize: altura),
                onPressed: aoCopiar,
                child: const Text('Copiar nº', maxLines: 1),
              ),
            ),
            if (aoAbrir != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  key: const Key('detalhe-abrir'),
                  style: OutlinedButton.styleFrom(minimumSize: altura),
                  onPressed: aoAbrir,
                  child: const Text('Abrir no PJe', maxLines: 1),
                ),
              ),
            ],
            if (aoSalvar != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('detalhe-salvar'),
                  style: FilledButton.styleFrom(minimumSize: altura),
                  onPressed: aoSalvar,
                  icon: Icon(salva ? Icons.bookmark : Icons.bookmark_add_outlined,
                      size: 20),
                  label: Text(salva ? 'Salva' : 'Salvar', maxLines: 1),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto, {this.fundo, this.frente});
  final String texto;
  final Color? fundo;
  final Color? frente;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fundo ?? tema.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(texto,
          style: tema.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: frente ?? tema.colorScheme.onSurface)),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.rotulo, this.valor);
  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    if (valor.isEmpty) return const SizedBox.shrink();
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 92,
            child: Text(rotulo,
                style: tema.textTheme.labelMedium
                    ?.copyWith(color: tema.colorScheme.onSurfaceVariant))),
        Expanded(child: Text(valor, style: tema.textTheme.bodyMedium)),
      ]),
    );
  }
}
