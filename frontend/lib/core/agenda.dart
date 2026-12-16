import '../data/models/publicacao.dart';
import 'acao_prazo.dart';
import 'constantes.dart';
import 'dossie_processo.dart';
import 'formatos.dart';
import 'prazo_para.dart';
import 'texto.dart';

/// Link "Adicionar ao Google Agenda" (modelo de evento do Google Agenda).
///
/// Não usa a API do Google nem pede permissão de agenda: o link abre o
/// Google Agenda já preenchido e a pessoa confere e toca em Salvar na conta
/// dela. Nada sai do app além do que vai no próprio link.
///
/// Prazo vira evento de dia inteiro na data final (a corrigida pela pessoa,
/// se houver). Audiência com horário vira evento de 1 hora no horário de
/// Brasília; sem horário, dia inteiro.
Uri linkGoogleAgenda(
  Publicacao p,
  PrazoPublicacao pr, [
  ExtrasProcesso extras = const ExtrasProcesso(),
]) {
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
    'text': tituloEventoAgenda(p, pr, extras),
    'dates': datas,
    'details': detalhesEventoAgenda(p, pr, extras),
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
String tituloEventoAgenda(
  Publicacao p,
  PrazoPublicacao pr, [
  ExtrasProcesso extras = const ExtrasProcesso(),
]) {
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
  final quem = quemNoTitulo(paraQuemEhOPrazo(p, extras.monitorados));
  final processo = p.processo.trim();
  return [
    quem.isEmpty ? oQue : '$oQue – $quem',
    if (processo.isNotEmpty) '(proc. $processo)',
  ].join(' ');
}

/// Texto do evento, em blocos com um título em maiúsculas cada:
/// o prazo (ou a audiência), para quem é, como o app contou, o processo
/// (a mesma ficha do detalhe), as partes e o cliente, e o aviso de conferir.
/// [extras] traz situação, DataJud e cliente quando o detalhe já os tem.
String detalhesEventoAgenda(
  Publicacao p,
  PrazoPublicacao pr, [
  ExtrasProcesso extras = const ExtrasProcesso(),
]) {
  final blocos = <List<String>>[];

  // 1. O prazo ou a audiência.
  final acao = pr.audiencia ? '' : acaoDoAto(p);
  blocos.add([
    pr.audiencia ? 'AUDIÊNCIA' : 'PRAZO${acao.isEmpty ? '' : ' — $acao'}',
    pr.audiencia
        ? pr.rotulo.replaceFirst(RegExp(r'^Audiência:\s*'), '')
        : '${pr.rotulo.replaceFirst(RegExp(r'^Prazo:\s*'), '')} · '
              'vence em ${dataCurta(pr.data)}',
    if (!pr.audiencia && situacaoDoPrazo(pr).isNotEmpty) situacaoDoPrazo(pr),
  ]);

  // 2. Para quem é (só há prazo ou audiência aqui, então sempre cabe).
  final para = paraQuemEhOPrazo(p, extras.monitorados);
  if (para.partes.isNotEmpty) {
    blocos.add([
      'PARA QUEM É',
      para.indefinido ? PrazoPara.textoIndefinido : para.todas,
      para.explicacao,
    ]);
  }

  // 3. Como contei.
  final conta = pr.audiencia ? const <String>[] : comoContei(p, pr);
  if (conta.isNotEmpty) blocos.add(['COMO CONTEI', ...conta]);

  // 4. A ficha do processo.
  final ficha = secoesDaFicha(p, extras);
  blocos.add([
    'PROCESSO',
    if (p.titulo.isNotEmpty) 'Publicação: ${p.titulo}',
    for (final sec in ficha)
      if (sec.titulo != 'Últimos andamentos')
        for (final c in sec.campos) '${c.$1}: ${c.$2}',
  ]);
  for (final sec in ficha) {
    if (sec.titulo != 'Últimos andamentos') continue;
    blocos.add([
      'ÚLTIMOS ANDAMENTOS',
      for (final c in sec.campos.take(3))
        '${c.$1.isEmpty ? '' : '${c.$1} · '}${_curto(c.$2)}',
    ]);
  }

  // 5. Partes, advogados e cliente.
  final partes = [
    for (final d in p.destinatarios.take(6))
      if (d.nome.trim().isNotEmpty)
        d.poloDescricao.isEmpty
            ? d.nome.trim()
            : '${d.nome.trim()} (${d.poloDescricao.toLowerCase()})',
  ];
  final mais = p.destinatarios.length > 6
      ? ' e mais ${p.destinatarios.length - 6}'
      : '';
  blocos.add([
    'PARTES',
    if (extras.clientes.isNotEmpty)
      '${extras.clientes.length == 1 ? 'Cliente' : 'Clientes'}: '
          '${extras.clientes.join('; ')}',
    if (partes.isNotEmpty) '${partes.join('; ')}$mais',
    for (final a in p.advogados.take(4))
      'Advogado: ${nomeProprio(a.nome)}${a.oab.isEmpty ? '' : ' — ${a.oab}'}',
  ]);

  // 6. Origem.
  blocos.add([
    'Publicação disponibilizada em ${dataCurta(p.dataDisponibilizacao)}'
        '${p.tribunal.isEmpty ? '' : ' (${p.tribunal})'}.',
    if (p.link.isNotEmpty) 'Ver no PJe: ${p.link}',
    'Criado pelo ${Constantes.nomeApp}. Confira no texto da publicação.',
  ]);

  return [
    for (final b in blocos)
      if (b.length > 1 || b.first.contains(' '))
        b.where((l) => l.trim().isNotEmpty).join('\n'),
  ].join('\n\n');
}

String _curto(String s) =>
    s.length <= 80 ? s : '${s.substring(0, 79).trimRight()}…';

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
