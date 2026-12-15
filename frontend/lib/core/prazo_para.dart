import '../data/models/perfil.dart';
import '../data/models/publicacao.dart';
import 'texto.dart';

/// Uma parte intimada pela publicação, com o papel no processo.
class ParteIntimada {
  const ParteIntimada({
    required this.nome,
    required this.polo,
    required this.papel,
    this.provavelCliente = false,
  });

  final String nome;

  /// "A" ativo, "P" passivo ou vazio (como veio do Diário).
  final String polo;

  /// "Autor", "Réu", "Reclamante", "Executado"... Vazio sem polo.
  final String papel;

  /// Do lado do advogado monitorado (ver [paraQuemEhOPrazo]).
  final bool provavelCliente;

  /// "João da Silva (autor)".
  String get descricao =>
      papel.isEmpty ? nome : '$nome (${papel.toLowerCase()})';
}

/// Advogado intimado na publicação; [monitorado] quando é um dos advogados
/// que o app acompanha (o próprio ou do escritório).
class AdvogadoIntimado {
  const AdvogadoIntimado(this.advogado, {this.monitorado = false});
  final AdvogadoPublicacao advogado;
  final bool monitorado;
}

/// De onde saiu o "Para quem é" (ver [paraQuemEhOPrazo]).
enum OrigemPara {
  /// O texto diz quem deve agir ("manifeste-se a ré", "intime-se o autor").
  texto,

  /// O texto chama as duas partes ("intimem-se as partes", "P.R.I."): o
  /// prazo é dos dois lados.
  asDuasPartes,

  /// O texto não diz, mas o Diário só intimou um lado.
  diario,

  /// O texto não diz e o Diário intimou os dois lados (ou não diz o lado):
  /// não dá para saber de quem é o prazo.
  indefinido,
}

/// Para quem é o prazo, só com o que o Diário (DJEN) traz: o texto do ato,
/// os destinatários (nome e polo) e os advogados intimados.
///
/// O Diário costuma intimar todas as partes do processo, mesmo quando o ato
/// manda só uma delas agir. Por isso o app procura no texto quem deve agir
/// e, sem pista, diz que não dá para saber em vez de listar todo mundo como
/// se o prazo fosse de todos. O Diário também não diz qual advogado
/// representa qual parte: o "provável cliente" é uma suposição para conferir.
class PrazoPara {
  const PrazoPara({
    this.partes = const [],
    this.intimadas = const [],
    this.advogados = const [],
    this.ladosMisturados = false,
    this.origem = OrigemPara.diario,
    this.trecho = '',
  });

  /// As partes de quem é o prazo. Em [OrigemPara.indefinido], todas as
  /// intimadas (para conferir), e o cartão diz que não dá para saber.
  final List<ParteIntimada> partes;

  /// Todas as partes que o Diário intimou (destinatários).
  final List<ParteIntimada> intimadas;
  final List<AdvogadoIntimado> advogados;

  /// Partes dos dois lados e advogado monitorado intimado: não dá para
  /// saber qual é o cliente só pelo Diário.
  final bool ladosMisturados;

  final OrigemPara origem;

  /// O pedaço do texto que mostra quem deve agir ("manifeste-se a ré").
  /// Vazio sem pista no texto.
  final String trecho;

  bool get vazio => partes.isEmpty && advogados.isEmpty;

  /// Não dá para saber de quem é o prazo.
  bool get indefinido => origem == OrigemPara.indefinido;

  bool get temMonitorado => advogados.any((a) => a.monitorado);

  List<ParteIntimada> get provaveisClientes => [
    for (final x in partes)
      if (x.provavelCliente) x,
  ];

  /// Quantas partes aparecem antes do "+N" (o resto fica para expandir).
  static const limite = 3;

  /// Partes com os prováveis clientes primeiro (mesma ordem do Diário
  /// dentro de cada grupo).
  List<ParteIntimada> get ordenadas => [
    ...provaveisClientes,
    for (final x in partes)
      if (!x.provavelCliente) x,
  ];

  /// As partes que aparecem sem expandir (até [limite]).
  List<ParteIntimada> get primeiras => ordenadas.take(limite).toList();

