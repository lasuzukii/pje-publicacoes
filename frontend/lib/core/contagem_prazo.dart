import '../data/models/publicacao.dart';
import 'texto.dart';

// Contagem do prazo por tipo de processo. Mesma regra do servidor
// (backend/app/services/prazos.py; docs/API.md, "Contagem do prazo").

DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _mais(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Domingo de Páscoa (algoritmo de Meeus/Butcher).
DateTime pascoa(int ano) {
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

final _nacionaisCache = <int, Set<DateTime>>{};

/// Feriados nacionais (fixos, carnaval seg/ter, sexta-feira santa, Corpus
/// Christi e 20/11).
Set<DateTime> feriadosNacionais(int ano) =>
    _nacionaisCache.putIfAbsent(ano, () {
      final p = pascoa(ano);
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
        for (final n in [-48, -47, -2, 60]) _mais(p, n),
      };
    });

final _federaisCache = <int, Set<DateTime>>{};

/// Lei 5.010/1966, art. 62 (Justiça Federal e tribunais superiores): quarta
/// a sexta da Semana Santa, 11/8, 1/11, 2/11 e 8/12.
Set<DateTime> feriadosJusticaFederal(int ano) =>
    _federaisCache.putIfAbsent(ano, () {
      final p = pascoa(ano);
      return {
        _mais(p, -4),
        _mais(p, -3),
        _mais(p, -2),
        DateTime(ano, 8, 11),
        DateTime(ano, 11, 1),
        DateTime(ano, 11, 2),
        DateTime(ano, 12, 8),
      };
    });

/// Feriados estaduais por lei (sem os municipais).
const _estaduais = <String, List<(int, int)>>{
  'AC': [(1, 20), (1, 25), (6, 15), (8, 6), (9, 5), (11, 17)],
  'AL': [(6, 24), (6, 29), (9, 16)],
  'AP': [(3, 19), (7, 25)],
  'AM': [(9, 5)],
  'BA': [(7, 2)],
  'CE': [(3, 19), (3, 25)],
  'DF': [(11, 30)],
  'MA': [(7, 28)],
  'MS': [(10, 11)],
  'PA': [(8, 15)],
  'PB': [(8, 5)],
  'PE': [(3, 6), (6, 24)],
  'PI': [(3, 13), (10, 19)],
  'RJ': [(4, 23)],
  'RN': [(10, 3)],
  'RS': [(9, 20)],
  'RO': [(1, 4), (6, 18)],
  'RR': [(10, 5)],
  'SE': [(7, 8)],
  'SP': [(7, 9)],
  'TO': [(9, 8), (10, 5)],
};

final _estaduaisCache = <String, Set<DateTime>>{};

Set<DateTime> feriadosEstaduais(String uf, int ano) =>
    _estaduaisCache.putIfAbsent('$uf$ano', () {
      return {
        for (final (m, d) in _estaduais[uf] ?? const <(int, int)>[])
          DateTime(ano, m, d),
        if (uf == 'ES') _mais(pascoa(ano), 8), // Nossa Senhora da Penha
      };
    });

/// Suspensão dos prazos de 20/12 a 20/01, inclusive (CPC art. 220; CLT art.
/// 775-A; CPP art. 798-A).
bool emRecesso(DateTime d) =>
    (d.month == 12 && d.day >= 20) || (d.month == 1 && d.day <= 20);

const _ufPorTr = {
  1: 'AC', 2: 'AL', 3: 'AP', 4: 'AM', 5: 'BA', 6: 'CE', 7: 'DF', 8: 'ES', //
  9: 'GO', 10: 'MA', 11: 'MT', 12: 'MS', 13: 'MG', 14: 'PA', 15: 'PB',
  16: 'PR', 17: 'PE', 18: 'PI', 19: 'RJ', 20: 'RN', 21: 'RS', 22: 'RO',
  23: 'RR', 24: 'SC', 25: 'SE', 26: 'SP', 27: 'TO',
};
const _ufPorTrt = {
  1: 'RJ', 2: 'SP', 3: 'MG', 4: 'RS', 5: 'BA', 6: 'PE', 7: 'CE', 9: 'PR', //
  12: 'SC', 13: 'PB', 15: 'SP', 16: 'MA', 17: 'ES', 18: 'GO', 19: 'AL',
  20: 'SE', 21: 'RN', 22: 'PI', 23: 'MT', 24: 'MS',
};
final _ufs = _ufPorTr.values.toSet();

final _reCriminal = RegExp(
  r'criminal|penal|crime|habeas corpus|inquerito|flagrante|juri\b|prisao|'
  r'liberdade provisoria|termo circunstanciado|maria da penha|'
  r'violencia domestica|carta testemunhavel|medidas protetivas|'
  r'representacao criminal|queixa',
);
final _reMariaDaPenha = RegExp(
  r'maria da penha|violencia domestica|medidas protetivas',
);
final _reReuPreso = RegExp(
  r'reu preso|reus presos|acusado preso|preso preventivamente|custodiado|'
  r'encarcerado',
);
final _reFazenda = RegExp(
  r'^(a |o )?(uniao( federal)?|fazenda (nacional|publica|do estado|estadual|'
  r'municipal)|estado d[aeo] |municipio d|prefeitura (municipal )?d|'
  r'distrito federal\b|camara municipal|instituto nacional do seguro social|'
  r'inss\b|instituto brasileiro do meio ambiente|ibama\b|incra\b|'
  r'instituto nacional de colonizacao|agencia nacional|anatel\b|anvisa\b|'
  r'aneel\b|banco central do brasil|departamento nacional de infraestrutura|'
  r'dnit\b|departamento (estadual )?de transito|detran|'
  r'departamento de estradas|universidade federal|instituto federal|'
  r'fundacao nacional|funai\b|empresa brasileira de correios|ect\b|'
  r'autarquia|instituto de previdencia|procuradoria|advocacia[- ]geral|'
  r'fundo nacional de desenvolvimento da educacao|fnde\b|'
  r'comissao de valores mobiliarios|'
  r'conselho administrativo de defesa economica|cade\b)',
);
final _reMp = RegExp(r'^(o )?ministerio publico');
final _reDefensoria = RegExp(r'defensoria publica');
final _reEmDobro = RegExp(
  r'\d+\s*(?:\([^)]{1,20}\)\s*)?dias?(?: uteis| corridos)?,?\s*'
  r'(?:contados\s*)?em dobro|prazo (?:legal )?em dobro',
);

/// Como contar o prazo de um processo.
class TipoProcesso {
  const TipoProcesso({
    this.ramo = 'civel',
    this.juizado = '',
    this.uf = '',
    this.justicaFederal = false,
    this.semRecesso = false,
    this.emDobro = '',
  });

  /// civel, trabalhista, criminal, eleitoral ou militar.
  final String ramo;

  /// Vazio, civel, federal, fazenda ou criminal.
  final String juizado;
  final String uf;

  /// Feriados da Lei 5.010/66, art. 62.
  final bool justicaFederal;

  /// Réu preso ou Maria da Penha: corre de 20/12 a 20/01 (CPP art. 798-A).
  final bool semRecesso;

  /// Motivo do prazo em dobro; vazio quando é simples.
  final String emDobro;

  /// Dias corridos por lei: criminal (CPP art. 798), militar (CPPM) e
  /// eleitoral (Res. TSE 23.478, art. 7º).
  bool get corridos =>
      ramo == 'criminal' || ramo == 'militar' || ramo == 'eleitoral';

  TipoProcesso comDobro(String motivo) => TipoProcesso(
    ramo: ramo,
    juizado: juizado,
    uf: uf,
    justicaFederal: justicaFederal,
    semRecesso: semRecesso,
    emDobro: motivo,
  );

  @override
  String toString() =>
      'TipoProcesso($ramo, juizado: $juizado, uf: $uf, dobro: $emDobro)';
}

(int, int)? _segmento(String numero) {
  final d = somenteDigitos(numero);
  if (d.length != 20) return null;
  return (int.parse(d[13]), int.parse(d.substring(14, 16)));
}

String _uf(String tribunal, (int, int)? seg) {
  final t = tribunal.toUpperCase().replaceAll(RegExp(r'[- ]'), '');
  final tjm = RegExp(r'^TJM(SP|MG|RS)$').firstMatch(t);
  if (tjm != null) return tjm.group(1)!;
  if (t == 'TJDFT') return 'DF';
  if (t.startsWith('TJ') && _ufs.contains(t.substring(2))) {
    return t.substring(2);
  }
  if (t.startsWith('TRE') && _ufs.contains(t.substring(3))) {
    return t.substring(3);
  }
  final trt = RegExp(r'^TRT(\d{1,2})$').firstMatch(t);
  if (trt != null) return _ufPorTrt[int.parse(trt.group(1)!)] ?? '';
  if (seg != null) {
    final (j, tr) = seg;
    if (j == 6 || j == 8 || j == 9) return _ufPorTr[tr] ?? '';
    if (j == 5) return _ufPorTrt[tr] ?? '';
  }
  return '';
}

/// Ramo, juizado, UF e prazo em dobro pelos dados da publicação.
TipoProcesso tipoDoProcesso(Publicacao? p, [String texto = '']) {
  if (p == null) return const TipoProcesso();
  final tribunal = p.tribunal.toUpperCase();
  final seg = _segmento(
    p.numeroProcesso.isNotEmpty ? p.numeroProcesso : p.numeroProcessoMascara,
  );
  final classe = normalizar(p.classe).trim();
  final orgao = normalizar(p.orgao).trim();
  final t = normalizar(texto);
  final j = seg?.$1 ?? 0;

  final String ramo;
  if (tribunal.startsWith('TRT') || tribunal.startsWith('TST') || j == 5) {
    ramo = 'trabalhista';
  } else if (tribunal.startsWith('TRE') ||
      tribunal.startsWith('TSE') ||
      j == 6) {
    ramo = 'eleitoral';
  } else if (tribunal.startsWith('STM') ||
      RegExp(r'^TJM-?(SP|MG|RS)$').hasMatch(tribunal) ||
      j == 7 ||
      j == 9) {
    ramo = 'militar';
  } else if (_reCriminal.hasMatch(classe) ||
      (_reCriminal.hasMatch(orgao) &&
          !orgao.contains('civel') &&
          !classe.contains('civel'))) {
    ramo = 'criminal';
  } else {
    ramo = 'civel';
  }

  var juizado = '';
  if ((ramo == 'civel' || ramo == 'criminal') &&
      (classe.contains('juizado') ||
          orgao.contains('juizado') ||
          orgao.contains('turma recursal'))) {
    if (ramo == 'criminal') {
      juizado = 'criminal';
    } else if (classe.contains('fazenda') || orgao.contains('fazenda')) {
      juizado = 'fazenda';
    } else if (j == 4 || tribunal.startsWith('TRF')) {
      juizado = 'federal';
    } else {
      juizado = 'civel';
    }
  }

  final justicaFederal =
      j == 1 ||
      j == 3 ||
      j == 4 ||
      ['TRF', 'STJ', 'STF', 'TST', 'TSE', 'STM'].any(tribunal.startsWith);
  final semRecesso =
      (ramo == 'criminal' || ramo == 'militar') &&
      (_reMariaDaPenha.hasMatch(classe) ||
          _reMariaDaPenha.hasMatch(orgao) ||
          _reReuPreso.hasMatch(t));

  final nomes = [
    for (final d in p.destinatarios)
      if (normalizar(d.nome).trim() case final n when n.isNotEmpty) n,
  ];
  final advogados = [for (final a in p.advogados) normalizar(a.nome).trim()];
  final juizadoSemDobro = juizado == 'federal' || juizado == 'fazenda';
  var emDobro = '';
  if (nomes.isNotEmpty && nomes.every(_reFazenda.hasMatch)) {
    if (!juizadoSemDobro && (ramo == 'civel' || ramo == 'trabalhista')) {
      emDobro = ramo == 'trabalhista'
          ? 'Fazenda Pública (Decreto-Lei 779/1969 e CPC art. 183)'
          : 'Fazenda Pública (CPC art. 183)';
    }
  } else if (nomes.isNotEmpty && nomes.every(_reMp.hasMatch)) {
    if ((ramo == 'civel' || ramo == 'trabalhista') && !juizadoSemDobro) {
      emDobro = 'Ministério Público (CPC art. 180)';
    }
  } else if ([...nomes, ...advogados].any(_reDefensoria.hasMatch)) {
    if (juizado != 'federal' && ramo != 'eleitoral') {
      emDobro = 'Defensoria Pública (CPC art. 186; LC 80/1994)';
    }
  }
  return TipoProcesso(
    ramo: ramo,
    juizado: juizado,
    uf: _uf(tribunal, seg),
    justicaFederal: justicaFederal,
    semRecesso: semRecesso,
    emDobro: emDobro,
  );
}

/// Período eleitoral aproximado (anos pares, 15/8 a 19/12): prazos
/// contínuos, sem prorrogação.
bool _periodoEleitoral(DateTime d) =>
    d.year % 2 == 0 &&
    !d.isBefore(DateTime(d.year, 8, 15)) &&
    !d.isAfter(DateTime(d.year, 12, 19));

class _Calendario {
  const _Calendario(this.tipo);
  final TipoProcesso tipo;

  bool diaUtil(DateTime d) {
    final x = _dia(d);
    if (x.weekday == DateTime.saturday || x.weekday == DateTime.sunday) {
      return false;
    }
    if (feriadosNacionais(x.year).contains(x)) return false;
    if (tipo.justicaFederal && feriadosJusticaFederal(x.year).contains(x)) {
      return false;
    }
    return !(tipo.uf.isNotEmpty &&
        feriadosEstaduais(tipo.uf, x.year).contains(x));
  }

  bool suspenso(DateTime d) => emRecesso(d) && !tipo.semRecesso;

  bool conta(DateTime d) => diaUtil(d) && !suspenso(d);

  DateTime proximo(DateTime d, bool Function(DateTime) ok) {
    var x = _mais(d, 1);
    while (!ok(x)) {
      x = _mais(x, 1);
    }
    return x;
  }
}

/// Por que um dia não entrou na contagem.
enum MotivoPulo { fimDeSemana, feriado, recesso }

/// Papel de um dia na contagem do prazo.
enum MarcaDia {
  /// Dia em que saiu no DJEN.
  disponibilizacao,

  /// 1º dia útil seguinte: considera-se publicado (não conta).
  publicacao,

  /// Dia contado (com [DiaDaContagem.numero]).
  contado,

  /// Dia que não conta (fim de semana, feriado ou recesso).
  pulado,

  /// Prazo terminou em dia que não conta e foi para o próximo que conta.
  prorrogado,
}

/// Um dia da contagem, para mostrar no calendário.
class DiaDaContagem {
  const DiaDaContagem(this.data, this.marca, {this.numero = 0, this.motivo});
  final DateTime data;
  final MarcaDia marca;

  /// 1, 2, 3... nos dias contados.
  final int numero;

  /// Nos dias pulados (e em fim de semana/feriado antes da publicação).
  final MotivoPulo? motivo;
}

/// Contagem dia a dia, da disponibilização ao vencimento.
class ContagemPrazo {
  const ContagemPrazo(
    this.dias, {
    required this.total,
    required this.corridos,
    required this.tipo,
  });
  final List<DiaDaContagem> dias;

  /// Tipo de processo usado (para dar nome aos feriados).
  final TipoProcesso tipo;

  /// Quantidade de dias do prazo (já em dobro, se for o caso).
  final int total;
  final bool corridos;

  DateTime get disponibilizacao => dias.first.data;
  DateTime get publicacao =>
      dias.firstWhere((d) => d.marca == MarcaDia.publicacao).data;
  DateTime get vencimento => dias.last.data;
}

const _nomesFixos = {
  (1, 1): 'Confraternização Universal',
  (4, 21): 'Tiradentes',
  (5, 1): 'Dia do Trabalho',
  (9, 7): 'Independência',
  (10, 12): 'Nossa Senhora Aparecida',
  (11, 2): 'Finados',
  (11, 15): 'Proclamação da República',
  (11, 20): 'Consciência Negra',
  (12, 25): 'Natal',
};

/// Nome do feriado que não deixa [d] ser dia útil, ou null.
String? nomeDoFeriado(DateTime d, TipoProcesso tipo) {
  final x = _dia(d);
  if (feriadosNacionais(x.year).contains(x)) {
    final p = pascoa(x.year);
    final n = x.difference(p).inDays;
    return _nomesFixos[(x.month, x.day)] ??
        switch (n) {
          -48 || -47 => 'Carnaval',
          -2 => 'Sexta-feira Santa',
          60 => 'Corpus Christi',
          _ => 'Feriado nacional',
        };
  }
  if (tipo.justicaFederal && feriadosJusticaFederal(x.year).contains(x)) {
    return switch ((x.month, x.day)) {
      (8, 11) => 'Feriado da Justiça Federal (11/8)',
      (11, 1) => 'Todos os Santos (Justiça Federal)',
      (12, 8) => 'Dia da Justiça (Justiça Federal)',
      _ => 'Semana Santa (Justiça Federal)',
    };
  }
  if (tipo.uf.isNotEmpty && feriadosEstaduais(tipo.uf, x.year).contains(x)) {
    return 'Feriado estadual (${tipo.uf})';
  }
  return null;
}

/// Disponibilizado no DJEN -> publicação no 1º dia útil seguinte (Lei 11.419,
/// art. 4º, §3º); a contagem começa no 1º dia útil depois (§4º; CPC art. 224,
/// §3º). Dias úteis (CPC art. 219) ou corridos; 20/12 a 20/01 não conta; fim
/// em dia que não conta vai para o próximo que conta.
ContagemPrazo contarPrazo(
  DateTime disponibilizacao,
  int dias, {
  required bool corridos,
  TipoProcesso tipo = const TipoProcesso(),
}) {
  final cal = _Calendario(tipo);
  MotivoPulo motivo(DateTime d) {
    if (nomeDoFeriado(d, tipo) != null) return MotivoPulo.feriado;
    if (cal.suspenso(d)) return MotivoPulo.recesso;
    return MotivoPulo.fimDeSemana;
  }

  final lista = <DiaDaContagem>[
    DiaDaContagem(_dia(disponibilizacao), MarcaDia.disponibilizacao),
  ];
  void pular(DateTime d) =>
      lista.add(DiaDaContagem(d, MarcaDia.pulado, motivo: motivo(d)));
  void contar(DateTime d, int n) =>
      lista.add(DiaDaContagem(d, MarcaDia.contado, numero: n));

  var d = _mais(lista.first.data, 1);
  while (!cal.diaUtil(d)) {
    pular(d);
    d = _mais(d, 1);
  }
  lista.add(DiaDaContagem(d, MarcaDia.publicacao));
  ContagemPrazo fim() =>
      ContagemPrazo(lista, total: dias, corridos: corridos, tipo: tipo);

  if (tipo.ramo == 'eleitoral' && _periodoEleitoral(d)) {
    for (var i = 1; i <= dias; i++) {
      d = _mais(d, 1);
      contar(d, i);
    }
    return fim();
  }
  if (!corridos) {
    var n = 0;
    while (n < dias) {
      d = _mais(d, 1);
      if (cal.conta(d)) {
        contar(d, ++n);
      } else {
        pular(d);
      }
    }
    return fim();
  }
  // 1º dia útil (Súmula 310 STF)
  d = _mais(d, 1);
  while (!cal.conta(d)) {
    pular(d);
    d = _mais(d, 1);
  }
  var n = 1;
  contar(d, n);
  while (n < dias) {
    d = _mais(d, 1);
    if (cal.suspenso(d)) {
      pular(d);
    } else {
      contar(d, ++n);
    }
  }
  if (!cal.conta(d)) {
    d = _mais(d, 1);
    while (!cal.conta(d)) {
      pular(d);
      d = _mais(d, 1);
    }
    lista.add(DiaDaContagem(d, MarcaDia.prorrogado));
  }
  return fim();
}

/// Data final da contagem (veja [contarPrazo]).
DateTime dataFinal(
  DateTime disponibilizacao,
  int dias, {
  required bool corridos,
  TipoProcesso tipo = const TipoProcesso(),
}) => contarPrazo(
  disponibilizacao,
  dias,
  corridos: corridos,
  tipo: tipo,
).vencimento;

const _nomeRamo = {
  'civel': 'Cível',
  'trabalhista': 'Trabalhista',
  'criminal': 'Criminal',
  'eleitoral': 'Eleitoral',
  'militar': 'Militar',
};
const _nomeJuizado = {
  'civel': 'Juizado Especial Cível',
  'federal': 'Juizado Especial Federal',
  'fazenda': 'Juizado Especial da Fazenda Pública',
  'criminal': 'Juizado Especial Criminal',
};

/// Explicação curta da regra usada. Ex.: "Cível: dias úteis (CPC art. 219);
/// sem contar 20/12 a 20/01; feriados nacionais e de SP".
String regraDoPrazo(
  TipoProcesso tipo, {
  required bool corridos,
  bool eleitoralContinuo = false,
  bool horas = false,
}) {
  final nome = _nomeJuizado[tipo.juizado] ?? _nomeRamo[tipo.ramo]!;
  final partes = <String>[];
  if (eleitoralContinuo) {
    partes.add('dias corridos, contínuos no período eleitoral');
  } else if (horas) {
    partes.add('prazo em horas, arredondado para dias corridos');
  } else if (corridos) {
    final lei = const {
      'criminal': 'CPP art. 798',
      'militar': 'CPPM',
      'eleitoral': 'Res. TSE 23.478',
    }[tipo.ramo];
    partes.add(
      lei == null ? 'dias corridos, como diz o texto' : 'dias corridos ($lei)',
    );
  } else {
    final lei = tipo.ramo == 'trabalhista'
        ? 'CLT art. 775'
        : tipo.juizado.isNotEmpty
        ? 'Lei 9.099 art. 12-A'
        : 'CPC art. 219';
    partes.add('dias úteis ($lei)');
  }
  if (tipo.emDobro.isNotEmpty) partes.add('em dobro: ${tipo.emDobro}');
  if (!eleitoralContinuo) {
    partes.add(
      tipo.semRecesso
          ? 'conta de 20/12 a 20/01 (réu preso ou Maria da Penha)'
          : 'sem contar 20/12 a 20/01',
    );
  }
  partes.add(
    'feriados nacionais'
    '${tipo.uf.isNotEmpty ? ' e de ${tipo.uf}' : ''}'
    '${tipo.justicaFederal ? ' e da Justiça Federal' : ''}',
  );
  return '$nome: ${partes.join('; ')}';
}

/// Resultado da contagem.
class EstimativaPrazo {
  const EstimativaPrazo(this.data, this.regra, this.emDobro, this.contagem);
  final DateTime data;

  /// Dia a dia, para o calendário "Como contei".
  final ContagemPrazo contagem;
  final String regra;
  final bool emDobro;
}

/// [unidade]: '' (como manda a lei do processo), 'uteis', 'corridos' ou
/// 'horas' (como o texto diz).
EstimativaPrazo estimarData(
  DateTime disponibilizacao,
  int quantidade,
  String unidade,
  Publicacao? p,
  String texto,
) {
  var tipo = tipoDoProcesso(p, texto);
  if (tipo.emDobro.isEmpty && _reEmDobro.hasMatch(normalizar(texto))) {
    tipo = tipo.comDobro('o texto diz em dobro');
  }
  var dias = quantidade;
  final bool corridos;
  if (unidade == 'horas') {
    dias = quantidade <= 24 ? 1 : (quantidade + 23) ~/ 24;
    corridos = true;
  } else {
    corridos = unidade == 'corridos' || (unidade != 'uteis' && tipo.corridos);
  }
  final n = tipo.emDobro.isNotEmpty ? dias * 2 : dias;
  final contagem = contarPrazo(
    disponibilizacao,
    n,
    corridos: corridos,
    tipo: tipo,
  );
  final data = contagem.vencimento;
  final cal = _Calendario(tipo);
  final publicacao = cal.proximo(_dia(disponibilizacao), cal.diaUtil);
  final continuo = tipo.ramo == 'eleitoral' && _periodoEleitoral(publicacao);
  return EstimativaPrazo(
    data,
    regraDoPrazo(
      tipo,
      corridos: corridos,
      eleitoralContinuo: continuo,
      horas: unidade == 'horas',
    ),
    tipo.emDobro.isNotEmpty,
    contagem,
  );
}
