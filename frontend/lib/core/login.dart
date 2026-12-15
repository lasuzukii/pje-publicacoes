import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;

import 'erros.dart';

/// Dados da tela de entrada do Amazon Cognito, informados pelo servidor em
/// `GET /api/saude` (campo `login`). Null = servidor só com chave de acesso.
class ConfigLogin {
  const ConfigLogin({
    required this.dominio,
    required this.clienteId,
    this.regiao = '',
    this.servidor,
  });

  final String dominio;
  final String clienteId;
  final String regiao;

  /// Endereço HTTPS do servidor. Com login, o app usa este endereço (o token
  /// não pode trafegar em http).
  final String? servidor;

  static ConfigLogin? fromJson(Object? j) {
    if (j is! Map) return null;
    final dominio = (j['dominio'] as String? ?? '').trim();
    final cliente = (j['cliente_id'] as String? ?? '').trim();
    if (dominio.isEmpty || cliente.isEmpty) return null;
    return ConfigLogin(
      dominio: dominio.replaceAll(RegExp(r'^https?://'), ''),
      clienteId: cliente,
      regiao: j['regiao'] as String? ?? '',
      servidor: j['servidor'] as String?,
    );
  }

  Map<String, Object?> toJson() => {
    'dominio': dominio,
    'cliente_id': clienteId,
    'regiao': regiao,
    'servidor': servidor,
  };
}

/// Tokens da sessão. O `idToken` vai no cabeçalho `Authorization` e vale
/// 1 hora; o `refreshToken` renova sem pedir o login de novo.
class Tokens {
  const Tokens({
    required this.idToken,
    required this.refreshToken,
    required this.expiraEm,
  });

  final String idToken;
  final String refreshToken;
  final DateTime expiraEm;

  /// Considera vencido 2 minutos antes, para não falhar no meio do caminho.
  bool get vencido =>
      DateTime.now().isAfter(expiraEm.subtract(const Duration(minutes: 2)));

  Map<String, Object?> toJson() => {
    'id_token': idToken,
    'refresh_token': refreshToken,
    'expira_em': expiraEm.toIso8601String(),
  };

  static Tokens? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id_token'] as String?;
    final refresh = j['refresh_token'] as String?;
    final expira = DateTime.tryParse(j['expira_em'] as String? ?? '');
    if (id == null || refresh == null || expira == null) return null;
    return Tokens(idToken: id, refreshToken: refresh, expiraEm: expira);
  }
}

/// Como a pessoa quer entrar.
enum ProvedorLogin { google, email }

/// Login com o Cognito. As telas e o [SessaoController] só conhecem esta
/// interface; os testes usam uma versão falsa.
abstract interface class ServicoLogin {
  /// Abre a tela de entrada (navegador) e devolve os tokens.
  /// Lança [LoginCancelado] se a pessoa fechar a janela.
  /// [outraConta]: pede para escolher a conta (entrar com outro e-mail sem
  /// sair da atual).
  Future<Tokens> entrar(
    ConfigLogin cfg,
    ProvedorLogin provedor, {
    bool outraConta = false,
  });

  /// Troca o refresh token por um id token novo. Lança [ApiException]
  /// `sessao_expirada` quando o refresh token não vale mais.
  Future<Tokens> renovar(ConfigLogin cfg, Tokens tokens);

  /// Invalida o refresh token no Cognito (melhor esforço).
  Future<void> sair(ConfigLogin cfg, Tokens tokens);
}

class LoginCancelado implements Exception {
  const LoginCancelado();
}

/// Implementação real: OAuth 2 "authorization code" com PKCE na tela de
/// entrada do Cognito (managed login, em português), sem segredo no app.
class LoginCognito implements ServicoLogin {
  LoginCognito({http.Client? cliente}) : _http = cliente ?? http.Client();

  final http.Client _http;

  /// Porta fixa do Windows: o Cognito precisa conhecer o endereço de volta.
  static const portaWindows = 43823;