  /// Quantas partes ficam escondidas atrás do "+N".
  int get escondidas => partes.length > limite ? partes.length - limite : 0;

  /// Linha curta para o cartão: até [limite] partes, separadas por vírgula,
  /// e "e +N" quando há mais. Sem saber de quem é, diz isso. Vazio sem
  /// partes.
  String get resumo {
    if (partes.isEmpty) return '';
    if (indefinido) return textoIndefinido;
    final texto = primeiras.map((x) => x.descricao).join(', ');
    return escondidas == 0 ? texto : '$texto e +$escondidas';
  }

  /// Todas as partes, separadas por vírgula (cartão expandido).
  String get todas => ordenadas.map((x) => x.descricao).join(', ');

  /// O que o cartão diz quando não dá para saber de quem é o prazo.
  static const textoIndefinido = 'o texto não diz qual parte deve agir';

  /// Uma linha explicando de onde saiu o "Para quem é" (detalhe).
  String get explicacao => switch (origem) {
    OrigemPara.texto => 'Pelo texto: “$trecho”.',
    OrigemPara.asDuasPartes =>
      trecho.isEmpty
          ? 'O texto intima as duas partes: o prazo é dos dois lados.'
          : 'O texto intima as duas partes (“$trecho”): '
                'o prazo é dos dois lados.',
    OrigemPara.diario =>
      'O texto não diz quem deve agir; o Diário intimou só '
          '${partes.length == 1 ? 'esta parte' : 'estas partes'}.',
    OrigemPara.indefinido =>
      'O texto não diz qual parte deve agir e o Diário intimou '
          '${partes.length == 1 ? 'esta parte' : 'todas estas'}. '
          'Confira no processo de quem é o prazo.',
  };
}

/// Nome do papel pelo polo e pela classe do processo (como os tribunais
/// chamam as partes). Sem polo, vazio.
String papelDaParte(String polo, {String classe = '', String tribunal = ''}) {
  if (polo != 'A' && polo != 'P') return '';
  final ativo = polo == 'A';
  final c = normalizar(classe);
  final (String a, String p) = switch (c) {
    _ when c.contains('mandado de seguranca') => ('Impetrante', 'Impetrado'),
    _ when c.contains('apelacao') => ('Apelante', 'Apelado'),
    _ when c.contains('agravo') => ('Agravante', 'Agravado'),
    _ when c.contains('embargos') => ('Embargante', 'Embargado'),
    _ when c.contains('recurso') => ('Recorrente', 'Recorrido'),
    _ when c.contains('execucao') || c.contains('cumprimento de sentenca') => (
      'Exequente',
      'Executado',
    ),
    _
        when c.contains('trabalhista') ||
            c.contains('reclamacao') ||
            tribunal.toUpperCase().startsWith('TRT') =>
      ('Reclamante', 'Reclamado'),
    _ => ('Autor', 'Réu'),
  };
  return ativo ? a : p;
}

/// O advogado da publicação é um dos [monitorados]? Pela OAB (número e, se
/// os dois têm, UF) ou, sem OAB, pelo nome.
bool advogadoMonitorado(AdvogadoPublicacao a, Iterable<Perfil> monitorados) {
  final numero = somenteDigitos(a.numeroOab).replaceFirst(RegExp('^0+'), '');
  final nome = normalizar(a.nome).trim();
  for (final p in monitorados) {
    final n = somenteDigitos(p.oabNumero).replaceFirst(RegExp('^0+'), '');
    if (numero.isNotEmpty && n.isNotEmpty) {
      final mesmaUf =
          a.ufOab.isEmpty ||
          p.oabUf.isEmpty ||
          a.ufOab.toUpperCase() == p.oabUf.toUpperCase();
      if (numero == n && mesmaUf) return true;
      continue;
    }
    final np = normalizar(p.nome).trim();
    if (nome.isNotEmpty && nome == np) return true;
  }
  return false;
}

// ------------------------------------------------------------ quem deve agir

/// O que o texto diz sobre quem deve agir.
class QuemDeveAgir {
  const QuemDeveAgir({
    this.polos = const {},
    this.nomes = const {},
    this.asDuasPartes = false,
    this.trecho = '',
  });

