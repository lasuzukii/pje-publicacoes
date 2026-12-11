import 'dart:async';

import 'package:file_selector/file_selector.dart';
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
import '../../shared/widgets/publicacao_card.dart';
import '../../shared/widgets/salvar.dart';
import '../exportar/exportador_pdf.dart';
import '../sessao/sessao_controller.dart';
import 'encaminhar.dart';

/// Abre o detalhe. [aoAlterar] recebe a publicação sempre que ela mudar
/// (lida, favorita, nota, salva), para a lista de origem se atualizar.
/// No computador, dentro de uma [ListaComDetalhe], abre no painel ao lado.
Future<void> abrirDetalhe(
  BuildContext context,
  Publicacao p, {
  ValueChanged<Publicacao>? aoAlterar,
}) async {
  final painel = PainelDetalhe.ativo(context);
  if (painel != null) {
    painel.abrir(p, aoAlterar);
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          PublicacaoDetalhePage(publicacao: p, aoAlterar: aoAlterar),
    ),
  );
}

/// Arquivo escolhido para anexar.
typedef ArquivoEscolhido = ({String nome, Uint8List bytes, String tipo});

/// Abre o seletor de arquivos (trocado nos testes).
Future<ArquivoEscolhido?> Function() escolherArquivoParaAnexar =
    _escolherArquivo;

const _tiposAnexo = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'heic': 'image/heic',
  'gif': 'image/gif',
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'odt': 'application/vnd.oasis.opendocument.text',
  'txt': 'text/plain',
};

String tipoDoArquivo(String nome) {
  final i = nome.lastIndexOf('.');
  return _tiposAnexo[i < 0 ? '' : nome.substring(i + 1).toLowerCase()] ??
      'application/octet-stream';
}

Future<ArquivoEscolhido?> _escolherArquivo() async {
  final f = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Fotos',
        extensions: ['jpg', 'jpeg', 'png', 'webp', 'heic', 'gif'],
      ),
      XTypeGroup(
        label: 'Documentos',
        extensions: ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'odt', 'txt'],
      ),
    ],
  );
  if (f == null) return null;
  return (
    nome: f.name,
    bytes: await f.readAsBytes(),
    tipo: tipoDoArquivo(f.name),
  );
}

class PublicacaoDetalhePage extends StatefulWidget {
  const PublicacaoDetalhePage({
    super.key,
    required this.publicacao,
    this.aoAlterar,
    this.embutido = false,
  });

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

