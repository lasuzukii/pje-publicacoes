import 'package:material_ui/material_ui.dart';

import '../../core/ficha_processo.dart';
import '../../core/formatos.dart';
import '../../core/tema.dart';
import '../../data/models/acompanhamento.dart';
import '../../data/models/publicacao.dart';

/// Ficha do processo no detalhe da publicação: faixas Identificação,
/// Classificação, Onde está e Situação, com os campos em colunas (rótulo
/// pequeno em cima, valor embaixo). Só aparece o que tem valor; na Situação,
/// o que falta vira "+ Definir".
class FichaProcessoPainel extends StatelessWidget {
  const FichaProcessoPainel({
    super.key,
    required this.publicacao,
    this.situacao,
    this.aoEditarSituacao,
    this.acoesNumero = const [],
    this.acoesRodape = const [],
  });

  final Publicacao publicacao;

  /// Nula enquanto carrega ou com servidor antigo: a faixa Situação some.
  final SituacaoProcesso? situacao;

  /// Nulo sem perfil ou sem internet: não dá para editar.
  final VoidCallback? aoEditarSituacao;

  /// Botões ao lado do número (copiar, abrir processo acompanhado).
  final List<Widget> acoesNumero;

  /// Botões embaixo (acompanhar, abrir no tribunal).
  final List<Widget> acoesRodape;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final fixas = CoresFixas.de(context);
    final p = publicacao;
    final f = fichaDoProcesso(p);
    final s = situacao;
    final faixa = Color.alphaBlend(
      cores.primary.withValues(alpha: 0.07),
      fixas.cartao,
    );

    Widget estimado(String valor) => _ValorComEtiqueta(valor);

    final grupos = <Widget>[
      _Grupo(
        titulo: 'Identificação',
        campos: [
          _Campo(
            'Nº do processo (CNJ)',
            span: 2,
            filho: Row(
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: SelectableText(
                      p.processo,
                      maxLines: 1,
                      style: tema.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                ...acoesNumero,
              ],
            ),
          ),
          if (p.tribunal.isNotEmpty) _Campo.texto('Tribunal', p.tribunal),
        ],
      ),
      _Grupo(
        titulo: 'Classificação',
        campos: [
          if (p.classe.isNotEmpty)
            _Campo.texto('Ação judicial', p.classe, span: 2),
          if (f.natureza.isNotEmpty)
            _Campo('Natureza jurídica', filho: estimado(f.natureza)),
          if (f.rito.isNotEmpty) _Campo('Rito', filho: estimado(f.rito)),
        ],
      ),
      _Grupo(
        titulo: 'Onde está',
        campos: [
          if (f.forum.isNotEmpty) _Campo.texto('Fórum', f.forum),
          if (f.vara.isNotEmpty) _Campo.texto(f.rotuloVara, f.vara),
          if (f.instancia.isNotEmpty)
            _Campo('Instância', filho: estimado(f.instancia)),
        ],
      ),
      if (s != null)
        _Grupo(
          key: const Key('ficha-situacao'),
          titulo: 'Situação',
          aoEditar: aoEditarSituacao,
          campos: [
            _Campo(
              'Status',
              filho: s.status.isEmpty
                  ? _Definir(aoEditarSituacao)
                  : _SeloStatus(s.status),
            ),
            _Campo(
              'Fase processual',
              filho: s.fase.isEmpty
                  ? _Definir(aoEditarSituacao)
                  : _ValorTexto(s.fase),
            ),
            _Campo(
              'Decisão',
              filho: s.decisao.isEmpty
                  ? _Definir(aoEditarSituacao)
                  : _ValorTexto(s.decisao),
            ),
            _Campo(
              'Encerramento',
              filho: s.encerramento == null
                  ? _Definir(aoEditarSituacao)
                  : _ValorTexto(dataCurta(s.encerramento!)),
            ),
          ],
        ),
    ].where((g) => (g as _Grupo).campos.isNotEmpty).toList();