  /// "A" e/ou "P", pelos papéis citados ("a ré", "o exequente").
  final Set<String> polos;

  /// Nomes de partes citados (normalizados), como em "intime-se FULANO".
  final Set<String> nomes;

  /// "Intimem-se as partes", "ciência às partes", "P.R.I.".
  final bool asDuasPartes;

  /// O pedaço do texto com a pista (para mostrar ao advogado).
  final String trecho;

  bool get vazio => polos.isEmpty && nomes.isEmpty && !asDuasPartes;
}

/// Verbos e expressões que mandam alguém agir ou dão ciência.
final _ordem = RegExp(
  r'\b(intime se|intimem se|intime|intimem|intimacao d[oa]s?|'
  r'ficam? (o |a |os |as )?(\w+ ){0,2}intimad[oa]s?|'
  r'manifeste se|manifestem se|diga|digam|de se vista|vista|ciencia|'
  r'cite se|citem se|notifique se|notifiquem se|providencie|providenciem|'
  r'junte|juntem|comprove|comprovem|apresente|apresentem|recolha|recolham|'
  r'deposite|depositem|pague|paguem|efetue|efetuem|especifique|especifiquem|'
  r'emende|regularize|regularizem|cumpra|cumpram|informe|informem|'
  r'esclareca|esclarecam|impugne|contrarrazoe|responda|respondam|fale|falem|'
  r'pronuncie se|pronunciem se|devera|deverao|concedo|faculto)\b',
);

const _ativo =
    r'parte autora|partes autoras|parte requerente|parte exequente|'
    r'parte impetrante|parte reclamante|parte embargante|parte apelante|'
    r'parte agravante|parte recorrente|polo ativo|parte ativa|'
    r'autor|autora|autores|autoras|requerente|requerentes|reclamante|'
    r'reclamantes|exequente|exequentes|impetrante|impetrantes|apelante|'
    r'apelantes|agravante|agravantes|embargante|embargantes|recorrente|'
    r'recorrentes|demandante|demandantes|promovente|promoventes|querelante|'
    r'querelantes';

const _passivo =
    r'parte re|partes res|parte requerida|parte reclamada|parte executada|'
    r'parte impetrada|parte embargada|parte apelada|parte agravada|'
    r'parte recorrida|polo passivo|parte passiva|autoridade coatora|'
    r're|reu|reus|res|requerido|requerida|requeridos|requeridas|reclamado|'
    r'reclamada|reclamados|reclamadas|executado|executada|executados|'
    r'executadas|impetrado|impetrada|apelado|apelada|apelados|apeladas|'
    r'agravado|agravada|agravados|agravadas|embargado|embargada|embargados|'
    r'embargadas|recorrido|recorrida|recorridos|recorridas|demandado|'
    r'demandada|demandados|demandadas|promovido|promovida|querelado|'
    r'querelada|devedor|devedora|devedores';

final _papel = RegExp(
  '\\b($_ativo|$_passivo|ambas as partes|as partes|'
  'partes|litigantes)\\b',
);
final _ehAtivo = RegExp('^($_ativo)\$');
final _ehPassivo = RegExp('^($_passivo)\$');

/// Papéis do processo de origem (autor/réu), que no recurso podem estar
/// de qualquer lado.
final _papelDeOrigem = RegExp(
  r'^(parte autora|partes autoras|parte re|partes res|autor|autora|autores|'
  r'autoras|re|reu|reus|res|requerente|requerentes|requerido|requerida|'
  r'requeridos|requeridas|parte requerente|parte requerida|demandante|'
  r'demandantes|demandado|demandada|demandados|demandadas)$',
);

/// "Ao autor para réplica", "à parte ré, para...", "o réu deverá".
final _aoPapelPara = RegExp(
  '\\b(ao|aos|a|as|o|os) ($_ativo|$_passivo)( querendo)? '
  '(para|devera|deverao|deve|devem)\\b',
);

/// Entre dois papéis da mesma ordem: "o autor e o réu".
final _eOutro = RegExp(r'^(e( (o|a|os|as|ao|aos))?)?$');

