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
