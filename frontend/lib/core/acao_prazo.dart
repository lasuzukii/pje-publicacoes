import '../data/models/publicacao.dart';
import 'prazo_para.dart';
import 'texto.dart';

/// O que o ato manda fazer, lido no texto da publicação: "Contestar",
/// "Réplica", "Pagar", "Manifestar-se"... Vazio quando o texto não diz.
///
/// Só olha verbos de ordem e expressões típicas ("para réplica", "efetue o
/// pagamento"), não substantivos soltos: "a ré apresentou contestação" não
/// é ordem para contestar. Vale a primeira regra da lista que achar, das
/// mais específicas para as mais genéricas. É uma leitura para conferir.
String acaoDoAto(Publicacao p) {
  final t = ' ${_limpo(p.texto)} ';
  for (final (regra, acao) in _regras) {
    if (regra.hasMatch(t)) return acao;
  }
  // Sem verbo no texto: citação costuma ser para responder; sentença e
  // acórdão abrem o prazo de recurso.
  final tipo = _limpo('${p.tipoComunicacao} ${p.tipoDocumento}');
  if (tipo.contains('citacao')) return 'Responder à citação';
  if (tipo.contains('sentenca')) return 'Sentença: avaliar recurso';
  if (tipo.contains('acordao')) return 'Acórdão: avaliar recurso';
  return '';
}

RegExp _r(String s) => RegExp(' ($s) ');

/// Em ordem: a primeira que bater vale.
final List<(RegExp, String)> _regras = [
  (
    _r(r'contrarrazoe\w*|contrarrazoar|contrarrazoes|contra razoes'),
    'Contrarrazões',
  ),
  (
    _r(
      r'replica|impugne\w* a contestacao|impugnar a contestacao|'
      r'(manifeste\w*|manifestar se|diga\w*|fale\w*) (\w+ ){0,4}sobre a '
      r'contestacao',
    ),
    'Réplica',
  ),
  (
    _r(
      r'conteste\w*|contestar|apresente\w* contestacao|apresentar contestacao|'
      r'ofereca\w* contestacao|oferecer contestacao|'
      r'(prazo|querendo) (\w+ ){0,4}(para|de) (contestacao|resposta)|'
      r'apresente\w* resposta|apresentar resposta',
    ),
    'Contestar',
  ),
  (_r(r'embargos a execucao|opor embargos|oponha\w* embargos'), 'Embargar'),
  (
    _r(r'impugne\w*|impugnar|apresente\w* impugnacao|apresentar impugnacao'),
    'Impugnar',
  ),
  (
    _r(
      r'recorrer|interpor recurso|interponha\w* recurso|prazo recursal|'
      r'prazo (\w+ ){0,3}para recurso',
    ),
    'Recorrer',
  ),
  (
    _r(r'(recolha\w*|recolher|comprove\w* o recolhimento) (\w+ ){0,4}custas'),
    'Recolher custas',
  ),
  (
    _r(
      r'pague\w*|pagar|efetue\w* o pagamento|efetuar o pagamento|'
      r'deposite\w*|depositar|recolha\w*|recolher',
    ),
    'Pagar',
  ),
  (_r(r'especifique\w*|especificar'), 'Especificar provas'),
  (
    _r(r'emende\w*|emendar|emenda (a|da) (peticao )?inicial'),
    'Emendar a inicial',
  ),
  (_r(r'regularize\w*|regularizar'), 'Regularizar'),
  (
    _r(r'junte\w*|juntar|traga\w* aos autos|apresente\w* (os )?documentos'),
    'Juntar documentos',
  ),
  (_r(r'comprove\w*|comprovar'), 'Comprovar'),
  (
    _r(
      r'cumpra\w*|cumprir|de cumprimento|dar cumprimento|'
      r'providencie\w*|providenciar',
    ),
    'Cumprir',
  ),
  (_r(r'esclareca\w*|esclarecer|informe\w*|informar'), 'Informar'),
  (
    _r(
      r'manifeste se|manifestem se|manifestar se|para manifestacao|diga\w*|dizer|'
      r'fale\w*|falar|pronuncie\w* se|de se vista|vista (a|ao|as|aos|para)',
    ),
    'Manifestar-se',
  ),
  (_r(r'ciencia (a|ao|as|aos)|de se ciencia|dar ciencia'), 'Tomar ciência'),
];

/// Quem deve agir, curto, para o título do evento: "Réu Banco Exemplo
/// S.A.", "Autora Maria da Silva e +1", "as partes". Vazio quando o texto
/// não diz e o Diário intimou os dois lados.
String quemNoTitulo(PrazoPara para) {
  if (para.partes.isEmpty || para.indefinido) return '';
  if (para.origem == OrigemPara.asDuasPartes) return 'as partes';
  final polos = {for (final x in para.partes) x.polo};
  if (polos.length > 1) return 'as partes';
  final primeira = para.partes.first;
  final nome = _curto(nomeProprio(primeira.nome.trim()));
  final quem = primeira.papel.isEmpty ? nome : '${primeira.papel} $nome';
  final mais = para.partes.length - 1;
  return mais > 0 ? '$quem e +$mais' : quem;
}

String _curto(String nome) =>
    nome.length <= 40 ? nome : '${nome.substring(0, 39).trimRight()}…';

String _limpo(String s) =>
    normalizar(s).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