/// "Publique-se. Registre-se. Intimem-se." e "P.R.I." ao fim da sentença.
final _pri = RegExp(r'(^| )(p r i( c)?|intimem se|intimem se as partes)$');

/// Quebra o texto em frases (ponto seguido de maiúscula, ponto e vírgula ou
/// quebra de linha). "S.A. para" e "fls. 120" não quebram.
final _fimDeFrase = RegExp(r'(?<=[.!?;])\s+(?=[A-ZÀ-Ý])|;|\n');

/// Minúsculas, sem acento, sem pontuação e com um espaço entre palavras.
String _limpo(String s) =>
    normalizar(s).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

bool _recursal(String classe) {
  final c = normalizar(classe);
  return c.contains('apelacao') ||
      c.contains('agravo') ||
      c.contains('recurso') ||
      c.contains('embargos') ||
      c.contains('remessa');
}

/// Lê no [texto] quem o ato manda agir. [nomes] são os destinatários (para
/// achar "intime-se FULANO"). Em classes de recurso, "autor" e "réu" não
/// dizem o lado (o autor pode ser o apelado), então só valem apelante,
/// agravado etc.
QuemDeveAgir quemDeveAgir(
  String texto, {
  Iterable<String> nomes = const [],
  String classe = '',
}) {
  if (texto.trim().isEmpty) return const QuemDeveAgir();
  final recursal = _recursal(classe);
  final nomesLimpos = {
    for (final n in nomes)
      if (_limpo(n).split(' ').length >= 2) _limpo(n),
  };
  final polos = <String>{};
  final achados = <String>{};
  final trechos = <String>[];
  var asDuas = false;
  String trechoDuas = '';

  for (final frase in texto.split(_fimDeFrase)) {
    final f = _limpo(frase);
    if (f.isEmpty) continue;
    final curta = frase.trim().replaceAll(RegExp(r'\s+'), ' ');
    var achou = false;

    void anotar(String papel) {
      if (_ehAtivo.hasMatch(papel)) {
        if (recursal && _papelDeOrigem.hasMatch(papel)) return;
        polos.add('A');
        achou = true;
      } else if (_ehPassivo.hasMatch(papel)) {
        if (recursal && _papelDeOrigem.hasMatch(papel)) return;
        polos.add('P');
        achou = true;
      }
    }

    // "Ao autor para réplica."
    for (final m in _aoPapelPara.allMatches(f)) {
      anotar(m.group(2)!);
    }

    for (final m in _ordem.allMatches(f)) {
      final verbo = m.group(1)!;
      // "Concedo os benefícios da justiça gratuita ao autor" não é prazo.
      if ((verbo == 'concedo' || verbo == 'faculto') && !f.contains('prazo')) {
        continue;
      }
      // O próprio verbo ("ficam as partes intimadas") e até 12 palavras
      // depois dele: o primeiro papel ou nome citado ("o autor e o réu"
      // conta os dois).
      final depois = [
        verbo,
        ...f.substring(m.end).trim().split(' ').take(12),
      ].join(' ');
      for (final n in nomesLimpos) {
        if (' $depois '.contains(' $n ')) {
          achados.add(n);
          achou = true;
        }
      }
      int? fimAnterior;
      for (final p in _papel.allMatches(depois)) {
        final papel = p.group(1)!;
        final antes = depois.substring(0, p.start).trim();
        if (fimAnterior != null &&
            !_eOutro.hasMatch(depois.substring(fimAnterior, p.start).trim())) {
          break;
        }
        // "apresentada pela ré", "em face do réu": não é quem deve agir.
        if (RegExp(r'\b(pel[oa]s?|contra|face d[oa]s?)$').hasMatch(antes)) {
          if (fimAnterior != null) break;
          continue;
        }
        if (papel == 'partes' ||
            papel == 'as partes' ||
            papel == 'ambas as partes' ||
            papel == 'litigantes') {
          asDuas = true;
          if (trechoDuas.isEmpty) trechoDuas = _resumir(curta);
        } else {
          anotar(papel);
        }
        fimAnterior = p.end;
      }
    }

    if (_pri.hasMatch(f) && !achou) {
      asDuas = true;
      if (trechoDuas.isEmpty) trechoDuas = _resumir(curta);
    }
    if (achou) trechos.add(_resumir(curta));
  }

  // Papel ou nome citado vale mais que "as partes" genérico.
  if (polos.isNotEmpty || achados.isNotEmpty) {
    return QuemDeveAgir(
      polos: polos,
      nomes: achados,
      asDuasPartes: polos.length > 1,
      trecho: trechos.take(2).join(' … '),
    );
  }
  return QuemDeveAgir(asDuasPartes: asDuas, trecho: asDuas ? trechoDuas : '');
}