  Future<bool> _alterar({
    bool? lida,
    bool? favorita,
    String? nota,
    bool silencioso = false,
  }) async {
    final id = _perfilId;
    if (id == null) return false;
    final sessao = _sessao;
    try {
      final nova = await sessao.repo.atualizarPublicacao(
        id,
        _p.id,
        lida: lida,
        favorita: favorita,
        nota: nota,
      );
      _aplicar(nova);
      sessao.atualizarContadores();
      if (!silencioso && mounted) {
        mostrarAviso(
          context,
          nota != null
              ? 'Anotação salva.'
              : (lida! ? 'Marcada como lida.' : 'Marcada como não lida.'),
        );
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

  Future<void> _baixarPdf() {
    final id = _perfilId;
    final repo = _sessao.repo;
    return ExportadorPdf.de(context).publicacao(
      context,
      _p,
      baixarAnexo: id == null
          ? null
          : (p, a) => repo.baixarAnexo(id, p.id, a.id),
    );
  }

  bool _anexando = false;
  static const _maxAnexo = 10 * 1024 * 1024;

  Future<void> _anexar() async {
    final id = _perfilId;
    if (id == null) return;
    final ArquivoEscolhido? f;
    try {
      f = await escolherArquivoParaAnexar();
    } catch (_) {
      if (mounted) {
        mostrarAviso(
          context,
          'Não consegui abrir o arquivo, chefe.',
          erro: true,
        );
      }
      return;
    }
    if (f == null || !mounted) return;
    if (f.bytes.length > _maxAnexo) {
      mostrarAviso(
        context,
        'Esse arquivo passa de 10 MB, chefe. Escolha um menor.',
        erro: true,
      );
      return;
    }
    setState(() => _anexando = true);
    try {
      await _sessao.repo.anexar(
        id,
        _p.id,
        nome: f.nome,
        bytes: f.bytes,
        tipo: f.tipo,
      );
      final nova = await _sessao.repo.obterPublicacao(id, _p.id);
      if (!mounted) return;
      _aplicar(nova);
      mostrarAviso(context, 'Anexei "${f.nome}", chefe.');
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _anexando = false);
    }
  }

  Future<void> _abrirAnexo(Anexo a) async {
    final id = _perfilId;
    if (id == null) return;
    final exportador = ExportadorPdf.de(context);
    mostrarAviso(context, 'Baixando "${a.nome}"...');
    try {
      final bytes = await _sessao.repo.baixarAnexo(id, _p.id, a.id);
      if (!mounted) return;
      await exportador.arquivo(context, bytes, a.nome, tipo: a.tipo);
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  Future<void> _excluirAnexo(Anexo a) async {
    final id = _perfilId;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tirar "${a.nome}"?'),
        content: const Text('O arquivo sai desta anotação.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('anexo-confirmar-excluir'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Tirar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _sessao.repo.excluirAnexo(id, _p.id, a.id);
      if (!mounted) return;
      _aplicar(
        _p.copyWith(
          anexos: [
            for (final x in _p.anexos)
              if (x.id != a.id) x,
          ],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    }
  }

  void _compartilhar() => abrirCompartilhar(context, _p, gerarPdf: _baixarPdf);

  Future<void> _copiarProcesso() async {
    await Clipboard.setData(ClipboardData(text: _p.processo));
    if (mounted) mostrarAviso(context, 'Número do processo copiado, chefe.');
  }

  Future<void> _abrirNoPje() async {
    final uri = Uri.tryParse(_p.link);
    final ok =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      mostrarAviso(context, 'Não consegui abrir o site, chefe.', erro: true);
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
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (v) => switch (v) {
              'lida' => _alterar(lida: !p.lida),
              'copiar' => _copiarProcesso(),
              'abrir' => _abrirNoPje(),
              _ => null,
            },
            itemBuilder: (_) => [
              if (p.salva)
                PopupMenuItem(
                  value: 'lida',
                  child: Text(
                    p.lida ? 'Marcar como não lida' : 'Marcar como lida',
                  ),
                ),
              const PopupMenuItem(
                value: 'copiar',
                child: Text('Copiar nº do processo'),
              ),
              if (p.link.isNotEmpty)
                const PopupMenuItem(
                  value: 'abrir',
                  child: Text('Abrir no site'),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: _BarraAcoes(
        aoCompartilhar: _compartilhar,
        aoAbrir: p.link.isEmpty ? null : _abrirNoPje,
        aoSalvar: temPerfil ? _salvar : null,
        salva: p.favorita,
      ),
      body: LarguraLimitada(
        largura: 760,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _Etiqueta(
                  p.tribunal,
                  fundo: cores.primaryContainer,
                  frente: cores.onPrimaryContainer,
                ),
                _Etiqueta(dataCurta(p.dataDisponibilizacao)),
                if (p.salva) _Etiqueta(p.lida ? 'Lida' : 'Não lida'),
                for (final x in _pastas.where((x) => p.pastas.contains(x.id)))
                  EtiquetaPasta(x),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              p.titulo.isEmpty ? 'Publicação' : p.titulo,
              style: tema.textTheme.headlineSmall,
            ),
            for (final d in p.destinatarios)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: nomeProprio(d.nome),
                        style: tema.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (d.poloDescricao.isNotEmpty)
                        TextSpan(
                          text: ' · ${d.poloDescricao.toLowerCase()}',
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: cores.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (destaque != null) ...[
              const SizedBox(height: 14),
              Container(
                key: const Key('detalhe-destaque'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: fixas.prazoFundo,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RostoEstagiario(estagiario, tamanho: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            destaque.rotulo,
                            style: tema.textTheme.titleMedium?.copyWith(
                              color: fixas.prazoTexto,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (prazoDe(p) case final pr? when pr.estimada) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Vence por volta de ${dataCurta(pr.data)} '
                              '(aprox., sem contar feriados).',
                              key: const Key('detalhe-prazo-data'),
                              style: tema.textTheme.bodyMedium?.copyWith(
                                color: fixas.prazoTexto,
                              ),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Text(
                            Voz.confiraNoTexto,
                            style: tema.textTheme.bodySmall?.copyWith(
                              color: fixas.prazoTexto,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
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
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Processo',
                          style: tema.textTheme.labelMedium?.copyWith(
                            color: cores.onSurfaceVariant,
                          ),
                        ),
                        SelectableText(
                          p.processo,
                          style: tema.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copiar nº do processo',
                    icon: const Icon(Icons.copy),
                    onPressed: _copiarProcesso,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Texto da publicação',
              style: tema.textTheme.labelLarge?.copyWith(
                color: cores.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SelectableText(
              p.texto.isEmpty ? '(sem texto)' : p.texto,
              style: tema.textTheme.bodyLarge?.copyWith(height: 1.55),
            ),
            const SizedBox(height: 12),
            _Info('Órgão', p.orgao),
            _Info('Classe', p.classe),
            if (p.advogados.isNotEmpty)
              _Info(
                'Advogados',
                [
                  for (final a in p.advogados)
                    [
                      nomeProprio(a.nome),
                      if (a.oab.isNotEmpty) a.oab,
                    ].join(' · '),
                ].join('\n'),
              ),
            if (p.salva) ...[
              const SizedBox(height: 18),
              Text(
                'Minha anotação',
                style: tema.textTheme.labelLarge?.copyWith(
                  color: cores.onSurfaceVariant,
                ),
              ),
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
                  _EstadoNota.parada =>
                    'Eu salvo sozinho enquanto você escreve.',
                  _EstadoNota.digitando => 'Anotando...',
                  _EstadoNota.salvando => 'Salvando...',
                  _EstadoNota.salva => 'Anotação salva.',
                  _EstadoNota.erro => 'Não consegui salvar a anotação. Tento de novo quando você voltar a escrever.',
                },
                style: tema.textTheme.bodySmall?.copyWith(
                  color: _estadoNota == _EstadoNota.erro
                      ? cores.error
                      : cores.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              for (final a in p.anexos)
                _LinhaAnexo(
                  anexo: a,
                  aoAbrir: () => _abrirAnexo(a),
                  aoExcluir: () => _excluirAnexo(a),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('detalhe-anexar'),
                  onPressed: _anexando ? null : _anexar,
                  icon: _anexando
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.attach_file),
                  label: Text(
                    _anexando ? 'Anexando...' : 'Anexar foto ou documento',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _EstadoNota { parada, digitando, salvando, salva, erro }

/// Ações sempre à mão, no rodapé: compartilhar (carta), abrir no site e salvar.
class _BarraAcoes extends StatelessWidget {
  const _BarraAcoes({
    required this.aoCompartilhar,
    required this.aoAbrir,
    required this.aoSalvar,
    required this.salva,
  });
  final VoidCallback aoCompartilhar;
  final VoidCallback? aoAbrir;
  final VoidCallback? aoSalvar;
  final bool salva;

  @override
  Widget build(BuildContext context) {
    final fixas = CoresFixas.de(context);
    final cores = Theme.of(context).colorScheme;
    return Material(
      color: fixas.cartao,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: fixas.borda)),
          ),
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
          child: Row(
            children: [
              // Carta sem legenda: compartilhar PDF ou link.
              SizedBox(
                width: 64,
                child: IconButton(
                  key: const Key('detalhe-compartilhar'),
                  tooltip: 'Compartilhar',
                  iconSize: 26,
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    minHeight: 56,
                  ),
                  icon: const Icon(Icons.mail_outline),
                  onPressed: aoCompartilhar,
                ),
              ),
              if (aoAbrir != null)
                _Acao(
                  chave: 'detalhe-abrir',
                  icone: Icons.open_in_new,
                  rotulo: 'Abrir no site',
                  aoTocar: aoAbrir!,
                ),
              if (aoSalvar != null)
                _Acao(
                  chave: 'detalhe-salvar',
                  icone: salva ? Icons.bookmark : Icons.bookmark_add_outlined,
                  rotulo: salva ? 'Salva' : 'Salvar',
                  aoTocar: aoSalvar!,
                  cor: cores.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Acao extends StatelessWidget {
  const _Acao({
    required this.chave,
    required this.icone,
    required this.rotulo,
    required this.aoTocar,
    this.cor,
  });
  final String chave;
  final IconData icone;
  final String rotulo;
  final VoidCallback aoTocar;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = cor ?? tema.colorScheme.onSurface;
    return Expanded(
      child: InkWell(
        key: Key(chave),
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icone, color: c, size: 22),
                const SizedBox(height: 2),
                Text(
                  rotulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.labelSmall?.copyWith(
                    color: c,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Um anexo da anotação: toque para baixar/abrir; lixeira para tirar.
class _LinhaAnexo extends StatelessWidget {
  const _LinhaAnexo({
    required this.anexo,
    required this.aoAbrir,
    required this.aoExcluir,
  });
  final Anexo anexo;
  final VoidCallback aoAbrir;
  final VoidCallback aoExcluir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final fixas = CoresFixas.de(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: fixas.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: fixas.borda),
        ),
        child: ListTile(
          key: ValueKey('anexo-${anexo.id}'),
          dense: true,
          leading: Icon(
            anexo.imagem ? Icons.image_outlined : Icons.description_outlined,
            color: tema.colorScheme.primary,
          ),
          title: Text(anexo.nome, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(anexo.tamanhoLegivel),
          onTap: aoAbrir,
          trailing: IconButton(
            key: ValueKey('anexo-excluir-${anexo.id}'),
            tooltip: 'Tirar anexo',
            icon: const Icon(Icons.delete_outline),
            onPressed: aoExcluir,
          ),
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
      child: Text(
        texto,
        style: tema.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: frente ?? tema.colorScheme.onSurface,
        ),
      ),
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              rotulo,
              style: tema.textTheme.labelMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(valor, style: tema.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
