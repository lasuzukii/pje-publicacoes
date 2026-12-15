import 'package:material_ui/material_ui.dart';

import '../../core/contagem_prazo.dart';
import '../../core/formatos.dart';
import '../../data/models/publicacao.dart';

// Calendário "Como contei": abre por cima do detalhe e mostra, dia a dia,
// como o prazo foi contado (DJEN, publicação, dias contados, dias pulados e
// vencimento).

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

/// Abre o calendário da contagem por cima da tela.
Future<void> mostrarCalendarioDoPrazo(
  BuildContext context, {
  required PrazoPublicacao prazo,
  required ContagemPrazo contagem,
}) => showDialog<void>(
  context: context,
  builder: (_) => CalendarioDoPrazo(prazo: prazo, contagem: contagem),
);

/// Cores de cada tipo de dia, iguais no calendário e na legenda.
class _Estilo {
  const _Estilo(this.fundo, this.texto, {this.borda});
  final Color fundo;
  final Color texto;
  final Color? borda;
}

class CalendarioDoPrazo extends StatelessWidget {
  const CalendarioDoPrazo({
    super.key,
    required this.prazo,
    required this.contagem,
  });

  final PrazoPublicacao prazo;
  final ContagemPrazo contagem;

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

  String _descricao(DiaDaContagem d) {
    final base = _comSemana(d.data);
    final venc = d.data == contagem.vencimento;
    return switch (d.marca) {
      MarcaDia.disponibilizacao => '$base: saiu no DJEN',
      MarcaDia.publicacao => '$base: considera-se publicado (não conta)',
      MarcaDia.contado =>
        '$base: ${d.numero}º dia${venc ? ' (vencimento)' : ''}',
      MarcaDia.prorrogado =>
        '$base: vencimento (passou para o próximo dia útil)',
      MarcaDia.pulado => '$base: não conta (${_motivo(d)})',
    };
  }

  String _motivo(DiaDaContagem d) => switch (d.motivo) {
    MotivoPulo.feriado => nomeDoFeriado(d.data, contagem.tipo) ?? 'feriado',
    MotivoPulo.recesso => 'recesso de 20/12 a 20/01',
    _ => 'fim de semana',
  };

  List<String> _resumo() {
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
        '${prazo.emDobro ? ' (prazo em dobro)' : ''}.',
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
      linhas.add('Vence em ${_comSemana(contagem.vencimento)}.');
    }
    return linhas;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = tema.colorScheme;
    final estilos = _estilos(c, tema.brightness == Brightness.dark);
    final porData = {for (final d in contagem.dias) d.data: d};
    final ini = contagem.disponibilizacao;
    final fim = contagem.vencimento;
    final meses = <DateTime>[
      for (
        var m = DateTime(ini.year, ini.month);
        !m.isAfter(DateTime(fim.year, fim.month));
        m = DateTime(m.year, m.month + 1)
      )
        m,
    ];
    final diferente = !prazo.editada && prazo.data != contagem.vencimento;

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
                        Text(
                          '${prazo.rotulo} · vence em '
                          '${dataCurta(contagem.vencimento)}',
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: c.onSurfaceVariant,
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
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        legenda('djen', 'Saiu no DJEN'),
                        legenda('publicacao', 'Publicação'),
                        legenda('contado', 'Dia contado'),
                        legenda('fimDeSemana', 'Fim de semana'),
                        legenda('feriado', 'Feriado'),
                        legenda('recesso', 'Recesso'),
                        legenda('vencimento', 'Vencimento'),
                      ],
                    ),
                    for (final m in meses)
                      _Mes(
                        mes: m,
                        porData: porData,
                        vencimento: fim,
                        estilo: (d) => d.data == fim
                            ? estilos['vencimento']!
                            : estilos[_chave(d)]!,
                        descricao: _descricao,
                      ),
                    const SizedBox(height: 12),
                    for (final l in _resumo())
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $l', style: tema.textTheme.bodyMedium),
                      ),
                    if (diferente)
                      Text(
                        'O servidor calculou ${dataCurta(prazo.data)}; '
                        'confira as duas datas.',
                        style: tema.textTheme.bodyMedium?.copyWith(
                          color: c.error,
                        ),
                      ),
                    const SizedBox(height: 8),
                    if (prazo.regra.isNotEmpty)
                      Text(
                        'Regra: ${prazo.regra}.',
                        key: const Key('calendario-prazo-regra'),
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    Text(
                      'Feriados municipais e suspensões do tribunal não '
                      'entram. Tem algum no meio? Edite a data final.',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Mes extends StatelessWidget {
  const _Mes({
    required this.mes,
    required this.porData,
    required this.vencimento,
    required this.estilo,
    required this.descricao,
  });

  final DateTime mes;
  final Map<DateTime, DiaDaContagem> porData;
  final DateTime vencimento;
  final _Estilo Function(DiaDaContagem) estilo;
  final String Function(DiaDaContagem) descricao;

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
    final d = porData[data];
    if (d == null) {
      return Center(
        child: Text(
          '${data.day}',
          style: tema.textTheme.bodySmall?.copyWith(
            color: tema.colorScheme.onSurface.withValues(alpha: 0.38),
          ),
        ),
      );
    }
    final e = estilo(d);
    final venc = data == vencimento;
    final pulado = d.marca == MarcaDia.pulado;
    final rotulo = switch (d.marca) {
      MarcaDia.contado => '${d.numero}º',
      MarcaDia.disponibilizacao => 'DJEN',
      MarcaDia.publicacao => 'pub.',
      MarcaDia.prorrogado => 'vence',
      MarcaDia.pulado => '',
    };
    return Tooltip(
      message: descricao(d),
      triggerMode: TooltipTriggerMode.tap,
      child: Semantics(
        label: descricao(d),
        child: Container(
          key: Key('calendario-dia-${dataApi(data)}'),
          decoration: BoxDecoration(
            color: e.fundo,
            borderRadius: BorderRadius.circular(8),
            border: e.borda == null
                ? null
                : Border.all(color: e.borda!, width: 1.5),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${data.day}',
                style: tema.textTheme.bodyMedium?.copyWith(
                  color: e.texto,
                  fontWeight: venc ? FontWeight.w800 : FontWeight.w600,
                  decoration: pulado ? TextDecoration.lineThrough : null,
                  decorationColor: e.texto,
                ),
              ),
              if (rotulo.isNotEmpty)
                Text(
                  rotulo,
                  maxLines: 1,
                  style: tema.textTheme.labelSmall?.copyWith(
                    color: e.texto,
                    fontSize: 9,
                    height: 1.1,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
