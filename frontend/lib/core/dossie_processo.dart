/// Texto do processo que os PDFs e o evento do Google Agenda repetem do app:
/// a ficha (Identificação, Classificação, Onde está, Situação, DataJud), o
/// "Como contei" do prazo e o cliente. Uma fonte só, para os dois ficarem
/// iguais ao detalhe da publicação.
library;

import '../data/models/acompanhamento.dart';
import '../data/models/perfil.dart';
import '../data/models/processo_datajud.dart';
import '../data/models/publicacao.dart';
import 'contagem_prazo.dart';
import 'ficha_processo.dart';
import 'formatos.dart';
import 'prazos.dart';
import 'texto.dart';

/// O que o app sabe do processo além da publicação (carregado em segundo
/// plano no detalhe). Tudo opcional: sem internet ou sem DataJud, a ficha só
/// perde essas linhas.
class ExtrasProcesso {
  const ExtrasProcesso({
    this.situacao,
    this.datajud,
    this.clientes = const [],
    this.monitorados = const [],
  });

  final SituacaoProcesso? situacao;

  /// Só vale com `situacao == 'ok'`.
  final ProcessoDatajud? datajud;

  /// Clientes acompanhados que aparecem nesta publicação.
  final List<String> clientes;

  /// Advogados que o app acompanha (para o "Para quem é").
  final List<Perfil> monitorados;

  ProcessoDatajud? get datajudOk =>
      datajud != null && datajud!.ok ? datajud : null;
}

/// Uma faixa da ficha: título e pares (rótulo, valor); só entra o que tem
/// valor.
class SecaoFicha {
  const SecaoFicha(this.titulo, this.campos);
  final String titulo;
  final List<(String, String)> campos;
}

/// Quantos andamentos do DataJud entram nos textos.
const andamentosNoTexto = 4;

String _chave(String s) => normalizar(s).replaceAll(RegExp(r'\s+'), ' ').trim();

/// Faixas da ficha, na ordem do app: Identificação, Classificação, Onde está,
/// Situação e Últimos andamentos. Dados calculados no app levam "(estimado)".
List<SecaoFicha> secoesDaFicha(
  Publicacao p, [
  ExtrasProcesso x = const ExtrasProcesso(),
]) {
  final f = fichaDoProcesso(p);
  final d = x.datajudOk;
  final s = x.situacao;
  final orgaoAtual =
      d != null &&
          d.orgaoJulgador.isNotEmpty &&
          _chave(d.orgaoJulgador) != _chave(p.orgao) &&
          _chave(d.orgaoJulgador) != _chave(f.vara)
      ? d.orgaoJulgador
      : '';
  String est(String v) => v.isEmpty ? '' : '$v (estimado)';

  final secoes = [
    SecaoFicha('Identificação', [
      ('Nº do processo (CNJ)', p.processo.trim()),
      ('Tribunal', p.tribunal),
      if (d?.dataAjuizamento case final dist?)
        ('Distribuição', dataCurta(dist)),
      if (d != null && d.sigiloDescricao.isNotEmpty)
        ('Segurança', d.sigiloDescricao),
      if (d != null && d.sistema.isNotEmpty) ('Sistema', d.sistema),
    ]),
    SecaoFicha('Classificação', [
      ('Ação judicial', p.classe),
      if (d != null && d.assuntos.isNotEmpty)
        (
          d.assuntos.length == 1 ? 'Assunto' : 'Assuntos',
          d.assuntos.join('; '),
        ),
      ('Natureza jurídica', est(f.natureza)),
      ('Rito', est(f.rito)),
    ]),
    SecaoFicha('Onde está', [
      ('Fórum', f.forum),
      (f.rotuloVara, f.vara),
      ('Órgão julgador atual', orgaoAtual),
      d != null && d.grauDescricao.isNotEmpty
          ? ('Instância', d.grauDescricao)
          : ('Instância', est(f.instancia)),
    ]),
    if (s != null)
      SecaoFicha('Situação', [
        ('Status', s.status),
        ('Fase processual', s.fase),
        ('Decisão', s.decisao),
        if (s.encerramento case final e?) ('Encerramento', dataCurta(e)),
      ]),
    if (d != null && d.movimentos.isNotEmpty)
      SecaoFicha('Últimos andamentos', [
        for (final m in d.movimentos.take(andamentosNoTexto))
          (m.dataHora == null ? '' : dataCurta(m.dataHora!), m.descricao),
      ]),
  ];
  return [
    for (final sec in secoes)
      if (sec.campos.any((c) => c.$2.isNotEmpty))
        SecaoFicha(sec.titulo, [
          for (final c in sec.campos)
            if (c.$2.isNotEmpty) c,
        ]),
  ];
}

