const _comAcento = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
const _semAcento = 'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN';

/// Remove acentos e passa para minúsculas, para comparar textos.
String normalizar(String texto) {
  final buffer = StringBuffer();
  for (final rune in texto.runes) {
    final c = String.fromCharCode(rune);
    final i = _comAcento.indexOf(c);
    buffer.write(i >= 0 ? _semAcento[i] : c);
  }
  return buffer.toString().toLowerCase();
}

/// Só os dígitos de um texto (ex.: número de processo com pontuação).
String somenteDigitos(String texto) => texto.replaceAll(RegExp(r'\D'), '');

/// Formata 20 dígitos no padrão CNJ: 0000000-00.0000.0.00.0000.
String mascaraProcesso(String numero) {
  final d = somenteDigitos(numero);
  if (d.length != 20) return numero;
  return '${d.substring(0, 7)}-${d.substring(7, 9)}.${d.substring(9, 13)}.'
      '${d.substring(13, 14)}.${d.substring(14, 16)}.${d.substring(16)}';
}

const _minusculas = {
  'da',
  'de',
  'do',
  'das',
  'dos',
  'e',
  'di',
  'du',
  'van',
  'von',
};

/// "JOÃO DA SILVA" → "João da Silva". Nomes já em grafia mista ficam como estão.
String nomeProprio(String nome) {
  final t = nome.trim();
  if (t.isEmpty || t != t.toUpperCase()) return t;
  final palavras = t.toLowerCase().split(RegExp(r'\s+'));
  return [
    for (var i = 0; i < palavras.length; i++)
      if (RegExp(r'^([a-z]\.)+[a-z]?\.?$').hasMatch(palavras[i]))
        palavras[i]
            .toUpperCase() // S.A., S.A
      else if (i > 0 && _minusculas.contains(palavras[i]))
        palavras[i]
      else
        _capitalizar(palavras[i]),
  ].join(' ');
}

String _capitalizar(String p) {
  if (p.isEmpty) return p;
  // "d'ávila", "silva-santos"
  return p.splitMapJoin(
    RegExp(r"[-']"),
    onNonMatch: (s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1),
  );
}

/// Um parágrafo do texto da publicação, pronto para mostrar.
class Paragrafo {
  const Paragrafo(this.texto, {this.titulo = false, this.item = false});
  final String texto;

  /// Linha curta toda em maiúsculas ("DESPACHO", "DECISÃO"): vai em negrito.
  final bool titulo;

  /// Começa com numeração ("1.", "I -", "a)"): sem recuo de primeira linha.
  final bool item;
}

final _reItem = RegExp(r'^(\d{1,3}[.)\-–]|[IVXLC]{1,6}\s*[.)\-–]|[a-z]\))\s');
const _aberturas = [
  'Intime-se',
  'Intimem-se',
  'Cumpra-se',
  'Publique-se',
  'Cite-se',
  'Ante o exposto',
  'Diante do exposto',
  'Pelo exposto',
  'Isto posto',
  'Isso posto',
  'Posto isso',
  'Dessa forma',
  'Desse modo',
  'Assim,',
  'Defiro',
  'Indefiro',
  'Decido',
  'DECIDO',
  'É o relatório',
  'Vistos',
  'Fundamento e decido',
  'Considerando',
  'Nos termos',
  'No mais',
  'Após,',
  'Após o',
  'Oportunamente',
  'Int.',
  'P.R.I',
  'Sem prejuízo',
];

/// Divide o texto em parágrafos. O servidor manda as quebras do original
/// (cada bloco numa linha); muitos textos chegam num bloco só, e aí o app
/// quebra nas frases que costumam abrir parágrafo ("Intime-se", "Ante o
/// exposto"...) e, nos blocos longos, a cada poucas frases.
List<Paragrafo> paragrafosDoTexto(String texto) {
  final linhas = texto
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split(RegExp(r'\n'))
      .map((l) => l.replaceAll(RegExp(r'[ \t ]+'), ' ').trim())
      .where((l) => l.isNotEmpty);
  final saida = <Paragrafo>[];
  for (final l in linhas) {
    for (final parte in _quebrarBlocoLongo(l)) {
      final letras = parte.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
      final titulo =
          parte.length <= 80 &&
          letras.length >= 3 &&
          letras == letras.toUpperCase() &&
          !parte.endsWith(',');
      saida.add(
        Paragrafo(
          parte,
          titulo: titulo,
          item: !titulo && _reItem.hasMatch(parte),
        ),
      );
    }
  }
  return saida;
}

/// Bloco de até ~600 caracteres fica inteiro. Maior que isso, quebra antes
/// das aberturas conhecidas e, se ainda ficar grande, a cada ~450 caracteres
/// no fim de uma frase.
List<String> _quebrarBlocoLongo(String bloco) {
  if (bloco.length <= 600) return [bloco];
  // Fim de frase seguido de maiúscula (sem cortar "art. 5", "fls. 10", "Dr. X").
  final frases = <String>[];
  final re = RegExp(r'(?<=[.!?;:])\s+(?=[A-ZÀ-Ú"“(])');
  var inicio = 0;
  for (final m in re.allMatches(bloco)) {
    final antes = bloco.substring(inicio, m.start);
    final ultima = antes.split(' ').last.toLowerCase();
    if (const {
      'art.',
      'arts.',
      'fls.',
      'fl.',
      'dr.',
      'dra.',
      'sr.',
      'sra.',
      'n.',
      'nº.',
      'inc.',
      'p.',
      'pág.',
      'id.',
      'proc.',
      'cf.',
      'ex.',
    }.contains(ultima)) {
      continue;
    }
    frases.add(antes.trim());
    inicio = m.end;
  }
  frases.add(bloco.substring(inicio).trim());

  final partes = <String>[];
  var atual = StringBuffer();
  for (final f in frases) {
    final abre = _aberturas.any(f.startsWith) || _reItem.hasMatch(f);
    if (atual.isNotEmpty && (abre || atual.length >= 450)) {
      partes.add(atual.toString().trim());
      atual = StringBuffer();
    }
    if (atual.isNotEmpty) atual.write(' ');
    atual.write(f);
  }
  if (atual.isNotEmpty) partes.add(atual.toString().trim());
  return partes;
}

final _palavra = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ]+');

/// Conserta palavras em maiúsculas com acento minúsculo, como
/// "INTIMAçãO" ou "CONCEIçãO", que vêm assim de alguns tribunais.
String corrigirCaixa(String texto) => texto.replaceAllMapped(_palavra, (m) {
  final w = m[0]!;
  var maiusculas = 0;
  for (final r in w.runes) {
    final c = String.fromCharCode(r);
    final ehLetraMaiuscula = c != c.toLowerCase();
    if (ehLetraMaiuscula) {
      maiusculas++;
    } else if (RegExp(r'[a-z]').hasMatch(c) || c == 'ß' || c == 'ÿ') {
      return w; // tem minúscula comum: palavra normal
    }
  }
  return maiusculas >= 2 && w != w.toUpperCase() ? w.toUpperCase() : w;
});
