import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pje_publicacoes/core/api_client.dart';
import 'package:pje_publicacoes/data/models/acompanhamento.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/data/repositories/http_pje_repository.dart';

import 'modelos_test.dart' show perfilJson, publicacaoJson;

/// Confere que cada método chama a rota certa do contrato (docs/API.md).
void main() {
  late List<http.Request> pedidos;
  late Object? Function(http.Request) responder;
  late HttpPjeRepository repo;

  setUp(() {
    pedidos = [];
    responder = (_) => {};
    repo = HttpPjeRepository(
      ApiClient(
        servidor: 'http://srv',
        chave: 'k',
        cliente: MockClient((req) async {
          pedidos.add(req);
          final corpo = responder(req);
          return http.Response.bytes(
            corpo == null ? [] : utf8.encode(jsonEncode(corpo)),
            corpo == null ? 204 : 200,
          );
        }),
      ),
    );
  });

  String rota() =>
      '${pedidos.last.method} ${pedidos.last.url.toString().replaceFirst('http://srv', '')}';

  final pagina = {
    'itens': [publicacaoJson],
    'pagina': 1,
    'itens_por_pagina': 20,
    'total': 1,
    'tem_mais': false,
  };

  test('perfis', () async {
    responder = (_) => [perfilJson];
    expect((await repo.listarPerfis()).single.nome, 'Maria Souza');
    expect(rota(), 'GET /api/perfis');

    responder = (_) => perfilJson;
    await repo.criarPerfil(
      const PerfilEntrada(
        nome: 'Maria Souza',
        oabNumero: '123456',
        oabUf: 'SP',
      ),
    );
    expect(rota(), 'POST /api/perfis?sincronizar=true');
    expect(jsonDecode(pedidos.last.body), {
      'nome': 'Maria Souza',
      'oab_numero': '123456',
      'oab_uf': 'SP',
      'email': '',
      'receber_email': true,
      'estagiario_nome': 'Digníssimo Estagiário',
      'estagiario_icone': 'penteado',
      'estagiario_cor': 'marinho',
      'resumo_hora': '07:00',
    });

    await repo.atualizarPerfil(1, const PerfilEntrada(nome: 'Maria'));
    expect(rota(), 'PUT /api/perfis/1');

    responder = (_) => null;
    await repo.excluirPerfil(1);
    expect(rota(), 'DELETE /api/perfis/1');

    responder = (_) => {
      'encontradas': 1,
      'novas': 1,
      'inicio': '2026-12-04',
      'fim': '2026-12-10',
    };
    await repo.sincronizar(1, dias: 7);
    expect(rota(), 'POST /api/perfis/1/sincronizar?dias=7');
  });

  test('publicações do histórico com filtros', () async {
    responder = (_) => pagina;
    await repo.listarPublicacoes(
      1,
      FiltroPublicacoes(
        q: 'tutela',
        inicio: DateTime(2026, 12, 1),
        fim: DateTime(2026, 12, 10),
        tribunal: 'TJSP',
        somenteNaoLidas: true,
      ),
      pagina: 2,
    );
    expect(
      rota(),
      'GET /api/perfis/1/publicacoes?q=tutela&inicio=2026-12-01&fim=2026-12-10&tribunal=TJSP&somente_nao_lidas=true&pagina=2&itens_por_pagina=20',
    );

    responder = (_) => publicacaoJson;
    await repo.atualizarPublicacao(1, 9, favorita: true);
    expect(rota(), 'PATCH /api/perfis/1/publicacoes/9');
    expect(jsonDecode(pedidos.last.body), {'favorita': true});

    await repo.salvarPublicacao(1, 9);
    expect(rota(), 'POST /api/perfis/1/publicacoes/9/salvar');

    responder = (_) => {'atualizadas': 3};
    expect(await repo.marcarTodasLidas(1, data: DateTime(2026, 12, 10)), 3);
    expect(
      rota(),
      'POST /api/perfis/1/publicacoes/marcar-todas-lidas?data=2026-12-10',
    );
  });

  test('resumo', () async {
    responder = (_) => {
      'perfil_id': 1,
      'data': '2026-12-10',
      'total': 0,
      'novas': 0,
      'gerado_em': null,
      'enviado_email_em': null,
      'publicacoes': [],
    };
    await repo.resumo(1);
    expect(rota(), 'GET /api/perfis/1/resumo?ultimas_24h=true');
    await repo.resumo(1, data: DateTime(2026, 12, 9));
    expect(rota(), 'GET /api/perfis/1/resumo?data=2026-12-09');
    await repo.enviarResumo(1, data: DateTime(2026, 12, 9));
    expect(rota(), 'POST /api/perfis/1/resumo/enviar?data=2026-12-09');
    await repo.enviarResumo(1);
    expect(rota(), 'POST /api/perfis/1/resumo/enviar?desde_aviso=true');
  });

  test('busca ao vivo no PJe', () async {
    responder = (_) => pagina;
    await repo.buscarNoPje(
      const FiltroBusca(
        nome: 'Maria Souza',
        oab: '123456',
        uf: 'SP',
        texto: 'tutela',
      ),
      perfilId: 1,
    );
    expect(
      rota(),
      'GET /api/busca?nome=Maria+Souza&oab=123456&uf=SP&texto=tutela&perfil_id=1&pagina=1',
    );
  });

  test('saúde', () async {
    responder = (_) => {'status': 'ok', 'versao': '1.0.0', 'pje': null};
    expect((await repo.saude()).versao, '1.0.0');
    expect(rota(), 'GET /api/saude');
    await repo.saude(verificarPje: true);
    expect(rota(), 'GET /api/saude?verificar_pje=1');
  });

  test('anotações e anexo numa anotação', () async {
    final anotacao = {
      'id': 3,
      'texto': 'Ligar',
      'autor': {'id': 'u_12', 'nome': 'Dra. Maria'},
      'criado_em': '2026-12-11T15:02:03-03:00',
      'editado_em': null,
      'anexos': [],
    };
    responder = (_) => anotacao;
    final a = await repo.criarAnotacao(1, 9, 'Ligar');
    expect(rota(), 'POST /api/perfis/1/publicacoes/9/anotacoes');
    expect(jsonDecode(pedidos.last.body), {'texto': 'Ligar'});
    expect(a.autor?.nome, 'Dra. Maria');
    expect(a.autor?.id, 'u_12');

    await repo.editarAnotacao(1, 9, 3, 'Ligar amanhã');
    expect(rota(), 'PATCH /api/perfis/1/publicacoes/9/anotacoes/3');

    responder = (_) => null;
    await repo.excluirAnotacao(1, 9, 3);
    expect(rota(), 'DELETE /api/perfis/1/publicacoes/9/anotacoes/3');

    responder = (_) => {
      'id': 7,
      'nome': 'a.pdf',
      'tipo': 'application/pdf',
      'tamanho': 3,
      'anotacao_id': 3,
    };
    await repo.anexar(
      1,
      9,
      nome: 'a.pdf',
      bytes: [1, 2, 3],
      tipo: 'application/pdf',
      anotacaoId: 3,
    );
    expect(rota(), 'POST /api/perfis/1/publicacoes/9/anexos');
    expect(pedidos.last.body, contains('name="anotacao_id"'));
  });

  test('situação do processo', () async {
    final json = {
      'numero_processo': '00012345620268260100',
      'status': 'Ativo',
      'fase': 'Aguardando citação',
      'decisao': '',
      'encerramento': '2026-12-20',
      'definido_por': {'id': 'u_1', 'nome': 'Ana Lima'},
      'definido_em': '2026-12-15T10:00:00-03:00',
    };
    responder = (_) => json;
    final s = await repo.situacaoDoProcesso(1, '0001234-56.2026.8.26.0100');
    expect(rota(), 'GET /api/perfis/1/processos/00012345620268260100/situacao');
    expect(s.status, 'Ativo');
    expect(s.encerramento, DateTime(2026, 12, 20));
    expect(s.definidoPor?.nome, 'Ana Lima');

    await repo.definirSituacao(
      1,
      SituacaoProcesso(
        numeroProcesso: '00012345620268260100',
        status: 'Ativo',
        encerramento: DateTime(2026, 12, 20),
      ),
    );
    expect(rota(), 'PUT /api/perfis/1/processos/00012345620268260100/situacao');
    expect(jsonDecode(pedidos.last.body), {
      'status': 'Ativo',
      'fase': '',
      'decisao': '',
      'encerramento': '2026-12-20',
    });
  });

  test('DataJud do processo', () async {
    responder = (_) => {
      'numero_processo': '00012345620268260100',
      'situacao': 'ok',
      'mensagem': '',
      'atualizando': false,
      'consultado_em': '2026-12-10T09:00:00-03:00',
      'tribunal': 'TJSP',
      'data_ajuizamento': '2026-02-03',
      'classe': 'Apelação Cível',
      'assuntos': ['Indenização por Dano Moral'],
      'orgao_julgador': '5ª Câmara de Direito Privado',
      'grau': 'G2',
      'grau_descricao': '2º grau',
      'nivel_sigilo': 0,
      'sigiloso': false,
      'sigilo_descricao': 'Público',
      'sistema': 'SAJ',
      'formato': 'Eletrônico',
      'total_movimentos': 1,
      'movimentos': [
        {
          'data_hora': '2026-11-30T14:00:00-03:00',
          'codigo': 51,
          'nome': 'Conclusão',
          'complementos': ['para julgamento'],
          'descricao': 'Conclusão (para julgamento)',
          'orgao_julgador': '5ª Câmara de Direito Privado',
          'grau': 'G2',
        },
      ],
    };
    final d = await repo.processoNoDatajud(
      '0001234-56.2026.8.26.0100',
      atualizar: true,
    );
    expect(
      rota(),
      startsWith('GET /api/processos/00012345620268260100/datajud'),
    );
    expect(pedidos.last.url.queryParameters['atualizar'], 'true');
    expect(d.ok, isTrue);
    expect(d.dataAjuizamento, DateTime(2026, 2, 3));
    expect(d.grauDescricao, '2º grau');
    expect(d.sigiloso, isFalse);
    expect(d.movimentos.single.descricao, 'Conclusão (para julgamento)');

    responder = (_) => {'numero_processo': '1', 'situacao': 'buscando'};
    expect(
      (await repo.processoNoDatajud('00012345620268260100')).buscando,
      isTrue,
    );
  });
}
