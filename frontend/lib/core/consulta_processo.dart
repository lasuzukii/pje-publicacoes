/// "Abrir no site do tribunal": onde consultar o processo e se o site já abre
/// com o número. Cada tribunal usa um ou mais sistemas (PJe, eproc, e-SAJ...);
/// o sistema do processo sai do `link` que o Diário traz, e o tribunal da
/// sigla. Testado em dez/2026 (docs/API.md, "Abrir no site do tribunal").
library;

/// Como a página abre.
enum ModoConsulta {
  /// Já mostra o processo (ou a lista com ele).
  direta,

  /// Campo do número já preenchido; falta clicar em Consultar (captcha).
  preenchida,

  /// Só a página de consulta: o app copia o número para colar.
  colar,
}

class ConsultaProcesso {
  const ConsultaProcesso(this.endereco, this.modo);
  final Uri endereco;
  final ModoConsulta modo;

  @override
  String toString() => '$modo $endereco';
}

/// Partes do número CNJ NNNNNNN-DD.AAAA.J.TR.OOOO.
class _NumeroCnj {
  _NumeroCnj(String d)
    : seq = d.substring(0, 7),
      dv = d.substring(7, 9),
      ano = d.substring(9, 13),
      j = d.substring(13, 14),
      tr = d.substring(14, 16),
      origem = d.substring(16, 20);
  final String seq, dv, ano, j, tr, origem;

  String get mascara => '$seq-$dv.$ano.$j.$tr.$origem';

  static _NumeroCnj? ler(String numero) {
    final d = numero.replaceAll(RegExp(r'\D'), '');
    return d.length == 20 ? _NumeroCnj(d) : null;
  }
}

/// Onde abrir o processo no site do tribunal, ou null quando não há uma
/// página de consulta conhecida (o botão não aparece).
ConsultaProcesso? consultaDoProcesso({
  required String tribunal,
  required String numero,
  required String link,
}) {
  final n = _NumeroCnj.ler(numero);
  if (n == null) return null;
  final sigla = tribunal.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  // Justiça do Trabalho: consulta nova do PJe-JT aceita o número no endereço.
  final trt = RegExp(r'^TRT(\d{1,2})$').firstMatch(sigla);
  if (trt != null) {
    return ConsultaProcesso(
      Uri.https(
        'pje.trt${int.parse(trt.group(1)!)}.jus.br',
        '/consultaprocessual/detalhe-processo/${n.mascara}',
      ),
      ModoConsulta.direta,
    );
  }
  if (sigla == 'TST') {
    return ConsultaProcesso(
      Uri.https(
        'consultaprocessual.tst.jus.br',
        '/consultaProcessual/consultaTstNumUnica.do',
        {
          'consulta': 'Consultar',
          'conscsjt': '',
          'numeroTst': n.seq,
          'digitoTst': n.dv,
          'anoTst': n.ano,
          'orgaoTst': n.j,
          'tribunalTst': n.tr,
          'varaTst': n.origem,
          'submit': 'Consultar',
        },
      ),
      ModoConsulta.direta,
    );
  }
  // TRF4 (e JFRS/JFSC/JFPR): consulta unificada com o número preenchido;
  // a consulta pública do eproc de lá está desativada.
  if (sigla == 'TRF4') {
    return ConsultaProcesso(
      Uri.https('consulta.trf4.jus.br', '/trf4/controlador.php', {
        'acao': 'consulta_processual_pesquisa',
        'txtValor': n.mascara.replaceAll(RegExp(r'\D'), ''),
      }),
      ModoConsulta.preenchida,
    );
  }
  if (sigla == 'STJ') {
    return ConsultaProcesso(
      Uri.https('processo.stj.jus.br', '/processo/pesquisa/', {
        'tipoPesquisa': 'tipoPesquisaNumeroUnico',
        'termo': n.mascara,
        'aplicacao': 'processos.ea',
      }),
      ModoConsulta.direta,
    );
  }

  final l = Uri.tryParse(link.trim());
  final host = l?.host.toLowerCase() ?? '';
  // Só sites de tribunal (.jus.br); endereço interno (IP) não abre de fora.
  final temLink =
      l != null &&
      (l.scheme == 'https' || l.scheme == 'http') &&
      host.endsWith('.jus.br');
  final caminho = temLink ? l.path : '';

  // e-SAJ (TJSP, TJAL, TJCE, TJMS, TJAC...): busca por número via GET.
  if (temLink &&
      (host.contains('esaj') ||
          RegExp(r'^/(cdje|cpopg|cposg)\b').hasMatch(caminho))) {
    return _esaj(host, n);
  }
  // TJSP: consulta unificada (eproc + SAJ) aceita o número no endereço.
  if (sigla == 'TJSP' && (!temLink || host.contains('eproc'))) {
    return ConsultaProcesso(
      Uri.https(
        'eproc-consulta.tjsp.jus.br',
        '/consulta_1g/externo_controlador.php',
        {
          'acao': 'tjsp@consulta_unificada_publica/consultar',
          'num_processo': n.mascara,
        },
      ),
      ModoConsulta.preenchida,
    );
  }
  if (!temLink) return null;

  // Sistema antigo do TJMG: o próprio link já é a consulta do processo.
  if (host == 'www4.tjmg.jus.br' && caminho.contains('proc_resultado')) {
    return ConsultaProcesso(l, ModoConsulta.direta);
  }
  // eproc: consulta pública com captcha, no mesmo endereço do link.
  if (host.contains('eproc') && caminho.contains('/')) {
    final pasta = caminho.substring(0, caminho.lastIndexOf('/') + 1);
    return ConsultaProcesso(
      _no(
        l,
        '${pasta}externo_controlador.php',
        'acao=processo_consulta_publica',
      ),
      ModoConsulta.colar,
    );
  }
  // PJe: ".../Processo/ConsultaDocumento/..." → ".../ConsultaPublica/...".
  final pje = RegExp(r'^(.*?)/(Processo|ConsultaPublica)/').firstMatch(caminho);
  if (pje != null) {
    return ConsultaProcesso(
      _no(l, '${pje.group(1)}/ConsultaPublica/listView.seam'),
      ModoConsulta.colar,
    );
  }
  return null;
}

/// Mesmo site do [link], outro caminho (porta padrão some do endereço).
Uri _no(Uri link, String caminho, [String? consulta]) => Uri(
  scheme: 'https',
  host: link.host,
  port: link.hasPort && link.port != 443 && link.port != 80 ? link.port : null,
  path: caminho,
  query: consulta,
);

ConsultaProcesso _esaj(String host, _NumeroCnj n) {
  // Origem 0000 = 2º grau (cposg); a busca dele usa outros campos, então
  // abre o formulário e o app copia o número.
  if (n.origem == '0000') {
    return ConsultaProcesso(
      Uri.https(host, '/cposg/open.do'),
      ModoConsulta.colar,
    );
  }
  return ConsultaProcesso(
    Uri.https(host, '/cpopg/search.do', {
      'cbPesquisa': 'NUMPROC',
      'dadosConsulta.tipoNuProcesso': 'UNIFICADO',
      'numeroDigitoAnoUnificado': '${n.seq}-${n.dv}.${n.ano}',
      'foroNumeroUnificado': n.origem,
      'dadosConsulta.valorConsultaNuUnificado': [n.mascara, 'UNIFICADO'],
    }),
    ModoConsulta.direta,
  );
}
