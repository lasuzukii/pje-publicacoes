import 'dart:async';
import 'dart:convert';

import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'erros.dart';
import 'formatos.dart';

/// Entrega o token de login (`Authorization: Bearer`). Com [renovar], troca
/// por um novo (depois de um 401). Devolve null quando não há login.
typedef FonteToken = Future<String?> Function({bool renovar});

/// Único ponto do app que faz HTTP. Põe o token de login (ou a `X-API-Key`),
/// monta a URL `<servidor>/api/...` e converte erros do contrato em [ApiException].
class ApiClient {
  ApiClient({
    required String servidor,
    required this.chave,
    this.token,
    http.Client? cliente,
    this.tempoLimite = const Duration(seconds: 60),
  }) : servidor = normalizarServidor(servidor),
       _cliente = cliente ?? http.Client();

  final String servidor;
  final String chave;
  final FonteToken? token;
  final Duration tempoLimite;
  final http.Client _cliente;

  /// Aceita "52.67.160.198", "http://x/", "http://x/api" → "http://x".
  static String normalizarServidor(String s) {
    var v = s.trim();
    if (v.isEmpty) return v;
    if (!v.contains('://')) v = 'http://$v';
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    if (v.endsWith('/api')) v = v.substring(0, v.length - 4);
    return v;
  }

