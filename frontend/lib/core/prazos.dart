import '../data/models/filtros.dart';
import '../data/models/publicacao.dart';
import 'contagem_prazo.dart';
import 'formatos.dart';
import 'texto.dart';

export 'contagem_prazo.dart' show emRecesso, feriadosNacionais, tipoDoProcesso;

/// O que o estagiário encontrou no texto: um prazo ou uma audiência.
enum TipoDestaque { prazo, audiencia }

/// Destaque achado no texto da publicação. Nunca é uma data de prazo
/// calculada: só repete o que o texto diz, para o advogado conferir.
class Destaque {
  const Destaque(this.tipo, this.rotulo);
  final TipoDestaque tipo;

  /// Ex.: "Prazo: 15 dias", "Prazo: 5 dias úteis", "Audiência: 20/01/2027 às 14h".
  final String rotulo;

  @override
  bool operator ==(Object other) =>
      other is Destaque && other.tipo == tipo && other.rotulo == rotulo;

  @override
  int get hashCode => Object.hash(tipo, rotulo);

  @override
  String toString() => 'Destaque($tipo, $rotulo)';
}

const _numerosPorExtenso = {
  'um': 1,
  'dois': 2,
  'tres': 3,
  'quatro': 4,
  'cinco': 5,
  'seis': 6,
  'sete': 7,
  'oito': 8,
  'dez': 10,
  'doze': 12,
  'quinze': 15,
  'vinte': 20,
  'trinta': 30,
  'quarenta': 40,
  'sessenta': 60,
  'noventa': 90,
};

final _numero = '(\\d{1,3}|${_numerosPorExtenso.keys.join('|')})';

// Regras (o servidor usa as mesmas para o assunto do e-mail; ver docs/API.md).
// O texto é normalizado antes (sem acento, minúsculo).
final _reAudiencia = RegExp(
  r'audiencia[^.;]{0,120}?(\d{1,2})/(\d{1,2})/(\d{2,4})'
  r'(?:[^.;\d]{0,25}?(\d{1,2})\s*(?:h|:)\s*(\d{2})?)?',
);
final _rePrazo = RegExp(
  '(?:prazo\\s+(?:legal\\s+)?(?:de\\s+)?|no\\s+prazo\\s+de\\s+|em\\s+|dentro\\s+de\\s+)'
  '$_numero\\s*(?:\\([^)]{1,20}\\)\\s*)?(?:dias?(\\s+(?:uteis|corridos))?|(horas))',
);

/// Procura no texto o primeiro destaque. Audiência tem prioridade sobre prazo.
Destaque? encontrarDestaque(String texto) {
  if (texto.isEmpty) return null;
  final t = normalizar(texto);

  final a = _reAudiencia.firstMatch(t);
  if (a != null) {
    final dia = a.group(1)!.padLeft(2, '0');
    final mes = a.group(2)!.padLeft(2, '0');
    var ano = a.group(3)!;
    if (ano.length == 2) ano = '20$ano';
    var rotulo = 'Audiência: $dia/$mes/$ano';
    final h = a.group(4);
    if (h != null && int.parse(h) <= 23) {
      final m = a.group(5);
      rotulo += ' às ${int.parse(h)}h${m == null || m == '00' ? '' : m}';
    }
    return Destaque(TipoDestaque.audiencia, rotulo);
  }

  for (final p in _rePrazo.allMatches(t)) {
    final bruto = p.group(1)!;
    final n = int.tryParse(bruto) ?? _numerosPorExtenso[bruto];
    if (n == null || n == 0) continue;
    if (p.group(3) != null) {
      if (n > 240) continue;
      return Destaque(
        TipoDestaque.prazo,
        'Prazo: $n ${n == 1 ? 'hora' : 'horas'}',
      );
    }
    if (n > 365) continue;
    final sufixo = switch (p.group(2)?.trim()) {
      'uteis' => ' úteis',
      'corridos' => ' corridos',
      _ => '',
    };
    return Destaque(
      TipoDestaque.prazo,
      'Prazo: $n ${n == 1 ? 'dia' : 'dias'}$sufixo',
    );
  }
  return null;
}

