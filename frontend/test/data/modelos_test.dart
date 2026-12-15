import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';
import 'package:pje_publicacoes/data/models/respostas.dart';

/// Exemplos copiados de docs/API.md.
const perfilJson = {
  'id': 1,
  'nome': 'Maria Souza',
  'oab_numero': '123456',
  'oab_uf': 'SP',
  'email': 'maria@exemplo.com',
  'receber_email': true,
  'criado_em': '2026-12-10T20:01:00-03:00',
  'ultima_sincronizacao': null,
  'total': 42,
  'nao_lidas': 5,
};

const publicacaoJson = {
  'id': 456789012,
  'data_disponibilizacao': '2026-12-09',
  'tribunal': 'TJSP',
  'tipo_comunicacao': 'Intimação',
  'orgao': '1ª Vara Cível do Foro Central',
  'numero_processo': '00012345620268260100',
  'numero_processo_mascara': '0001234-56.2026.8.26.0100',
  'classe': 'PROCEDIMENTO COMUM CÍVEL',
  'tipo_documento': 'Despacho',
  'link': 'https://comunica.pje.jus.br/...',
  'texto': 'Texto limpo, sem HTML...',
  'texto_html': '<p>Texto original...</p>',
  'destinatarios': [
    {'nome': 'JOÃO DA SILVA', 'polo': 'A'},
  ],
  'advogados': [
    {'nome': 'MARIA SOUZA', 'numero_oab': '123456', 'uf_oab': 'SP'},
  ],
  'lida': false,
  'favorita': false,
  'nota': '',
  'salva': true,
};

void main() {
  test('Perfil do contrato', () {
    final p = Perfil.fromJson(perfilJson);
    expect(p.oab, '123456/SP');
    expect(p.primeiroNome, 'Maria');
    expect(p.ultimaSincronizacao, isNull);
    expect(p.naoLidas, 5);
  });

  test('Publicacao do contrato, ida e volta', () {
    final p = Publicacao.fromJson(publicacaoJson);
    expect(p.dataDisponibilizacao, DateTime(2026, 12, 9));
    expect(p.titulo, 'Intimação · Despacho');
    expect(p.processo, '0001234-56.2026.8.26.0100');
    expect(p.destinatarios.single.poloDescricao, 'Polo ativo');
    expect(p.advogados.single.oab, 'OAB 123456/SP');
    expect(Publicacao.fromJson(p.toJson()).toJson(), p.toJson());
  });

  test('Pagina, Resumo, Sincronizacao e Saude do contrato', () {
    final pag = Pagina.fromJson({
      'itens': [publicacaoJson],
      'pagina': 1,
      'itens_por_pagina': 20,
      'total': 57,
      'tem_mais': true,
    });
    expect(pag.itens, hasLength(1));
    expect(pag.temMais, isTrue);

    final r = Resumo.fromJson({
      'perfil_id': 1,
      'data': '2026-12-10',
      'total': 3,
      'novas': 2,
      'gerado_em': '2026-12-10T07:00:12-03:00',
      'enviado_email_em': null,
      'publicacoes': [publicacaoJson],
    });
    expect(r.novas, 2);
    expect(r.geradoEm, isNotNull);

    final s = Sincronizacao.fromJson({
      'encontradas': 12,
      'novas': 3,
      'inicio': '2026-11-10',
      'fim': '2026-12-10',
    });
    expect(s.descricao, '3 publicações novas encontradas.');

    final saude = Saude.fromJson({
      'status': 'ok',
      'versao': '1.0.0',
      'hora_servidor': '2026-12-10T20:00:00-03:00',
      'fuso': 'America/Sao_Paulo',
      'resumo_hora': '07:00',
      'email_ativo': false,
      'pje': {'alcancavel': true, 'mensagem': 'OK'},
    });
    expect(saude.pjeAlcancavel, isTrue);
  });

  group('PerfilEntrada.validar', () {
    test('nome curto', () {
      expect(const PerfilEntrada(nome: 'Al').validar(), contains('nome'));
    });
    test('OAB com letras', () {
      expect(
        const PerfilEntrada(
          nome: 'Maria',
          oabNumero: '12a',
          oabUf: 'SP',
        ).validar(),
        contains('números'),
      );
    });
    test('OAB sem UF', () {
      expect(
        const PerfilEntrada(nome: 'Maria', oabNumero: '123').validar(),
        contains('UF'),
      );
    });
    test('só nome é válido', () {
      expect(const PerfilEntrada(nome: 'Maria Souza').validar(), isNull);
    });
  });

  group('FiltroBusca.validar (regras da busca ao vivo)', () {
    test('sem nada → pede filtro', () {
      expect(const FiltroBusca().validar(), isNotNull);
    });
    test('só texto vale (servidor usa os últimos 30 dias)', () {
      expect(const FiltroBusca(texto: 'tutela').validar(), isNull);
    });
    test('tribunal sozinho vale', () {
      expect(const FiltroBusca(tribunal: 'TJSP').validar(), isNull);
    });
    test('nome basta', () {
      expect(const FiltroBusca(nome: 'Maria').validar(), isNull);
    });
    test('período de até 31 dias basta', () {
      expect(
        FiltroBusca(
          inicio: DateTime(2026, 11, 10),
          fim: DateTime(2026, 12, 10),
        ).validar(),
        isNull,
      );
    });
    test('período de 32 dias sem filtro é recusado', () {
      expect(
        FiltroBusca(
          inicio: DateTime(2026, 11, 9),
          fim: DateTime(2026, 12, 10),
        ).validar(),
        contains('31'),
      );
    });
    test('início depois do fim', () {
      expect(
        FiltroBusca(
          nome: 'x',
          inicio: DateTime(2026, 12, 10),
          fim: DateTime(2026, 12, 1),
        ).validar(),
        contains('antes'),
      );
    });
    test('parâmetros só levam UF quando há OAB', () {
      expect(const FiltroBusca(nome: 'x', uf: 'SP').paraParametros()['uf'], '');
    });
  });
}
