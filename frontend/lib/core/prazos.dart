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