String _resumir(String frase) {
  final f = frase.replaceAll(RegExp(r'[.;]+$'), '');
  return f.length <= 120 ? f : '${f.substring(0, 117).trimRight()}…';
}

/// Monta o [PrazoPara] da publicação. [monitorados] são os advogados que o
/// app acompanha (o perfil aberto e os do escritório).
///
/// Regra (nesta ordem):
/// 1. O texto cita partes pelo nome depois de "intime-se", "manifeste-se"
///    etc.: o prazo é delas.
/// 2. O texto cita um papel ("a ré", "o exequente"): o prazo é das partes
///    intimadas desse lado. Os dois lados citados: dos dois.
/// 3. O texto chama "as partes" ou termina em "Intimem-se"/"P.R.I.": dos dois
///    lados.
/// 4. O texto não diz, mas o Diário só intimou um lado: desse lado.
/// 5. Senão, não dá para saber ([OrigemPara.indefinido]).
///
/// Provável cliente: com um advogado monitorado entre os intimados, as
/// partes intimadas são do lado dele quando estão todas no mesmo polo (ou
/// quando é uma parte só). Com partes dos dois lados, ninguém é marcado.
PrazoPara paraQuemEhOPrazo(Publicacao p, Iterable<Perfil> monitorados) {
  final advogados = [
    for (final a in p.advogados)
      AdvogadoIntimado(a, monitorado: advogadoMonitorado(a, monitorados)),
  ];
  final temMonitorado = advogados.any((a) => a.monitorado);
  final destinatarios = [
    for (final d in p.destinatarios)
      if (d.nome.trim().isNotEmpty) d,
  ];
  final polos = {
    for (final d in destinatarios)
      if (d.polo.isNotEmpty) d.polo,
  };
  final semPolo = destinatarios.any((d) => d.polo.isEmpty);
  final misturados = polos.length > 1;
  final marcar = temMonitorado && !misturados && destinatarios.isNotEmpty;
  final intimadas = [
    for (final d in destinatarios)
      ParteIntimada(
        nome: d.nome,
        polo: d.polo,
        papel: papelDaParte(d.polo, classe: p.classe, tribunal: p.tribunal),
        provavelCliente: marcar,
      ),
  ];
  PrazoPara montar(
    List<ParteIntimada> partes,
    OrigemPara origem, [
    String trecho = '',
  ]) => PrazoPara(
    partes: partes,
    intimadas: intimadas,
    advogados: advogados,
    ladosMisturados: temMonitorado && misturados,
    origem: origem,
    trecho: trecho,
  );

  if (intimadas.isEmpty) return montar(const [], OrigemPara.diario);
  final umLado = intimadas.length == 1 || (polos.length == 1 && !semPolo);

  final q = quemDeveAgir(
    p.texto,
    nomes: destinatarios.map((d) => d.nome),
    classe: p.classe,
  );
  // 1 e 2: nome ou papel citado, entre as partes intimadas.
  if (q.nomes.isNotEmpty || q.polos.isNotEmpty) {
    final escolhidas = [
      for (final x in intimadas)
        if (q.nomes.contains(_limpo(x.nome)) || q.polos.contains(x.polo)) x,
    ];
    if (escolhidas.isNotEmpty) {
      return montar(escolhidas, OrigemPara.texto, q.trecho);
    }
  }
  // 3: as duas partes.
  if (q.asDuasPartes) {
    return montar(intimadas, OrigemPara.asDuasPartes, q.trecho);
  }
  // 4: o Diário só intimou um lado.
  if (umLado) return montar(intimadas, OrigemPara.diario);
  // 5: não dá para saber.
  return montar(intimadas, OrigemPara.indefinido);
}