  Uri montarUri(String caminho, [Map<String, Object?>? parametros]) {
    final Uri base;
    try {
      base = Uri.parse('$servidor/api');
      if (!base.hasScheme || base.host.isEmpty) throw const FormatException();
    } on FormatException {
      throw const ApiException(
        CodigosErro.enderecoInvalido,
        MensagensErro.enderecoInvalido,
      );
    }
    final query = <String, String>{};
    parametros?.forEach((k, v) {
      if (v == null) return;
      if (v is String && v.trim().isEmpty) return;
      query[k] = switch (v) {
        DateTime d => dataApi(d),
        bool b => b ? 'true' : 'false',
        _ => v.toString().trim(),
      };
    });
    return base.replace(
      path: '${base.path}$caminho',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  Future<dynamic> get(
    String caminho, {
    Map<String, Object?>? parametros,
    Duration? tempoLimite,
  }) => _enviar('GET', caminho, parametros: parametros, tempo: tempoLimite);

  Future<dynamic> post(
    String caminho, {
    Map<String, Object?>? parametros,
    Object? corpo,
    Duration? tempoLimite,
  }) => _enviar(
    'POST',
    caminho,
    parametros: parametros,
    corpo: corpo,
    tempo: tempoLimite,
  );

  Future<dynamic> put(String caminho, {Object? corpo}) =>
      _enviar('PUT', caminho, corpo: corpo);

  Future<dynamic> patch(String caminho, {Object? corpo}) =>
      _enviar('PATCH', caminho, corpo: corpo);

  Future<dynamic> delete(String caminho) => _enviar('DELETE', caminho);

  Future<dynamic> _enviar(
    String metodo,
    String caminho, {
    Map<String, Object?>? parametros,
    Object? corpo,
    Duration? tempo,
  }) async {
    final uri = montarUri(caminho, parametros);
    http.Request montar() {
      final req = http.Request(metodo, uri)
        ..headers['Accept'] = 'application/json';
      if (corpo != null) {
        req.headers['Content-Type'] = 'application/json; charset=utf-8';
        req.bodyBytes = utf8.encode(jsonEncode(corpo));
      }
      return req;
    }

    final resp = await _executarComLogin(montar, tempo);
    return _lerJson(resp);
  }

  /// Envia um arquivo (multipart, campo [campo]) e devolve o JSON da resposta.
  Future<dynamic> enviarArquivo(
    String caminho, {
    required String campo,
    required String nome,
    required List<int> bytes,
    String tipo = 'application/octet-stream',
    Map<String, String> campos = const {},
    Duration? tempoLimite,
  }) async {
    http.MultipartRequest montar() =>
        http.MultipartRequest('POST', montarUri(caminho))
          ..headers['Accept'] = 'application/json'
          ..fields.addAll(campos)
          ..files.add(
            http.MultipartFile.fromBytes(
              campo,
              bytes,
              filename: nome,
              contentType: _tipoMidia(tipo),
            ),
          );
    final resp = await _executarComLogin(
      montar,
      tempoLimite ?? const Duration(minutes: 2),
    );
    return _lerJson(resp);
  }

  /// Baixa um arquivo (bytes crus).
  Future<Uint8List> baixar(String caminho, {Duration? tempoLimite}) async {
    final resp = await _executarComLogin(
      () => http.Request('GET', montarUri(caminho)),
      tempoLimite ?? const Duration(minutes: 2),
    );
    if (resp.statusCode >= 200 && resp.statusCode < 300) return resp.bodyBytes;
    _lerJson(resp);
    return resp.bodyBytes;
  }

  static MediaType? _tipoMidia(String tipo) {
    try {
      return MediaType.parse(tipo);
    } on FormatException {
      return null;
    }
  }

  /// Põe as credenciais e envia. Se o token venceu (401), renova uma vez e
  /// repete o pedido.
  Future<http.Response> _executarComLogin(
    http.BaseRequest Function() montar,
    Duration? tempo,
  ) async {
    Future<http.Response> enviar({bool renovar = false}) async {
      final req = montar();
      final t = token == null ? null : await token!(renovar: renovar);
      if (t != null && t.isNotEmpty) req.headers['Authorization'] = 'Bearer $t';
      if (chave.isNotEmpty) req.headers['X-API-Key'] = chave;
      return _executar(req, tempo);
    }

    final resp = await enviar();
    if (resp.statusCode == 401 && token != null) {
      return enviar(renovar: true);
    }
    return resp;
  }

  Future<http.Response> _executar(http.BaseRequest req, Duration? tempo) async {
    try {
      final streamed = await _cliente.send(req).timeout(tempo ?? tempoLimite);
      return await http.Response.fromStream(streamed)
          .timeout(tempo ?? tempoLimite);
    } on TimeoutException {
      throw const ApiException(
        CodigosErro.tempoEsgotado,
        MensagensErro.tempoEsgotado,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      // http.ClientException, SocketException, erros de CORS no navegador...
      throw ApiException.servidorForaDoAr;
    }
  }

  dynamic _lerJson(http.Response resp) {
    final corpoTexto = utf8.decode(resp.bodyBytes, allowMalformed: true);
    dynamic json;
    var jsonValido = true;
    if (corpoTexto.trim().isEmpty) {
      json = null;
    } else {
      try {
        json = jsonDecode(corpoTexto);
      } on FormatException {
        jsonValido = false;
      }
    }

    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      if (!jsonValido) {
        throw ApiException(
          CodigosErro.respostaInvalida,
          MensagensErro.respostaInvalida,
          status: resp.statusCode,
        );
      }
      return json;
    }
    throw erroDaResposta(resp.statusCode, jsonValido ? json : null);
  }

  /// Traduz uma resposta de erro do servidor (ver tabela em docs/API.md).
  static ApiException erroDaResposta(int status, dynamic json) {
    final detail = json is Map ? json['detail'] : null;
    String? codigo;
    String? mensagem;
    var detalheLista = false;
    if (detail is Map) {
      codigo = detail['codigo'] as String?;
      mensagem = detail['mensagem'] as String?;
    } else if (detail is List) {
      detalheLista = true;
    } else if (detail is String && detail.isNotEmpty) {
      mensagem = detail;
    }

    switch (status) {
      case 401
          when codigo == CodigosErro.sessaoExpirada ||
              codigo == CodigosErro.loginNecessario:
        return ApiException(
          codigo!,
          mensagem ?? MensagensErro.sessaoExpirada,
          status: status,
        );
      case 401:
        return ApiException(
          CodigosErro.chaveInvalida,
          MensagensErro.chaveInvalida,
          status: status,
        );
      case 404:
        return ApiException(
          codigo ?? CodigosErro.naoEncontrado,
          MensagensErro.naoEncontrado,
          status: status,
        );
      case 422:
        return ApiException(
          codigo ?? CodigosErro.parametrosInvalidos,
          detalheLista
              ? MensagensErro.dadosInvalidos
              : (mensagem ?? MensagensErro.dadosInvalidos),
          status: status,
        );
      case 503 when codigo == CodigosErro.pjeLimite || codigo == null:
        return ApiException(
          CodigosErro.pjeLimite,
          MensagensErro.pjeLimite,
          status: status,
        );
      case 502:
        if (codigo == null && mensagem == null) {
          // nginx sem backend devolve 502 em HTML.
          return ApiException(
            CodigosErro.semConexao,
            'O servidor não respondeu. Tente em instantes.',
            status: status,
          );
        }
        return ApiException(
          codigo ?? CodigosErro.pjeIndisponivel,
          mensagem ?? MensagensErro.pjeIndisponivel,
          status: status,
        );
    }
    return ApiException(
      codigo ?? CodigosErro.erroServidor,
      mensagem ?? 'Erro no servidor (HTTP $status). Tente de novo.',
      status: status,
    );
  }

  void fechar() => _cliente.close();
}