/// Prazo com data, a partir do texto: audiência usa a data escrita; prazo em
/// dias (ou horas) é estimado pela regra do tipo de processo, a mesma do
/// servidor (docs/API.md, "Contagem do prazo"). Sem [pub], regra cível.
PrazoPublicacao? estimarPrazo(
  String texto,
  DateTime disponibilizacao, {
  Publicacao? pub,
}) {
  final d = encontrarDestaque(texto);
  if (d == null) return null;
  final t = normalizar(texto);
  if (d.tipo == TipoDestaque.audiencia) {
    final a = _reAudiencia.firstMatch(t)!;
    var ano = int.parse(a.group(3)!);
    if (ano < 100) ano += 2000;
    final mes = int.parse(a.group(2)!);
    final dia = int.parse(a.group(1)!);
    if (mes < 1 || mes > 12 || dia < 1 || dia > 31) return null;
    final data = DateTime(ano, mes, dia);
    if (data.month != mes) return null;
    return PrazoPublicacao(
      tipo: 'audiencia',
      rotulo: d.rotulo,
      data: data,
      estimada: false,
    );
  }
  final m = RegExp(r'(\d+) (dias?|horas?)( úteis| corridos)?')
      .firstMatch(d.rotulo)!;
  final unidade = m.group(2)!.startsWith('hora')
      ? 'horas'
      : switch (m.group(3)) {
          ' úteis' => 'uteis',
          ' corridos' => 'corridos',
          _ => '',
        };
  final e = estimarData(
    disponibilizacao,
    int.parse(m.group(1)!),
    unidade,
    pub,
    texto,
  );
  return PrazoPublicacao(
    tipo: 'prazo',
    rotulo: d.rotulo,
    data: e.data,
    regra: e.regra,
    emDobro: e.emDobro,
  );
}

/// Contagem dia a dia do prazo [pr] da publicação (para o calendário "Como
/// contei"). Null em audiência ou quando o rótulo não diz quantos dias.
ContagemPrazo? contagemDoPrazo(Publicacao p, PrazoPublicacao pr) {
  if (pr.audiencia) return null;
  final m = RegExp(r'(\d+) (dias?|horas?)( úteis| corridos)?')
      .firstMatch(pr.rotulo);
  if (m == null) return null;
  final unidade = m.group(2)!.startsWith('hora')
      ? 'horas'
      : switch (m.group(3)) {
          ' úteis' => 'uteis',
          ' corridos' => 'corridos',
          _ => '',
        };
  return estimarData(
    p.dataDisponibilizacao,
    int.parse(m.group(1)!),
    unidade,
    p,
    p.texto,
  ).contagem;
}

/// Data final pela regra cível (CPC), ou pela do processo com [pub].
DateTime dataFinalEstimada(
  DateTime disponibilizacao,
  int dias, {
  bool uteis = true,
  Publicacao? pub,
}) => dataFinal(
  disponibilizacao,
  dias,
  corridos: !uteis,
  tipo: tipoDoProcesso(pub),
);

/// Prazo da publicação: o do servidor ou, se não veio, o estimado no app.
PrazoPublicacao? prazoDe(Publicacao p) =>
    p.prazo ?? estimarPrazo(p.texto, p.dataDisponibilizacao, pub: p);

/// Ordena uma lista. Com [OrdemPublicacoes.prazo] ficam só as que têm prazo
/// ou audiência a partir de [hoje], da mais próxima para a mais distante.
List<Publicacao> ordenarLista(
  List<Publicacao> lista,
  OrdemPublicacoes ordem, {
  DateTime? hoje,
}) {
  int porData(Publicacao a, Publicacao b) {
    final c = a.dataDisponibilizacao.compareTo(b.dataDisponibilizacao);
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  switch (ordem) {
    case OrdemPublicacoes.dataDesc:
      return [...lista]..sort((a, b) => porData(b, a));
    case OrdemPublicacoes.dataAsc:
      return [...lista]..sort(porData);
    case OrdemPublicacoes.prazo:
      final h = hoje ?? DateTime.now();
      final dia = DateTime(h.year, h.month, h.day);
      final comPrazo =
          [
            for (final p in lista)
              if (prazoDe(p) case final pr? when !pr.data.isBefore(dia))
                (p, pr),
          ]..sort((a, b) {
            final c = a.$2.data.compareTo(b.$2.data);
            return c != 0 ? c : porData(b.$1, a.$1);
          });
      return [for (final (p, _) in comPrazo) p];
  }
}

/// "você" quando [quem] é a pessoa da conta aberta ([meuId]) ou quando não
/// há login; senão o primeiro nome de quem fez.
String quemFez(AutorAnotacao? quem, String? meuId) {
  if (quem == null || quem.nome.trim().isEmpty) return 'você';
  if (meuId != null && quem.id == meuId) return 'você';
  if (meuId == null && quem.id.isEmpty) return 'você';
  return quem.nome.trim().split(RegExp(r'\s+')).first;
}

/// Quem definiu e quem confirmou o prazo, e quando (aparece ao passar o mouse
/// ou segurar o dedo). Vazio se ninguém mexeu.
String historicoDoPrazo(PrazoPublicacao pr, String? meuId) {
  String nome(AutorAnotacao? q) {
    final curto = quemFez(q, meuId);
    return curto == 'você' ? 'você' : q!.nome.trim();
  }

  String quando(DateTime? d) => d == null ? '' : ' em ${dataHora(d)}';
  return [
    if (pr.editada)
      'Prazo definido por ${nome(pr.definidoPor)}${quando(pr.definidoEm)}',
    if (pr.confirmado)
      'Confirmado por ${nome(pr.confirmadoPor)}${quando(pr.confirmadoEm)}',
  ].join('\n');
}