  /// Endereço de volta, cadastrado no Cognito (deploy/aws/cognito.yaml).
  static String enderecoDeVolta() {
    if (kIsWeb) return '${Uri.base.origin}/auth.html';
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      return 'http://localhost:$portaWindows/';
    }
    return 'dignissimo://login';
  }

  static String _esquemaDeVolta() {
    if (kIsWeb) return Uri.base.scheme;
    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      return 'http://localhost:$portaWindows';
    }
    return 'dignissimo';
  }

  static String _aleatorio(int n) {
    final r = Random.secure();
    return base64UrlEncode(List<int>.generate(n, (_) => r.nextInt(256)))
        .replaceAll('=', '');
  }

  @override
  Future<Tokens> entrar(
    ConfigLogin cfg,
    ProvedorLogin provedor, {
    bool outraConta = false,
  }) async {
    final verificador = _aleatorio(48);
    final desafio = base64UrlEncode(
      sha256.convert(ascii.encode(verificador)).bytes,
    ).replaceAll('=', '');
    final estado = _aleatorio(16);
    final volta = enderecoDeVolta();
    final url = Uri.https(cfg.dominio, '/oauth2/authorize', {
      'response_type': 'code',
      'client_id': cfg.clienteId,
      'redirect_uri': volta,
      'scope': 'openid email profile',
      'code_challenge': desafio,
      'code_challenge_method': 'S256',
      'state': estado,
      'lang': 'pt-BR',
      if (provedor == ProvedorLogin.google) 'identity_provider': 'Google',
      // outra conta: o Cognito e o Google não entram direto na última usada
      if (outraConta)
        'prompt': provedor == ProvedorLogin.google ? 'select_account' : 'login',
    });
    final String resultado;
    try {
      resultado = await FlutterWebAuth2.authenticate(
        url: url.toString(),
        callbackUrlScheme: _esquemaDeVolta(),
        // o Google não aceita login dentro de uma janela embutida no app
        options: const FlutterWebAuth2Options(useWebview: false),
      );
    } catch (_) {
      throw const LoginCancelado();
    }
    final volta2 = Uri.parse(resultado);
    final erro =
        volta2.queryParameters['error_description'] ??
        volta2.queryParameters['error'];
    if (erro != null) {
      throw ApiException(
        CodigosErro.sessaoExpirada,
        'Não foi possível entrar: $erro',
      );
    }
    final codigo = volta2.queryParameters['code'];
    if (codigo == null || volta2.queryParameters['state'] != estado) {
      throw const LoginCancelado();
    }
    return _token(cfg, {
      'grant_type': 'authorization_code',
      'client_id': cfg.clienteId,
      'code': codigo,
      'redirect_uri': volta,
      'code_verifier': verificador,
    });
  }

  @override
  Future<Tokens> renovar(ConfigLogin cfg, Tokens tokens) => _token(cfg, {
    'grant_type': 'refresh_token',
    'client_id': cfg.clienteId,
    'refresh_token': tokens.refreshToken,
  }, refreshAnterior: tokens.refreshToken);

  Future<Tokens> _token(
    ConfigLogin cfg,
    Map<String, String> corpo, {
    String? refreshAnterior,
  }) async {
    final http.Response resp;
    try {
      resp = await _http
          .post(Uri.https(cfg.dominio, '/oauth2/token'), body: corpo)
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw ApiException.servidorForaDoAr;
    }
    if (resp.statusCode == 400 || resp.statusCode == 401) {
      throw const ApiException(
        CodigosErro.sessaoExpirada,
        MensagensErro.sessaoExpirada,
      );
    }
    if (resp.statusCode != 200) {
      throw ApiException(
        CodigosErro.erroServidor,
        'O login respondeu com erro (HTTP ${resp.statusCode}). Tente de novo.',
        status: resp.statusCode,
      );
    }
    final j = jsonDecode(resp.body) as Map<String, dynamic>;
    final segundos = (j['expires_in'] as num?)?.toInt() ?? 3600;
    return Tokens(
      idToken: j['id_token'] as String,
      refreshToken: j['refresh_token'] as String? ?? refreshAnterior ?? '',
      expiraEm: DateTime.now().add(Duration(seconds: segundos)),
    );
  }

  @override
  Future<void> sair(ConfigLogin cfg, Tokens tokens) async {
    try {
      await _http
          .post(
            Uri.https(cfg.dominio, '/oauth2/revoke'),
            body: {'token': tokens.refreshToken, 'client_id': cfg.clienteId},
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // sem internet: os tokens já saem do aparelho de qualquer jeito
    }
  }
}
