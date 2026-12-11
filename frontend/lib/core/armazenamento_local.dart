import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// Guarda textos (JSON) no aparelho, por chave. Usado pelo modo offline.
/// No Windows/Android/iOS grava em arquivo; na web, no IndexedDB.
abstract interface class ArmazenamentoLocal {
  Future<String?> ler(String chave);
  Future<void> gravar(String chave, String valor);
  Future<void> apagar(String chave);
}

class ArmazenamentoMemoria implements ArmazenamentoLocal {
  final Map<String, String> dados = {};

  @override
  Future<String?> ler(String chave) async => dados[chave];

  @override
  Future<void> gravar(String chave, String valor) async => dados[chave] = valor;

  @override
  Future<void> apagar(String chave) async => dados.remove(chave);
}

class ArmazenamentoHive implements ArmazenamentoLocal {
  ArmazenamentoHive._(this._caixa);
  final Box<String> _caixa;

  static Future<ArmazenamentoLocal> abrir() async {
    try {
      await Hive.initFlutter('pje_publicacoes');
      return ArmazenamentoHive._(await Hive.openBox<String>('cache'));
    } catch (_) {
      // Sem armazenamento (ex.: navegador em modo privado): segue sem offline.
      return ArmazenamentoMemoria();
    }
  }

  @override
  Future<String?> ler(String chave) async => _caixa.get(chave);

  @override
  Future<void> gravar(String chave, String valor) => _caixa.put(chave, valor);

  @override
  Future<void> apagar(String chave) => _caixa.delete(chave);
}
