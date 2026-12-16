/// Dados da ficha do processo que o app tira do que o Diário traz:
/// natureza, rito, instância, fórum e vara. São estimativas (a ficha mostra
/// "estimado" em natureza, rito e instância). Mesma leitura do tipo de
/// processo da contagem de prazo (`contagem_prazo.dart`).
library;

import '../data/models/publicacao.dart';
import 'contagem_prazo.dart';
import 'texto.dart';

class FichaProcesso {
  const FichaProcesso({
    this.natureza = '',
    this.rito = '',
    this.instancia = '',
    this.forum = '',
    this.vara = '',
    this.rotuloVara = 'Vara',
  });

  /// Cível, Trabalhista, Criminal, Eleitoral, Militar (e "Justiça Federal").
  final String natureza;

  /// Comum, Especial, Juizado Especial, Ordinário, Sumaríssimo, Execução...
  /// Vazio quando a classe não diz (recursos, por exemplo).
  final String rito;

  /// 1º grau, 2º grau, Turma Recursal ou Tribunal superior.
  final String instancia;

  /// Foro, comarca ou seção judiciária, quando o nome do órgão traz.
  final String forum;

  /// Vara ou órgão julgador (o nome do órgão sem o fórum).
  final String vara;

  /// "Vara" no 1º grau; "Órgão julgador" nos tribunais.
  final String rotuloVara;
}

const _nomeRamo = {
  'civel': 'Cível',
  'trabalhista': 'Trabalhista',
  'criminal': 'Criminal',
  'eleitoral': 'Eleitoral',
  'militar': 'Militar',
};

final _reEspecial = RegExp(
  r'procedimento especial|inventario|arrolamento|divorcio|alimentos|despejo|'
  r'usucapiao|monitoria|mandado de seguranca|possess|reintegracao|interdito|'
  r'busca e apreensao|recuperacao judicial|falencia|habeas|interdicao|'
  r'curatela|tutela cautelar antecedente|acao civil publica|acao popular|'
  r'embargos de terceiro|consignacao em pagamento|exibicao de documento',
);
final _reRecurso = RegExp(
  r'^(apelacao|agravo|embargos de declaracao|recurso|remessa necessaria)',
);
final _reSegundoGrau = RegExp(
  r'camara|turma|gabinete|desembargador|tribunal pleno|orgao especial|'
  r'secao civel|secao criminal|grupo de camaras|vice-presidencia|presidencia',
);
final _rePrimeiroGrau = RegExp(
  r'vara|juizado|foro|comarca|juizo|cejusc|nucleo de justica',
);
final _superiores = ['STF', 'STJ', 'TST', 'TSE', 'STM'];

/// Onde o nome do órgão separa vara e fórum: "1ª Vara Cível do Foro Central",
/// "Vara Única da Comarca de Itu", "2ª Vara Federal da Subseção Judiciária
/// de Santos", "Foro de Campinas - 3ª Vara Cível".
final _reForumNoFim = RegExp(
  r'^(.+?)\s*(?:,|-|–)?\s+(?:d[oa]s?|de|no|na)\s+'
  r'((?:Foro|F[óo]rum|Comarca|Subse[çc][ãa]o Judici[áa]ria|'
  r'Se[çc][ãa]o Judici[áa]ria|Circunscri[çc][ãa]o)\b.*)$',
  caseSensitive: false,
);
final _reForumNoComeco = RegExp(
  r'^((?:Foro|F[óo]rum|Comarca)\b[^,–-]*?)\s*(?:,|-|–)\s*(.+)$',
  caseSensitive: false,
);

String _rito(String classe, TipoProcesso tipo) {
  if (classe.isEmpty) return '';
  if (tipo.juizado.isNotEmpty) return 'Juizado Especial';
  if (_reRecurso.hasMatch(classe)) return '';
  if (classe.contains('sumarissimo')) return 'Sumaríssimo';
  if (classe.contains('rito sumario') ||
      classe.contains('procedimento sumario')) {
    return 'Sumário';
  }
  if (classe.contains('rito ordinario') ||
      classe.contains('procedimento ordinario')) {
    return 'Ordinário';
  }
  if (classe.contains('procedimento comum')) return 'Comum';
  if (classe.contains('cumprimento de sentenca')) {
    return 'Cumprimento de sentença';
  }
  if (classe.contains('execucao')) return 'Execução';
  if (_reEspecial.hasMatch(classe)) return 'Especial';
  return '';
}

String _instancia(String tribunal, String orgao, String classe) {
  final t = tribunal.toUpperCase();
  if (_superiores.any(t.startsWith)) return 'Tribunal superior';
  if (orgao.contains('turma recursal') || orgao.contains('colegio recursal')) {
    return 'Turma Recursal';
  }
  if (_rePrimeiroGrau.hasMatch(orgao)) return '1º grau';
  if (_reSegundoGrau.hasMatch(orgao)) return '2º grau';
  if (_reRecurso.hasMatch(classe) && !classe.startsWith('embargos')) {
    return '2º grau';
  }
  return '';
}

/// Natureza, rito, instância, fórum e vara pela publicação.
FichaProcesso fichaDoProcesso(Publicacao p) {
  final tipo = tipoDoProcesso(p);
  final classe = normalizar(p.classe).trim();
  final orgaoN = normalizar(p.orgao).trim();
  var natureza = _nomeRamo[tipo.ramo] ?? '';
  if (tipo.justicaFederal && tipo.ramo == 'civel') {
    natureza = 'Cível · Justiça Federal';
  }
  final instancia = _instancia(p.tribunal, orgaoN, classe);

  var forum = '';
  var vara = p.orgao.trim();
  if (_reForumNoFim.firstMatch(vara) case final m?) {
    vara = m.group(1)!.trim();
    forum = m.group(2)!.trim();
  } else if (_reForumNoComeco.firstMatch(vara) case final m?) {
    forum = m.group(1)!.trim();
    vara = m.group(2)!.trim();
  }
  final primeiroGrau = instancia == '1º grau' || instancia.isEmpty;
  final temVara = normalizar(vara).contains('vara');
  return FichaProcesso(
    natureza: natureza,
    rito: _rito(classe, tipo),
    instancia: instancia,
    forum: forum,
    vara: vara,
    rotuloVara: primeiroGrau && (temVara || vara.isEmpty)
        ? 'Vara'
        : 'Órgão julgador',
  );
}
