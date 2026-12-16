import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'login.dart';

/// Guarda no aparelho o servidor, a chave e o perfil escolhido.
class ConfigStore {
  ConfigStore(this._prefs);

  final SharedPreferences _prefs;

  static const _kServidor = 'servidor';
  static const _kChave = 'chave';
  static const _kPerfil = 'perfil_id';
  static const _kDemo = 'modo_demo';
  static const _kTema = 'tema';
  static const _kLetra = 'tamanho_letra';
  static const _kFundoClaro = 'abertura_fundo_claro';
  static const _kFundoEscuro = 'abertura_fundo_escuro';
  static const _kTokens = 'login_tokens';
  static const _kLogin = 'login_config';
  static const _kConta = 'login_conta';
  static const _kOutras = 'login_outras_contas';

  /// Outras contas que entraram neste aparelho (troca rápida): cada uma com
  /// `tokens`, `conta` e `perfil_id` (o perfil que estava aberto).
  List<Map<String, dynamic>> get outrasContas {
    final t = _prefs.getString(_kOutras);
    if (t == null) return const [];
    try {
      return [
        for (final x in jsonDecode(t) as List)
          if (x is Map<String, dynamic>) x,
      ];
    } on FormatException {
      return const [];
    }
  }

  Future<void> salvarOutrasContas(List<Map<String, Object?>> contas) =>
      contas.isEmpty
      ? _prefs.remove(_kOutras)
      : _prefs.setString(_kOutras, jsonEncode(contas));

  /// Última conta lida do servidor (para abrir sem internet).
  Map<String, dynamic>? get contaGuardada => _json(_kConta);

  Future<void> salvarConta(Map<String, Object?>? conta) async {
    if (conta == null) {
      await _prefs.remove(_kConta);
    } else {
      await _prefs.setString(_kConta, jsonEncode(conta));
    }
  }

  Map<String, dynamic>? _json(String k) {
    final t = _prefs.getString(k);
    if (t == null) return null;
    try {
      return jsonDecode(t) as Map<String, dynamic>;
    } on FormatException {
      return null;
    }
  }

  /// Sessão de login guardada no aparelho (some ao sair da conta).
  Tokens? get tokens => Tokens.fromJson(_json(_kTokens));

  /// Tela de entrada do Cognito do servidor (para renovar sem internet lenta).
  ConfigLogin? get login => ConfigLogin.fromJson(_json(_kLogin));

  Future<void> salvarLogin(ConfigLogin? cfg, Tokens? tokens) async {
    if (cfg == null) {
      await _prefs.remove(_kLogin);
    } else {
      await _prefs.setString(_kLogin, jsonEncode(cfg.toJson()));
    }
    if (tokens == null) {
      await _prefs.remove(_kTokens);
    } else {
      await _prefs.setString(_kTokens, jsonEncode(tokens.toJson()));
    }
  }

  /// Só o servidor (a chave antiga é apagada depois de importar os perfis).
  Future<void> salvarServidor(String servidor) async {
    await _prefs.setString(_kServidor, servidor);
    await _prefs.setBool(_kDemo, false);
  }

  Future<void> apagarChave() => _prefs.remove(_kChave);

  /// "sistema", "claro" ou "escuro".
  String get tema => _prefs.getString(_kTema) ?? 'sistema';

  /// Multiplica o tamanho das letras do aparelho (1 = normal).
  double get tamanhoLetra => _prefs.getDouble(_kLetra) ?? 1;

  Future<void> salvarTema(String tema) => _prefs.setString(_kTema, tema);
  Future<void> salvarTamanhoLetra(double v) => _prefs.setDouble(_kLetra, v);

  /// Fundo da abertura no tema claro e no escuro ("#RRGGBB"), da cor do
  /// último estagiário aberto. O `web/index.html` também lê estas chaves
  /// (`flutter.abertura_fundo_*` no localStorage) antes do app carregar.
  String? get fundoAberturaClaro => _prefs.getString(_kFundoClaro);
  String? get fundoAberturaEscuro => _prefs.getString(_kFundoEscuro);

  Future<void> salvarFundosAbertura(String claro, String escuro) async {
    await _prefs.setString(_kFundoClaro, claro);
    await _prefs.setString(_kFundoEscuro, escuro);
  }

  String? get servidor => _prefs.getString(_kServidor);
  String get chave => _prefs.getString(_kChave) ?? '';
  int? get perfilId => _prefs.getInt(_kPerfil);
  bool get modoDemo => _prefs.getBool(_kDemo) ?? false;

  Future<void> salvarConexao(String servidor, String chave) async {
    await _prefs.setString(_kServidor, servidor);
    await _prefs.setString(_kChave, chave);
    await _prefs.setBool(_kDemo, false);
  }

  Future<void> salvarModoDemo(bool ativo) => _prefs.setBool(_kDemo, ativo);

  Future<void> salvarPerfil(int? id) async {
    if (id == null) {
      await _prefs.remove(_kPerfil);
    } else {
      await _prefs.setInt(_kPerfil, id);
    }
  }
}