/// Rodapé da ficha: de onde vieram a situação e o DataJud.
String fonteDaFicha(ExtrasProcesso x) {
  final s = x.situacao;
  final partes = [
    if (x.datajudOk != null)
      'Distribuição, assuntos, segurança, instância e andamentos: DataJud '
          '(CNJ)${x.datajudOk!.consultadoEm == null ? '' : ', consultado em ${dataHora(x.datajudOk!.consultadoEm!)}'}.',
    if (s != null && !s.vazia && s.definidoEm != null)
      'Situação definida'
          '${s.definidoPor == null ? '' : ' por ${s.definidoPor!.nome}'}'
          ' em ${dataCurta(s.definidoEm!.toLocal())}.',
  ];
  return partes.join(' ');
}

/// "Como contei", em frases curtas (as mesmas ideias do calendário do app):
/// disponibilização, publicação, quantos dias e de que tipo, o que não
/// contou, vencimento e a correção da pessoa. Vazio em audiência ou quando o
/// rótulo não diz quantos dias.
List<String> comoContei(Publicacao p, PrazoPublicacao pr) {
  final c = contagemDoPrazo(p, pr);
  if (c == null) return const [];
  String dia(DateTime d) =>
      '${dataCurta(d)} (${dataLonga(d).split(',').first})';
  final pulados = <MotivoPulo, int>{};
  for (final d in c.dias) {
    if (d.marca == MarcaDia.pulado && d.motivo != null) {
      pulados[d.motivo!] = (pulados[d.motivo!] ?? 0) + 1;
    }
  }
  final nao = [
    if ((pulados[MotivoPulo.fimDeSemana] ?? 0) > 0)
      plural(
        pulados[MotivoPulo.fimDeSemana]!,
        'dia de fim de semana',
        'dias de fim de semana',
      ),
    if ((pulados[MotivoPulo.feriado] ?? 0) > 0)
      plural(pulados[MotivoPulo.feriado]!, 'feriado', 'feriados'),
    if ((pulados[MotivoPulo.recesso] ?? 0) > 0)
      plural(pulados[MotivoPulo.recesso]!, 'dia de recesso', 'dias de recesso'),
  ];
  final ultimo = c.dias.lastWhere(
    (d) => d.marca == MarcaDia.contado,
    orElse: () => c.dias.last,
  );
  return [
    'Disponibilizada no Diário em ${dia(c.disponibilizacao)}.',
    'Considerada publicada em ${dia(c.publicacao)}, o 1º dia útil seguinte.',
    'Prazo de ${c.total} ${c.corridos ? 'dias corridos' : 'dias úteis'}'
        '${pr.emDobro ? ' (em dobro)' : ''}, '
        'contado a partir do dia seguinte.',
    if (pr.regra.isNotEmpty) 'Regra usada: ${pr.regra}.',
    if (nao.isNotEmpty) 'Não contei: ${nao.join(', ')}.',
    if (c.dias.last.marca == MarcaDia.prorrogado)
      'O ${ultimo.numero}º dia caiu em ${dia(ultimo.data)}, que não é dia '
          'útil, então o prazo passou para ${dia(c.vencimento)}.'
    else
      '${pr.editada ? 'Pela minha conta, venceria' : 'Vence'} em '
          '${dia(c.vencimento)}.',
    if (pr.editada) 'Data final corrigida pela pessoa: ${dia(pr.data)}.',
  ];
}

/// Situação do prazo em uma frase: confirmado, corrigido ou só estimado.
String situacaoDoPrazo(PrazoPublicacao pr) {
  if (pr.audiencia) return '';
  if (pr.editada) {
    return 'Data final definida no app${pr.confirmado ? ' e confirmada' : ''}.';
  }
  return pr.confirmado
      ? 'Data final calculada e confirmada no app.'
      : 'Data final estimada pelo app (dias úteis, sem feriados locais): '
            'confira no texto da publicação.';
}
