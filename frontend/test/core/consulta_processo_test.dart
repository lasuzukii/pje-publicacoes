import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/consulta_processo.dart';

/// Números e links reais do Diário (dez/2026), testados no navegador.
ConsultaProcesso? c(String tribunal, String numero, [String link = '']) =>
    consultaDoProcesso(tribunal: tribunal, numero: numero, link: link);

void main() {
  test('número inválido: sem botão', () {
    expect(c('TJSP', '123'), isNull);
  });

  test('TRT: consulta do PJe-JT com o número no endereço', () {
    final r = c('TRT2', '10005035020215020466')!;
    expect(r.modo, ModoConsulta.direta);
    expect(
      r.endereco.toString(),
      'https://pje.trt2.jus.br/consultaprocessual/detalhe-processo/'
      '1000503-50.2021.5.02.0466',
    );
  });

  test('TST e STJ: busca direta pelo número', () {
    final tst = c('TST', '0000033-98.2021.5.13.0023')!;
    expect(tst.modo, ModoConsulta.direta);
    expect(tst.endereco.queryParameters, containsPair('numeroTst', '0000033'));
    expect(tst.endereco.queryParameters, containsPair('tribunalTst', '13'));
    expect(tst.endereco.queryParameters, containsPair('varaTst', '0023'));
    final stj = c('STJ', '0394855-35.2023.3.00.0000')!;
    expect(stj.endereco.queryParameters['termo'], '0394855-35.2023.3.00.0000');
  });

  test('TRF4: consulta unificada já preenchida', () {
    final r = c(
      'TRF4',
      '5020366-55.2026.4.04.7100',
      'https://eproc.jfrs.jus.br/eprocV2/externo_controlador.php?acao=x',
    )!;
    expect(r.modo, ModoConsulta.preenchida);
    expect(r.endereco.host, 'consulta.trf4.jus.br');
    expect(r.endereco.queryParameters['txtValor'], '50203665520264047100');
  });

  test('e-SAJ (link do TJSP, TJAL, TJCE): abre o processo', () {
    final r = c(
      'TJSP',
      '1019319-10.2019.8.26.0506',
      'https://esaj.tjsp.jus.br/cdje/consultaSimples.do',
    )!;
    expect(r.modo, ModoConsulta.direta);
    expect(r.endereco.host, 'esaj.tjsp.jus.br');
    expect(r.endereco.path, '/cpopg/search.do');
    final q = r.endereco.queryParametersAll;
    expect(q['numeroDigitoAnoUnificado'], ['1019319-10.2019']);
    expect(q['foroNumeroUnificado'], ['0506']);
    expect(q['dadosConsulta.valorConsultaNuUnificado'], [
      '1019319-10.2019.8.26.0506',
      'UNIFICADO',
    ]);
    expect(
      c(
        'TJAL',
        '0715528-04.2020.8.02.0001',
        'https://www2.tjal.jus.br/cdje',
      )!.endereco.host,
      'www2.tjal.jus.br',
    );
  });

  test('e-SAJ 2º grau: abre o formulário para colar', () {
    final r = c(
      'TJCE',
      '0000001-00.2025.8.06.0000',
      'https://esaj.tjce.jus.br/cdje',
    )!;
    expect(r.modo, ModoConsulta.colar);
    expect(r.endereco.toString(), 'https://esaj.tjce.jus.br/cposg/open.do');
  });

  test('TJSP eproc ou sem link: consulta unificada já preenchida', () {
    for (final link in [
      'https://eproc1g.tjsp.jus.br/eproc/externo_controlador.php?acao=x',
      '',
    ]) {
      final r = c('TJSP', '40018188120268260106', link)!;
      expect(r.modo, ModoConsulta.preenchida);
      expect(r.endereco.host, 'eproc-consulta.tjsp.jus.br');
      expect(
        r.endereco.queryParameters['num_processo'],
        '4001818-81.2026.8.26.0106',
      );
    }
  });

  test('eproc de outros tribunais: consulta pública para colar', () {
    final r = c(
      'TJMG',
      '5027046-27.2025.8.13.0433',
      'https://eproc1g.tjmg.jus.br/eproc/externo_controlador.php?acao=consulta_publica_documento&numProcesso=1',
    )!;
    expect(r.modo, ModoConsulta.colar);
    expect(
      r.endereco.toString(),
      'https://eproc1g.tjmg.jus.br/eproc/externo_controlador.php?acao=processo_consulta_publica',
    );
    expect(
      c(
        'TJAC',
        '5006938-08.2026.8.01.0002',
        'https://eproc1g.tjac.jus.br/externo_controlador.php?acao=y',
      )!.endereco.path,
      '/externo_controlador.php',
    );
  });

  test('PJe: consulta pública do mesmo sistema, sem a porta 443', () {
    final r = c(
      'TJCE',
      '3001921-23.2025.8.06.0163',
      'https://pje.tjce.jus.br:443/pje1grau/Processo/ConsultaDocumento/listView.seam?x=1',
    )!;
    expect(r.modo, ModoConsulta.colar);
    expect(
      r.endereco.toString(),
      'https://pje.tjce.jus.br/pje1grau/ConsultaPublica/listView.seam',
    );
  });

  test('TJMG antigo: o próprio link já é a consulta', () {
    const link =
        'https://www4.tjmg.jus.br/juridico/sf/proc_resultado2.jsp?txtProcesso=50045811820258130241';
    final r = c('TJMG', '5004581-18.2025.8.13.0241', link)!;
    expect(r.modo, ModoConsulta.direta);
    expect(r.endereco.toString(), link);
  });

  test('sem consulta conhecida: sem botão', () {
    expect(c('TJRR', '0856295-70.2026.8.23.0010'), isNull);
    expect(
      c(
        'TJPR',
        '0011784-62.2025.8.16.0038',
        'https://projudi.tjpr.jus.br/projudi/processo/validacaoDocumentos.do?_tj=1',
      ),
      isNull,
    );
    // Endereço interno do tribunal não abre de fora.
    expect(
      c(
        'TJCE',
        '0207050-24.2023.8.06.0300',
        'https://192.168.10.44:8443/pje1grau/Processo/ConsultaDocumento/listView.seam',
      ),
      isNull,
    );
  });
}
