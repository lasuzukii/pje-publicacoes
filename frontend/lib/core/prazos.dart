import '../data/models/filtros.dart';
import '../data/models/publicacao.dart';
import 'texto.dart';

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
  'um': 1, 'dois': 2, 'tres': 3, 'quatro': 4, 'cinco': 5, 'seis': 6,
  'sete': 7, 'oito': 8, 'dez': 10, 'doze': 12, 'quinze': 15, 'vinte': 20,
  'trinta': 30, 'quarenta': 40, 'sessenta': 60, 'noventa': 90,
};

final _numero = '(\\d{1,3}|${_numerosPorExtenso.keys.join('|')})';

// Regras (o servidor usa as mesmas para o assunto do e-mail; ver docs/API.md).
// O texto é normalizado antes (sem acento, minúsculo).
final _reAudiencia = RegExp(
    r'audiencia[^.;]{0,120}?(\d{1,2})/(\d{1,2})/(\d{2,4})'
    r'(?:[^.;\d]{0,25}?(\d{1,2})\s*(?:h|:)\s*(\d{2})?)?');
final _rePrazo = RegExp(
    '(?:prazo\\s+(?:legal\\s+)?(?:de\\s+)?|no\\s+prazo\\s+de\\s+|em\\s+|dentro\\s+de\\s+)'
    '$_numero\\s*(?:\\([^)]{1,20}\\)\\s*)?dias?(\\s+uteis)?');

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

  final p = _rePrazo.firstMatch(t);
  if (p != null) {
    final bruto = p.group(1)!;
    final n = int.tryParse(bruto) ?? _numerosPorExtenso[bruto];
    if (n == null || n == 0 || n > 365) return null;
    final uteis = p.group(2) != null ? ' úteis' : '';
    return Destaque(
        TipoDestaque.prazo, 'Prazo: $n ${n == 1 ? 'dia' : 'dias'}$uteis');
  }
  return null;
}

/// Prazo com data, a partir do texto: audiência usa a data escrita; prazo em
/// dias é estimado (docs/API.md): publicação = 1º dia útil depois da
/// disponibilização; a contagem começa no dia útil seguinte; úteis pulam
/// sábado e domingo; feriados não entram. Sempre "confira no texto".
PrazoPublicacao? estimarPrazo(String texto, DateTime disponibilizacao) {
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
        tipo: 'audiencia', rotulo: d.rotulo, data: data, estimada: false);
  }
  final p = _rePrazo.firstMatch(t)!;
  final bruto = p.group(1)!;
  final n = int.tryParse(bruto) ?? _numerosPorExtenso[bruto]!;
  final uteis = p.group(2) != null;
  final base = DateTime(
      disponibilizacao.year, disponibilizacao.month, disponibilizacao.day);
  final publicacao = _proximoDiaUtil(base);
  final inicio = _proximoDiaUtil(publicacao);
  DateTime fim;
  if (uteis) {
    fim = inicio;
    for (var i = 1; i < n; i++) {
      fim = _proximoDiaUtil(fim);
    }
  } else {
    fim = DateTime(inicio.year, inicio.month, inicio.day + n - 1);
    if (!_diaUtil(fim)) fim = _proximoDiaUtil(fim);
  }
  return PrazoPublicacao(tipo: 'prazo', rotulo: d.rotulo, data: fim);
}

bool _diaUtil(DateTime d) =>
    d.weekday != DateTime.saturday && d.weekday != DateTime.sunday;

DateTime _proximoDiaUtil(DateTime d) {
  var x = DateTime(d.year, d.month, d.day + 1);
  while (!_diaUtil(x)) {
    x = DateTime(x.year, x.month, x.day + 1);
  }
  return x;
}

/// Prazo da publicação: o do servidor ou, se não veio, o estimado no app.
PrazoPublicacao? prazoDe(Publicacao p) =>
    p.prazo ?? estimarPrazo(p.texto, p.dataDisponibilizacao);

/// Ordena uma lista. Com [OrdemPublicacoes.prazo] ficam só as que têm prazo
/// ou audiência a partir de [hoje], da mais próxima para a mais distante.
List<Publicacao> ordenarLista(
    List<Publicacao> lista, OrdemPublicacoes ordem,
    {DateTime? hoje}) {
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
      final comPrazo = [
        for (final p in lista)
          if (prazoDe(p) case final pr? when !pr.data.isBefore(dia)) (p, pr)
      ]..sort((a, b) {
          final c = a.$2.data.compareTo(b.$2.data);
          return c != 0 ? c : porData(b.$1, a.$1);
        });
      return [for (final (p, _) in comPrazo) p];
  }
}
