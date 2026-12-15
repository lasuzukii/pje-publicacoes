import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pje_publicacoes/core/api_client.dart';
import 'package:pje_publicacoes/core/erros.dart';

http.Response json(Object? corpo, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(corpo)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

ApiClient cliente(MockClientHandler h) =>
    ApiClient(servidor: '52.67.160.198', chave: 'k', cliente: MockClient(h));

Future<ApiException> erroDe(Future<dynamic> f) async {
  try {
    await f;
  } on ApiException catch (e) {
    return e;
  }
  fail('deveria ter dado erro');
}

void main() {
  group('normalizarServidor', () {
    test('aceita IP sem http, barra final e /api', () {
      expect(
        ApiClient.normalizarServidor('52.67.160.198'),
        'http://52.67.160.198',
      );
      expect(ApiClient.normalizarServidor(' http://x.com/ '), 'http://x.com');
      expect(ApiClient.normalizarServidor('http://x.com/api/'), 'http://x.com');
      expect(
        ApiClient.normalizarServidor('https://x.com:8000'),
        'https://x.com:8000',
      );
    });
  });

  test('monta URL com /api, ignora vazios e formata datas e booleanos', () {
    final c = cliente((_) async => json({}, 200));
    final uri = c.montarUri('/perfis/1/publicacoes', {
      'q': 'tutela de urgência',
      'inicio': DateTime(2026, 12, 1),
      'fim': null,
      'tribunal': '',
      'somente_nao_lidas': true,
      'pagina': 2,
    });
    expect(
      uri.toString(),
      'http://52.67.160.198/api/perfis/1/publicacoes?q=tutela+de+urg%C3%AAncia&inicio=2026-12-01&somente_nao_lidas=true&pagina=2',
    );
  });

  test('envia X-API-Key, JSON em UTF-8 e lê acentos', () async {
    late http.Request recebido;
    final c = cliente((req) async {
      recebido = req;
      return json({'nome': 'João Ação'}, 201);
    });
    final r = await c.post('/perfis', corpo: {'nome': 'Conceição'});
    expect(recebido.headers['X-API-Key'], 'k');
    expect(recebido.method, 'POST');
    expect(jsonDecode(recebido.body), {'nome': 'Conceição'});
    expect(r['nome'], 'João Ação');
  });

  test('204 sem corpo devolve null', () async {
    final c = cliente((_) async => http.Response('', 204));
    expect(await c.delete('/perfis/1'), isNull);
  });

  group('erros do contrato', () {
    test('401 → chave_invalida', () async {
      final e = await erroDe(
        cliente(
          (_) async => json({
            'detail': {'codigo': 'chave_invalida', 'mensagem': 'x'},
          }, 401),
        ).get('/perfis'),
      );
      expect(e.codigo, CodigosErro.chaveInvalida);
      expect(e.mensagem, 'Chave de acesso incorreta.');
    });

    test('422 usa a mensagem do servidor', () async {
      final e = await erroDe(
        cliente(
          (_) async => json({
            'detail': {
              'codigo': 'parametros_invalidos',
              'mensagem': 'Período maior que 31 dias.',
            },
          }, 422),
        ).get('/busca'),
      );
      expect(e.codigo, CodigosErro.parametrosInvalidos);
      expect(e.mensagem, 'Período maior que 31 dias.');
    });

    test('422 em lista (validação automática) → "Dados inválidos."', () async {
      final e = await erroDe(
        cliente(
          (_) async => json({
            'detail': [
              {
                'loc': ['body', 'nome'],
                'msg': 'x',
              },
            ],
          }, 422),
        ).post('/perfis'),
      );
      expect(e.mensagem, 'Dados inválidos.');
    });

    test('503 pje_limite → mensagem fixa', () async {
      final e = await erroDe(
        cliente(
          (_) async => json({
            'detail': {'codigo': 'pje_limite', 'mensagem': 'x'},
          }, 503),
        ).get('/busca'),
      );
      expect(e.codigo, CodigosErro.pjeLimite);
      expect(e.mensagem, 'O PJe pediu para esperar. Tente em instantes.');
    });

    test('502 pje_indisponivel usa a mensagem do servidor', () async {
      final e = await erroDe(
        cliente(
          (_) async => json({
            'detail': {
              'codigo': 'pje_indisponivel',
              'mensagem': 'PJe fora do ar.',
            },
          }, 502),
        ).get('/busca'),
      );
      expect(e.codigo, CodigosErro.pjeIndisponivel);
      expect(e.mensagem, 'PJe fora do ar.');
    });

    test('502 em HTML (nginx sem backend) → servidor não respondeu', () async {
      final e = await erroDe(
        cliente((_) async => http.Response('<html>Bad Gateway</html>', 502))
            .get('/perfis'),
      );
      expect(e.codigo, CodigosErro.semConexao);
    });

    test('falha de rede → sem_conexao', () async {
      final e = await erroDe(
        cliente((_) async => throw http.ClientException('Connection refused'))
            .get('/saude'),
      );
      expect(e.codigo, CodigosErro.semConexao);
      expect(e.mensagem, 'Servidor fora do ar ou endereço errado.');
    });

    test('200 com HTML (endereço errado) → resposta_invalida', () async {
      final e = await erroDe(
        cliente((_) async => http.Response('<html></html>', 200)).get('/saude'),
      );
      expect(e.codigo, CodigosErro.respostaInvalida);
    });

    test('tempo esgotado', () async {
      final c = ApiClient(
        servidor: 'x',
        chave: 'k',
        tempoLimite: const Duration(milliseconds: 10),
        cliente: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return json({}, 200);
        }),
      );
      final e = await erroDe(c.get('/saude'));
      expect(e.codigo, CodigosErro.tempoEsgotado);
    });

    test('endereço inválido', () async {
      final c = ApiClient(
        servidor: 'http://',
        chave: 'k',
        cliente: MockClient((_) async => json({}, 200)),
      );
      final e = await erroDe(c.get('/saude'));
      expect(e.codigo, CodigosErro.enderecoInvalido);
    });
  });
}