    final quem = s?.definidoPor?.nome ?? '';
    final quando = s?.definidoEm;
    final rodape = [
      if (s != null && quando != null)
        'Situação definida${quem.isEmpty ? '' : ' por $quem'} em '
            '${dataCurta(quando.toLocal())}. Vale para todas as publicações '
            'deste processo.',
    ];

    return Container(
      key: const Key('ficha-processo'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: fixas.cartao,
        border: Border.all(color: fixas.borda),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Faixa do título, como as seções do outro lado da tela.
          Container(
            color: faixa,
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Icon(Icons.balance, size: 20, color: cores.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Processo',
                    style: tema.textTheme.titleSmall?.copyWith(
                      color: cores.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (s != null && aoEditarSituacao != null)
                  OutlinedButton.icon(
                    key: const Key('ficha-editar-situacao'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: aoEditarSituacao,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Editar situação'),
                  ),
              ],
            ),
          ),
          for (final (i, g) in grupos.indexed) ...[
            if (i > 0) Divider(height: 1, color: fixas.borda),
            g,
          ],
          if (rodape.isNotEmpty || acoesRodape.isNotEmpty) ...[
            Divider(height: 1, color: fixas.borda),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final t in rodape)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        t,
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: cores.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (acoesRodape.isNotEmpty)
                    Wrap(spacing: 8, children: acoesRodape),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Campo {
  const _Campo(this.rotulo, {required this.filho, this.span = 1});
  _Campo.texto(this.rotulo, String valor, {this.span = 1})
    : filho = _ValorTexto(valor);

  final String rotulo;
  final Widget filho;

  /// Quantas colunas ocupa (no celular, 2 já é a linha toda).
  final int span;
}

class _Grupo extends StatelessWidget {
  const _Grupo({
    super.key,
    required this.titulo,
    required this.campos,
    this.aoEditar,
  });

  final String titulo;
  final List<_Campo> campos;
  final VoidCallback? aoEditar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                titulo.toUpperCase(),
                style: tema.textTheme.labelSmall?.copyWith(
                  color: cores.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              if (aoEditar != null)
                IconButton(
                  tooltip: 'Editar situação',
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  color: cores.primary,
                  onPressed: aoEditar,
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, c) {
              // 3 colunas no computador, 2 no celular.
              final colunas = c.maxWidth >= 520 ? 3 : 2;
              const espaco = 18.0;
              final largura = (c.maxWidth - espaco * (colunas - 1)) / colunas;
              return Wrap(
                spacing: espaco,
                runSpacing: 10,
                children: [
                  for (final x in campos)
                    SizedBox(
                      width:
                          largura * x.span.clamp(1, colunas) +
                          espaco * (x.span.clamp(1, colunas) - 1),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            x.rotulo,
                            style: tema.textTheme.labelMedium?.copyWith(
                              color: cores.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          x.filho,
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ValorTexto extends StatelessWidget {
  const _ValorTexto(this.valor);
  final String valor;

  @override
  Widget build(BuildContext context) => SelectableText(
    valor,
    style: Theme.of(context).textTheme.bodyLarge
        ?.copyWith(fontWeight: FontWeight.w600),
  );
}

/// Valor que o app deduziu, com a etiqueta "estimado".
class _ValorComEtiqueta extends StatelessWidget {
  const _ValorComEtiqueta(this.valor);
  final String valor;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _ValorTexto(valor),
        Tooltip(
          message:
              'O Diário não traz este dado: o app deduziu pela classe, '
              'pelo órgão e pelo número do processo. Confira.',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: cores.tertiaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'estimado',
              style: tema.textTheme.labelSmall?.copyWith(
                color: cores.onTertiaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Status com bolinha: verde para Ativo, neutro para os outros.
class _SeloStatus extends StatelessWidget {
  const _SeloStatus(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final escuro = tema.brightness == Brightness.dark;
    final ativo = status.toLowerCase() == 'ativo';
    final fundo = ativo
        ? (escuro ? const Color(0xFF1F4A2E) : const Color(0xFFDDF1E3))
        : tema.colorScheme.surfaceContainerHighest;
    final texto = ativo
        ? (escuro ? const Color(0xFFA8E6BC) : const Color(0xFF1D6B3A))
        : tema.colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: texto, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            status,
            style: tema.textTheme.labelLarge?.copyWith(
              color: texto,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Definir extends StatelessWidget {
  const _Definir(this.aoTocar);
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    if (aoTocar == null) {
      return Text(
        '—',
        style: tema.textTheme.bodyLarge?.copyWith(
          color: tema.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(0, 32),
        ),
        onPressed: aoTocar,
        child: const Text('+ Definir'),
      ),
    );
  }
}

/// Janela "Situação do processo": status, fase, decisão e encerramento.
/// Devolve a situação nova ou nulo (cancelou).
Future<SituacaoProcesso?> editarSituacao(
  BuildContext context,
  SituacaoProcesso atual,
) => showModalBottomSheet<SituacaoProcesso>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  constraints: const BoxConstraints(maxWidth: 640),
  builder: (_) => _EditarSituacao(atual),
);

class _EditarSituacao extends StatefulWidget {
  const _EditarSituacao(this.atual);
  final SituacaoProcesso atual;

  @override
  State<_EditarSituacao> createState() => _EditarSituacaoState();
}

class _EditarSituacaoState extends State<_EditarSituacao> {
  late String _status = widget.atual.status;
  late String _fase = widget.atual.fase;
  late String _decisao = widget.atual.decisao;
  late DateTime? _encerramento = widget.atual.encerramento;

  Future<String?> _outra(String titulo) async {
    final ctrl = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          key: const Key('situacao-outra-campo'),
          controller: ctrl,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Usar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    final v = r?.trim() ?? '';
    return v.isEmpty ? null : v;
  }

  Widget _opcoes(
    String rotulo,
    List<String> sugestoes,
    String valor,
    ValueChanged<String> mudar,
  ) {
    final tema = Theme.of(context);
    final opcoes = [
      ...sugestoes,
      if (valor.isNotEmpty && !sugestoes.contains(valor)) valor,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rotulo,
            style: tema.textTheme.labelLarge?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final o in opcoes)
                ChoiceChip(
                  label: Text(o),
                  selected: o == valor,
                  // Tocar de novo no escolhido tira a escolha.
                  onSelected: (_) => setState(() => mudar(o == valor ? '' : o)),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: const Text('Outra'),
                onPressed: () async {
                  if (await _outra(rotulo) case final v?) {
                    setState(() => mudar(v));
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _escolherData() async {
    final hoje = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _encerramento ?? hoje,
      firstDate: DateTime(1990),
      lastDate: DateTime(hoje.year + 5),
      helpText: 'Data de encerramento',
    );
    if (d != null) setState(() => _encerramento = d);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Situação do processo',
              style: tema.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Vale para todas as publicações deste processo, para todos do '
              'escritório.',
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
            _opcoes(
              'Status',
              SituacaoProcesso.statusSugeridos,
              _status,
              (v) => _status = v,
            ),
            _opcoes(
              'Fase processual',
              SituacaoProcesso.fasesSugeridas,
              _fase,
              (v) => _fase = v,
            ),
            _opcoes(
              'Decisão',
              SituacaoProcesso.decisoesSugeridas,
              _decisao,
              (v) => _decisao = v,
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Encerramento',
                style: tema.textTheme.labelLarge?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                OutlinedButton.icon(
                  key: const Key('situacao-encerramento'),
                  onPressed: _escolherData,
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(
                    _encerramento == null
                        ? 'Escolher data'
                        : dataCurta(_encerramento!),
                  ),
                ),
                if (_encerramento != null)
                  TextButton(
                    onPressed: () => setState(() => _encerramento = null),
                    child: const Text('Tirar data'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('situacao-salvar'),
                  onPressed: () => Navigator.pop(
                    context,
                    SituacaoProcesso(
                      numeroProcesso: widget.atual.numeroProcesso,
                      status: _status,
                      fase: _fase,
                      decisao: _decisao,
                      encerramento: _encerramento,
                    ),
                  ),
                  child: const Text('Salvar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
