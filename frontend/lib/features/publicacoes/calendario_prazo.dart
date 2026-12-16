import 'package:material_ui/material_ui.dart';

import '../../core/contagem_prazo.dart';
import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../data/models/publicacao.dart';
import '../../shared/widgets/publicacao_card.dart';

// Calendário "Como contei": abre por cima do detalhe e mostra, dia a dia,
// como o prazo foi contado (DJEN, publicação, dias contados, dias pulados e
// vencimento). É também onde a pessoa corrige o prazo: toca numa data e
// define como prazo (fica "definido por você"), e confirma que está certo.

const _diasSemana = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
const _meses = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];

String _diaMes(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
String _comSemana(DateTime d) => '${_diasSemana[d.weekday - 1]}, ${_diaMes(d)}';

/// Muda a data final ([data] nulo volta para a calculada) e devolve o prazo
/// novo; nulo se não deu certo (o aviso de erro já foi mostrado).
typedef DefinirPrazo = Future<PrazoPublicacao?> Function(DateTime? data);

/// Confirma (ou desfaz) o prazo e devolve o prazo novo; nulo se não deu certo.
typedef ConfirmarPrazo = Future<PrazoPublicacao?> Function(bool confirmado);

/// Abre o calendário da contagem por cima da tela. Sem [aoDefinir] e
/// [aoConfirmar] o calendário só mostra (publicação que não é do perfil).
Future<void> mostrarCalendarioDoPrazo(
  BuildContext context, {
  required PrazoPublicacao prazo,
  required ContagemPrazo? contagem,
  required DateTime disponibilizacao,
  String? meuId,
  DefinirPrazo? aoDefinir,
  ConfirmarPrazo? aoConfirmar,
}) => showDialog<void>(
  context: context,
  builder: (_) => CalendarioDoPrazo(
    prazo: prazo,
    contagem: contagem,
    disponibilizacao: disponibilizacao,
    meuId: meuId,
    aoDefinir: aoDefinir,
    aoConfirmar: aoConfirmar,
  ),
);

/// Cores de cada tipo de dia, iguais no calendário e na legenda.
class _Estilo {
  const _Estilo(this.fundo, this.texto, {this.borda});
  final Color fundo;
  final Color texto;
  final Color? borda;
}

class CalendarioDoPrazo extends StatefulWidget {
  const CalendarioDoPrazo({
    super.key,
    required this.prazo,
    required this.contagem,
    required this.disponibilizacao,
    this.meuId,
    this.aoDefinir,
    this.aoConfirmar,
  });

  final PrazoPublicacao prazo;

  /// Contagem dia a dia; nula quando o app não consegue refazer a conta (o
  /// calendário só mostra os meses, e ainda dá para definir a data).
  final ContagemPrazo? contagem;
  final DateTime disponibilizacao;

  /// Id da pessoa da conta aberta, para dizer "você" ou o nome de quem fez.
  final String? meuId;
  final DefinirPrazo? aoDefinir;
  final ConfirmarPrazo? aoConfirmar;

  @override
  State<CalendarioDoPrazo> createState() => _CalendarioDoPrazoState();
}

class _CalendarioDoPrazoState extends State<CalendarioDoPrazo> {
  late PrazoPublicacao _prazo = widget.prazo;
  DateTime? _escolhida;
  int _mesesAMais = 0;
  bool _enviando = false;

  ContagemPrazo? get contagem => widget.contagem;

  /// A data calculada pela regra (a do servidor ou a da contagem do app).
  DateTime get _calculada =>
      contagem?.vencimento ?? _prazo.dataCalculada ?? _prazo.data;

  Map<String, _Estilo> _estilos(ColorScheme c, bool escuro) => {
    'djen': _Estilo(Colors.transparent, c.onSurface, borda: c.outline),
    'publicacao': _Estilo(c.tertiaryContainer, c.onTertiaryContainer),
    'contado': _Estilo(c.primary, c.onPrimary),
    'fimDeSemana': _Estilo(c.surfaceContainerHighest, c.onSurfaceVariant),
    'feriado': _Estilo(
      escuro ? const Color(0xFF6B4E16) : const Color(0xFFFFE0A3),
      escuro ? const Color(0xFFFFE0A3) : const Color(0xFF5C3B00),
    ),
    'recesso': _Estilo(
      escuro ? const Color(0xFF4A3B6B) : const Color(0xFFE3D7F7),
      escuro ? const Color(0xFFE3D7F7) : const Color(0xFF3B2A63),
    ),
    'vencimento': _Estilo(c.error, c.onError),
    // data que a pessoa definiu: vermelho do vencimento com contorno grosso
    'definido': _Estilo(c.error, c.onError, borda: c.onSurface),
  };

  String _chave(DiaDaContagem d) => switch (d.marca) {
    MarcaDia.disponibilizacao => 'djen',
    MarcaDia.publicacao => 'publicacao',
    MarcaDia.contado => 'contado',
    MarcaDia.prorrogado => 'vencimento',
    MarcaDia.pulado => switch (d.motivo) {
      MotivoPulo.feriado => 'feriado',
      MotivoPulo.recesso => 'recesso',
      _ => 'fimDeSemana',
    },
  };

  String _descricao(DateTime data) {
    final base = _comSemana(data);
    final d = contagem == null ? null : _porData[data];
    final definida = _prazo.editada && data == _prazo.data;
    final quem = quemFez(_prazo.definidoPor, widget.meuId);
    final extra = definida ? ' · prazo definido por $quem' : '';
    if (d == null) {
      return definida ? '$base: prazo definido por $quem' : base;
    }
    final venc = data == _calculada;
    final calc = _prazo.editada ? ' calculado' : '';
    return switch (d.marca) {
          MarcaDia.disponibilizacao => '$base: saiu no DJEN',
          MarcaDia.publicacao => '$base: considera-se publicado (não conta)',
          MarcaDia.contado =>
            '$base: ${d.numero}º dia${venc ? ' (vencimento$calc)' : ''}',
          MarcaDia.prorrogado =>
            '$base: vencimento$calc (passou para o próximo dia útil)',
          MarcaDia.pulado => '$base: não conta (${_motivo(d)})',
        } +
        extra;
  }

  String _motivo(DiaDaContagem d) => switch (d.motivo) {
    MotivoPulo.feriado => nomeDoFeriado(d.data, contagem!.tipo) ?? 'feriado',
    MotivoPulo.recesso => 'recesso de 20/12 a 20/01',
    _ => 'fim de semana',
  };

  Map<DateTime, DiaDaContagem> get _porData => {
    for (final d in contagem?.dias ?? const <DiaDaContagem>[]) d.data: d,
  };

  List<String> _resumo(ContagemPrazo contagem) {
    final dias = contagem.dias;
    final linhas = <String>[
      'Saiu no DJEN em ${_comSemana(contagem.disponibilizacao)}.',
      'Considera-se publicado em ${_comSemana(contagem.publicacao)}, '
          'o 1º dia útil seguinte. Esse dia não conta.',
    ];
    final primeiro = dias.where((d) => d.marca == MarcaDia.contado).firstOrNull;
    if (primeiro != null) {
      linhas.add(
        'Comecei a contar em ${_comSemana(primeiro.data)} (1º dia) e contei '
        '${contagem.total} ${contagem.total == 1 ? 'dia' : 'dias'}'
        '${contagem.corridos ? ' corridos' : ' úteis'}'
        '${_prazo.emDobro ? ' (prazo em dobro)' : ''}.',
      );
    }
    final pulados = dias.where((d) => d.marca == MarcaDia.pulado).toList();
    final fds = pulados.where((d) => d.motivo == MotivoPulo.fimDeSemana).length;
    final feriados = <String>[
      for (final d in pulados)
        if (d.motivo == MotivoPulo.feriado)
          '${nomeDoFeriado(d.data, contagem.tipo) ?? 'feriado'} (${_diaMes(d.data)})',
    ];
    final recesso = pulados
        .where((d) => d.motivo == MotivoPulo.recesso)
        .map((d) => d.data)
        .toList();
    final partes = <String>[
      if (fds > 0)
        '$fds ${fds == 1 ? 'dia de fim de semana' : 'dias de fim de semana'}',
      if (feriados.isNotEmpty)
        '${feriados.length == 1 ? 'o feriado' : 'os feriados'} '
            '${feriados.join(', ')}',
      if (recesso.isNotEmpty)
        'o recesso de ${_diaMes(recesso.first)} a ${_diaMes(recesso.last)}',
    ];
    if (partes.isNotEmpty) {
      linhas.add('Não contei: ${partes.join('; ')}.');
    } else if (contagem.corridos) {
      linhas.add('Em dias corridos, fim de semana e feriado contam.');
    }
    final ultimo = dias.lastWhere(
      (d) => d.marca == MarcaDia.contado,
      orElse: () => dias.last,
    );
    if (dias.last.marca == MarcaDia.prorrogado) {
      linhas.add(
        'O ${ultimo.numero}º dia caiu em ${_comSemana(ultimo.data)}, que não '
        'é dia útil, então o prazo passou para '
        '${_comSemana(contagem.vencimento)}.',
      );
    } else {
      linhas.add(
        '${_prazo.editada ? 'Pela minha conta, venceria' : 'Vence'} em '
        '${_comSemana(contagem.vencimento)}.',
      );
    }
    if (_prazo.editada) {
      linhas.add(
        'Prazo definido por ${quemFez(_prazo.definidoPor, widget.meuId)}: '
        '${_comSemana(_prazo.data)}.',
      );
    }
    return linhas;
  }

  Future<void> _definir(DateTime? data) async {
    final f = widget.aoDefinir;
    if (f == null || _enviando) return;
    setState(() => _enviando = true);
    final novo = await f(data);
    if (!mounted) return;
    setState(() {
      _enviando = false;
      if (novo != null) {
        _prazo = novo;
        _escolhida = null;
      }
    });
  }

  Future<void> _confirmar(bool sim) async {
    final f = widget.aoConfirmar;
    if (f == null || _enviando) return;
    setState(() => _enviando = true);
    final novo = await f(sim);
    if (!mounted) return;
    setState(() {
      _enviando = false;
      if (novo != null) _prazo = novo;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = tema.colorScheme;
    final estilos = _estilos(c, tema.brightness == Brightness.dark);
    final porData = _porData;
    final ini = contagem?.disponibilizacao ?? soData(widget.disponibilizacao);
    var fim = _calculada;
    for (final d in [_prazo.data, ?_escolhida]) {
      if (d.isAfter(fim)) fim = d;
    }
    final meses = <DateTime>[
      for (
        var m = DateTime(ini.year, ini.month);
        !m.isAfter(DateTime(fim.year, fim.month + _mesesAMais));
        m = DateTime(m.year, m.month + 1)
      )
        m,
    ];
    final diferente =
        contagem != null &&
        !_prazo.editada &&
        _prazo.data != contagem!.vencimento;
    final podeMudar = widget.aoDefinir != null;
    final quemDefiniu = quemFez(_prazo.definidoPor, widget.meuId);

    _Estilo? estiloDe(DateTime data) {
      if (_prazo.editada && data == _prazo.data) return estilos['definido'];
      final d = porData[data];
      if (d == null) return null;
      if (data == _calculada) {
        // com data definida, o vencimento calculado vira um dia contado
        return _prazo.editada ? estilos['contado'] : estilos['vencimento'];
      }
      return estilos[_chave(d)];
    }

    String rotuloDe(DateTime data) {
      if (_prazo.editada && data == _prazo.data) return 'prazo';
      final d = porData[data];
      if (d == null) return '';
      if (_prazo.editada && data == _calculada) return 'calc.';
      return switch (d.marca) {
        MarcaDia.contado => '${d.numero}º',
        MarcaDia.disponibilizacao => 'DJEN',
        MarcaDia.publicacao => 'pub.',
        MarcaDia.prorrogado => 'vence',
        MarcaDia.pulado => '',
      };
    }

    Widget legenda(String chave, String texto) {
      final e = estilos[chave]!;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: e.fundo,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: e.borda ?? e.fundo, width: 1.5),
            ),
          ),
          const SizedBox(width: 6),
          Text(texto, style: tema.textTheme.bodySmall),
        ],
      );
    }

    final escolhida = _escolhida;
    final subtitulo = _prazo.editada
        ? '${_prazo.rotulo} · prazo em ${dataCurta(_prazo.data)}, '
              'definido por $quemDefiniu'
        : '${_prazo.rotulo} · vence em ${dataCurta(_calculada)}';

    return Dialog(
      key: const Key('calendario-prazo'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Como contei', style: tema.textTheme.titleLarge),
                        Tooltip(
                          message: historicoDoPrazo(_prazo, widget.meuId),
                          child: Text(
                            subtitulo,
                            key: const Key('calendario-prazo-subtitulo'),
                            style: tema.textTheme.bodyMedium?.copyWith(
                              color: c.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (_prazo.confirmado)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                BolinhaConfirmado(
                                  contorno: c.surface,
                                  mensagem: historicoDoPrazo(
                                    _prazo,
                                    widget.meuId,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Confirmado por '
                                    '${quemFez(_prazo.confirmadoPor, widget.meuId)}',
                                    key: const Key(
                                      'calendario-prazo-confirmado',
                                    ),
                                    style: tema.textTheme.bodyMedium?.copyWith(
                                      color: corConfirmado,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('calendario-prazo-fechar'),
                    tooltip: 'Fechar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (podeMudar)
                      Text(
                        'Passe o mouse ou toque num dia para ver o que ele '
                        'é e, se quiser, definir como prazo.',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        if (contagem != null) ...[
                          legenda('djen', 'Saiu no DJEN'),
                          legenda('publicacao', 'Publicação'),
                          legenda('contado', 'Dia contado'),
                          legenda('fimDeSemana', 'Fim de semana'),
                          legenda('feriado', 'Feriado'),
                          legenda('recesso', 'Recesso'),
                          if (!_prazo.editada)
                            legenda('vencimento', 'Vencimento'),
                        ],
                        if (_prazo.editada)
                          legenda(
                            'definido',
                            'Prazo definido por $quemDefiniu',
                          ),
                      ],
                    ),
                    for (final m in meses)
                      _Mes(
                        mes: m,
                        inicio: ini,
                        destaque: _prazo.editada ? _prazo.data : _calculada,
                        escolhida: escolhida,
                        estilo: estiloDe,
                        rotulo: rotuloDe,
                        descricao: _descricao,
                        riscado: (d) =>
                            porData[d]?.marca == MarcaDia.pulado &&
                            !(_prazo.editada && d == _prazo.data),
                        aoTocar: (d) => setState(
                          () => _escolhida = d == _escolhida ? null : d,
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const Key('calendario-prazo-mais-mes'),
                        onPressed: () => setState(() => _mesesAMais++),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Mostrar mais um mês'),
                      ),
                    ),
                    if (contagem case final ct?) ...[
                      const SizedBox(height: 4),
                      for (final l in _resumo(ct))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('• $l', style: tema.textTheme.bodyMedium),
                        ),
                    ] else
                      Text(
                        'Não consegui refazer a contagem dia a dia deste '
                        'prazo. Confira no texto e, se precisar, toque na '
                        'data certa.',
                        style: tema.textTheme.bodyMedium,
                      ),
                    if (diferente)
                      Text(
                        'O servidor calculou ${dataCurta(_prazo.data)}; '
                        'confira as duas datas.',
                        style: tema.textTheme.bodyMedium?.copyWith(
                          color: c.error,
                        ),
                      ),
                    const SizedBox(height: 8),
                    if (_prazo.regra.isNotEmpty)
                      Text(
                        'Regra: ${_prazo.regra}.',
                        key: const Key('calendario-prazo-regra'),
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    Text(
                      podeMudar
                          ? 'Feriados municipais e suspensões do tribunal não '
                                'entram. Tem algum no meio? Toque na data '
                                'certa e defina como prazo.'
                          : 'Feriados municipais e suspensões do tribunal '
                                'não entram.',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (podeMudar || widget.aoConfirmar != null)
              _Acoes(
                prazo: _prazo,
                escolhida: escolhida,
                descricaoEscolhida: escolhida == null
                    ? null
                    : _descricao(escolhida),
                enviando: _enviando,
                calculada: _calculada,
                aoDefinir: podeMudar ? _definir : null,
                aoConfirmar: widget.aoConfirmar == null ? null : _confirmar,
              ),
          ],
        ),
      ),
    );
  }
}

/// Barra de baixo: o dia tocado com "Definir como prazo", voltar para a
/// calculada e o botão de confirmar.
class _Acoes extends StatelessWidget {
  const _Acoes({
    required this.prazo,
    required this.escolhida,
    required this.descricaoEscolhida,
    required this.enviando,
    required this.calculada,
    required this.aoDefinir,
    required this.aoConfirmar,
  });

  final PrazoPublicacao prazo;
  final DateTime? escolhida;
  final String? descricaoEscolhida;
  final bool enviando;
  final DateTime calculada;
  final Future<void> Function(DateTime? data)? aoDefinir;
  final Future<void> Function(bool confirmado)? aoConfirmar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = tema.colorScheme;
    final escolhida = this.escolhida;
    final jaEhOPrazo = escolhida != null && escolhida == prazo.data;
    return Container(
      key: const Key('calendario-prazo-acoes'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (descricaoEscolhida case final t?) ...[
            Text(
              t,
              key: const Key('calendario-dia-escolhido'),
              style: tema.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (aoDefinir != null && escolhida != null && !jaEhOPrazo)
                FilledButton.icon(
                  key: const Key('calendario-definir-prazo'),
                  onPressed: enviando
                      ? null
                      : () => aoDefinir!(
                          escolhida == calculada && prazo.editada
                              ? null
                              : escolhida,
                        ),
                  icon: const Icon(Icons.event_available, size: 18),
                  label: Text('Definir ${_diaMes(escolhida)} como prazo'),
                ),
              if (aoDefinir != null && prazo.editada && escolhida == null)
                OutlinedButton.icon(
                  key: const Key('calendario-voltar-calculada'),
                  onPressed: enviando ? null : () => aoDefinir!(null),
                  icon: const Icon(Icons.undo, size: 18),
                  label: Text(
                    'Voltar para a calculada (${_diaMes(calculada)})',
                  ),
                ),
              if (aoConfirmar != null && escolhida == null)
                BotaoConfirmarPrazo(
                  confirmado: prazo.confirmado,
                  enviando: enviando,
                  aoTocar: () => aoConfirmar!(!prazo.confirmado),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Botão de check: "Confirmar prazo" ou, já confirmado, "Prazo confirmado"
/// (tocar desfaz).
class BotaoConfirmarPrazo extends StatelessWidget {
  const BotaoConfirmarPrazo({
    super.key,
    required this.confirmado,
    required this.aoTocar,
    this.enviando = false,
    this.sobreCor = false,
  });

  final bool confirmado;
  final VoidCallback aoTocar;
  final bool enviando;

  /// Sobre o quadro colorido do estagiário (texto branco).
  final bool sobreCor;

  @override
  Widget build(BuildContext context) {
    final frente = sobreCor ? Colors.white : corConfirmado;
    if (confirmado) {
      return Tooltip(
        message: 'Tocar desfaz a confirmação',
        child: FilledButton.icon(
          key: const Key('prazo-desconfirmar'),
          style: FilledButton.styleFrom(
            backgroundColor: corConfirmado,
            foregroundColor: Colors.white,
            side: sobreCor
                ? const BorderSide(color: Colors.white, width: 1.5)
                : null,
          ),
          onPressed: enviando ? null : aoTocar,
          icon: const Icon(Icons.check_circle, size: 18),
          label: const Text('Prazo confirmado · desfazer'),
        ),
      );
    }
    return OutlinedButton.icon(
      key: const Key('prazo-confirmar'),
      style: OutlinedButton.styleFrom(
        foregroundColor: frente,
        side: BorderSide(color: frente, width: 1.5),
      ),
      onPressed: enviando ? null : aoTocar,
      icon: const Icon(Icons.check, size: 18),
      label: const Text('Confirmar prazo'),
    );
  }
}

class _Mes extends StatelessWidget {
  const _Mes({
    required this.mes,
    required this.inicio,
    required this.destaque,
    required this.escolhida,
    required this.estilo,
    required this.rotulo,
    required this.descricao,
    required this.riscado,
    required this.aoTocar,
  });

  final DateTime mes;

  /// Antes desta data (o dia em que saiu no DJEN) não dá para tocar.
  final DateTime inicio;

  /// Dia do prazo que está valendo (texto mais forte).
  final DateTime destaque;
  final DateTime? escolhida;
  final _Estilo? Function(DateTime) estilo;
  final String Function(DateTime) rotulo;
  final String Function(DateTime) descricao;

  /// Dia que não conta (fim de semana, feriado, recesso) aparece riscado.
  final bool Function(DateTime) riscado;
  final ValueChanged<DateTime> aoTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = tema.colorScheme;
    // Semana começa no domingo, como nos calendários brasileiros.
    final vazios = mes.weekday % 7;
    final total = DateTime(mes.year, mes.month + 1, 0).day;
    final celulas = <Widget>[
      for (var i = 0; i < vazios; i++) const SizedBox.shrink(),
      for (var dia = 1; dia <= total; dia++)
        _celula(context, DateTime(mes.year, mes.month, dia)),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              '${_meses[mes.month - 1]} de ${mes.year}',
              style: tema.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Row(
            children: [
              for (final s in ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
                Expanded(
                  child: Center(
                    child: Text(
                      s,
                      style: tema.textTheme.labelSmall?.copyWith(
                        color: c.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 1.2,
            children: celulas,
          ),
        ],
      ),
    );
  }

  Widget _celula(BuildContext context, DateTime data) {
    final tema = Theme.of(context);
    final c = tema.colorScheme;
    final e = estilo(data);
    final escolhido = data == escolhida;
    final antes = data.isBefore(inicio);
    final forte = data == destaque;
    final txt = rotulo(data);
    final corTexto =
        e?.texto ?? c.onSurface.withValues(alpha: antes ? 0.38 : 0.7);
    final conteudo = Container(
      key: Key('calendario-dia-${dataApi(data)}'),
      decoration: BoxDecoration(
        color: e?.fundo,
        borderRadius: BorderRadius.circular(8),
        border: escolhido
            ? Border.all(color: c.primary, width: 3)
            : e?.borda == null
            ? null
            : Border.all(color: e!.borda!, width: forte ? 2.5 : 1.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${data.day}',
            style: tema.textTheme.bodyMedium?.copyWith(
              color: corTexto,
              fontWeight: forte ? FontWeight.w800 : FontWeight.w600,
              height: 1.2,
              decoration: riscado(data) ? TextDecoration.lineThrough : null,
              decorationColor: corTexto,
            ),
          ),
          if (txt.isNotEmpty)
            Text(
              txt,
              maxLines: 1,
              style: tema.textTheme.labelSmall?.copyWith(
                color: corTexto,
                fontSize: 9,
                height: 1.1,
              ),
            ),
        ],
      ),
    );
    if (antes) return conteudo;
    final texto = descricao(data);
    // Com mouse, o motivo do dia aparece ao passar por cima; o toque (no
    // celular) continua mostrando o motivo na barra de baixo.
    return Semantics(
      button: true,
      selected: escolhido,
      label: texto,
      excludeSemantics: true,
      child: Tooltip(
        key: Key('calendario-dica-${dataApi(data)}'),
        message: texto,
        waitDuration: const Duration(milliseconds: 150),
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => aoTocar(data),
          child: conteudo,
        ),
      ),
    );
  }
}
