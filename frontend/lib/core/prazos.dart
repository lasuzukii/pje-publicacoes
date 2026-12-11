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
  '$_numero\\s*(?:\\([^)]{1,20}\\)\\s*)?dias?(\\s+(?:uteis|corridos))?',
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
    if (n == null || n == 0 || n > 365) continue;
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
/// dias é estimado com a mesma regra do servidor (docs/API.md).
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
      tipo: 'audiencia',
      rotulo: d.rotulo,
      data: data,
      estimada: false,
    );
  }
  final m = RegExp(r'(\d+) dias?( corridos)?').firstMatch(d.rotulo)!;
  final fim = dataFinalEstimada(
    disponibilizacao,
    int.parse(m.group(1)!),
    uteis: m.group(2) == null,
  );
  return PrazoPublicacao(tipo: 'prazo', rotulo: d.rotulo, data: fim);
}

/// Estimativa no padrão do CPC, igual ao servidor: publicação = 1º dia útil
/// após a disponibilização; a contagem começa no 1º dia útil seguinte; dias
/// úteis por padrão (art. 219), corridos só quando o texto disser; o recesso
/// de 20/12 a 20/01 não conta (art. 220); fim em dia que não conta vai para o
/// próximo que conta. Feriados estaduais e municipais não entram.
DateTime dataFinalEstimada(
  DateTime disponibilizacao,
  int dias, {
  bool uteis = true,
}) {
  final publicacao = _proximo(_dia(disponibilizacao), diaUtil);
  if (uteis) {
    var d = publicacao;
    for (var i = 0; i < dias; i++) {
      d = _proximo(d, _conta);
    }
    return d;
  }
  var d = publicacao;
  var contados = 0;
  while (contados < dias) {
    d = _mais1(d);
    if (!emRecesso(d) && (contados > 0 || diaUtil(d))) contados++;
  }
  return _conta(d) ? d : _proximo(d, _conta);
}

DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _mais1(DateTime d) => DateTime(d.year, d.month, d.day + 1);

/// Domingo de Páscoa (algoritmo de Meeus/Butcher).
DateTime _pascoa(int ano) {
  final a = ano % 19, b = ano ~/ 100, c = ano % 100;
  final d = b ~/ 4, e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4, k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final x = h + l - 7 * m + 114;
  return DateTime(ano, x ~/ 31, x % 31 + 1);
}

final _feriadosCache = <int, Set<DateTime>>{};

/// Feriados nacionais (fixos, carnaval seg/ter, sexta-feira santa e Corpus
/// Christi). Estaduais e municipais não entram.
Set<DateTime> feriadosNacionais(int ano) => _feriadosCache.putIfAbsent(ano, () {
  final p = _pascoa(ano);
  const fixos = [
    (1, 1),
    (4, 21),
    (5, 1),
    (9, 7),
    (10, 12),
    (11, 2),
    (11, 15),
    (11, 20),
    (12, 25),
  ];
  return {
    for (final (m, d) in fixos) DateTime(ano, m, d),
    for (final n in [-48, -47, -2, 60]) DateTime(p.year, p.month, p.day + n),
  };
});

/// Suspensão dos prazos de 20/12 a 20/01, inclusive (CPC art. 220).
bool emRecesso(DateTime d) =>
    (d.month == 12 && d.day >= 20) || (d.month == 1 && d.day <= 20);

/// Segunda a sexta, fora dos feriados nacionais.
bool diaUtil(DateTime d) =>
    d.weekday != DateTime.saturday &&
    d.weekday != DateTime.sunday &&
    !feriadosNacionais(d.year).contains(_dia(d));

bool _conta(DateTime d) => diaUtil(d) && !emRecesso(d);

DateTime _proximo(DateTime d, bool Function(DateTime) ok) {
  var x = _mais1(d);
  while (!ok(x)) {
    x = _mais1(x);
  }
  return x;
}

/// Prazo da publicação: o do servidor ou, se não veio, o estimado no app.
PrazoPublicacao? prazoDe(Publicacao p) =>
    p.prazo ?? estimarPrazo(p.texto, p.dataDisponibilizacao);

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
