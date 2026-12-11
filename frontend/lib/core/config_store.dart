import 'package:shared_preferences/shared_preferences.dart';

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

  /// "sistema", "claro" ou "escuro".
  String get tema => _prefs.getString(_kTema) ?? 'sistema';

  /// Multiplica o tamanho das letras do aparelho (1 = normal).
  double get tamanhoLetra => _prefs.getDouble(_kLetra) ?? 1;

  Future<void> salvarTema(String tema) => _prefs.setString(_kTema, tema);
  Future<void> salvarTamanhoLetra(double v) => _prefs.setDouble(_kLetra, v);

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
