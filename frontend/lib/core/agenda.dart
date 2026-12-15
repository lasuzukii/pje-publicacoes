import '../data/models/publicacao.dart';
import 'acao_prazo.dart';
import 'constantes.dart';
import 'formatos.dart';
import 'prazo_para.dart';

/// Link "Adicionar ao Google Agenda" (modelo de evento do Google Agenda).
///
/// Não usa a API do Google nem pede permissão de agenda: o link abre o
/// Google Agenda já preenchido e a pessoa confere e toca em Salvar na conta
/// dela. Nada sai do app além do que vai no próprio link.
///
/// Prazo vira evento de dia inteiro na data final (a corrigida pela pessoa,
/// se houver). Audiência com horário vira evento de 1 hora no horário de
/// Brasília; sem horário, dia inteiro.
Uri linkGoogleAgenda(Publicacao p, PrazoPublicacao pr) {
  final hora = pr.audiencia ? _horaDoRotulo(pr.rotulo) : null;
  final String datas;
  if (hora != null) {
    final inicio = DateTime(
      pr.data.year,
      pr.data.month,
      pr.data.day,
      hora.$1,
      hora.$2,
    );
    datas =
        '${_dataHora(inicio)}/'
        '${_dataHora(inicio.add(const Duration(hours: 1)))}';
  } else {
    // Dia inteiro: o fim é o dia seguinte (exclusivo), como o Google pede.
    final fim = DateTime(pr.data.year, pr.data.month, pr.data.day + 1);
    datas = '${_dia(pr.data)}/${_dia(fim)}';
  }

  return Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': tituloEventoAgenda(p, pr),
    'dates': datas,
    'details': detalhesEventoAgenda(p, pr),
    if (p.orgao.isNotEmpty) 'location': p.orgao,
    if (hora != null) 'ctz': 'America/Sao_Paulo',
  });
}

/// Título: a ação que o texto manda fazer e quem deve fazer, com o processo.
///
/// "Contestar – Réu Banco Exemplo S.A. (proc. 0001234-56.2026.8.26.0100)"
/// "Audiência – as partes (proc. 0001234-56.2026.8.26.0100)"
///
/// A ação sai de [acaoDoAto] e quem deve agir do mesmo "Para quem é" do
/// detalhe ([paraQuemEhOPrazo]). Sem ação no texto, fica "Prazo de 15 dias
/// úteis"; sem saber quem, fica só a ação.
String tituloEventoAgenda(Publicacao p, PrazoPublicacao pr) {
  final String oQue;
  if (pr.audiencia) {
    oQue = 'Audiência';
  } else {
    final acao = acaoDoAto(p);
    final dias = pr.rotulo.replaceFirst(RegExp(r'^Prazo:\s*'), '').trim();
    oQue = acao.isNotEmpty
        ? acao
        : dias.isEmpty
        ? 'Prazo'
        : 'Prazo de $dias';
  }
  final quem = quemNoTitulo(paraQuemEhOPrazo(p, const []));
  final processo = p.processo.trim();
  return [
    quem.isEmpty ? oQue : '$oQue – $quem',
    if (processo.isNotEmpty) '(proc. $processo)',
  ].join(' ');
}

/// Texto do evento: processo, tipo, partes, tribunal e o aviso de conferir.
String detalhesEventoAgenda(Publicacao p, PrazoPublicacao pr) {
  final linhas = <String>[
    if (p.processo.trim().isNotEmpty) 'Processo: ${p.processo.trim()}',
    if (p.classe.isNotEmpty) 'Classe: ${p.classe}',
    if (p.titulo.isNotEmpty) 'Tipo: ${p.titulo}',
    pr.rotulo,
  ];

  // Quem deve agir e de onde o app tirou isso (o título é uma leitura do
  // texto: o advogado confere aqui).
  final para = paraQuemEhOPrazo(p, const []);
  if (para.partes.isNotEmpty) {
    if (!para.indefinido) linhas.add('Quem deve agir: ${para.todas}');
    linhas.add(para.explicacao);
  }

  final partes = [
    for (final d in p.destinatarios.take(6))
      if (d.nome.trim().isNotEmpty)
        d.poloDescricao.isEmpty
            ? d.nome.trim()
            : '${d.nome.trim()} (${d.poloDescricao.toLowerCase()})',
  ];
  if (partes.isNotEmpty) {
    final mais = p.destinatarios.length > 6
        ? ' e mais ${p.destinatarios.length - 6}'
        : '';
    linhas.add('Partes: ${partes.join('; ')}$mais');
  }

  final onde = [p.tribunal, p.orgao].where((s) => s.isNotEmpty).join(' · ');
  if (onde.isNotEmpty) linhas.add('Tribunal: $onde');
  linhas.add(
    'Publicação disponibilizada em ${dataCurta(p.dataDisponibilizacao)}.',
  );

  if (!pr.audiencia) {
    linhas.add(
      pr.editada
          ? 'Prazo definido no app${pr.confirmado ? ' e confirmado' : ''}.'
          : pr.confirmado
          ? 'Prazo calculado e confirmado no app.'
          : 'Data final estimada pelo ${Constantes.nomeApp} (dias úteis, '
                'sem feriados locais). Confira no texto da publicação.',
    );
  }
  if (p.link.isNotEmpty) linhas.add('Ver no PJe: ${p.link}');
  return linhas.join('\n');
}

/// "Audiência: 20/01/2027 às 14h30" -> (14, 30).
(int, int)? _horaDoRotulo(String rotulo) {
  final m = RegExp(r'às (\d{1,2})h(\d{2})?').firstMatch(rotulo);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.tryParse(m.group(2) ?? '') ?? 0;
  if (h > 23 || min > 59) return null;
  return (h, min);
}

String _doisDigitos(int n) => n.toString().padLeft(2, '0');

String _dia(DateTime d) =>
    '${d.year}${_doisDigitos(d.month)}${_doisDigitos(d.day)}';

String _dataHora(DateTime d) =>
    '${_dia(d)}T${_doisDigitos(d.hour)}${_doisDigitos(d.minute)}00';
