import 'package:material_ui/material_ui.dart';

import '../data/models/publicacao.dart';

/// Seleção de várias publicações numa lista (segurar o dedo num cartão ou
/// tocar em "Selecionar"). Guarda a publicação inteira para as ações em
/// lote (ZIP, PDF, pasta, compartilhar).
class SelecaoPublicacoes extends ChangeNotifier {
  bool _ativa = false;
  final Map<int, Publicacao> _itens = {};

  /// Está no modo de seleção (mesmo com nada marcado).
  bool get ativa => _ativa;
  int get total => _itens.length;
  List<Publicacao> get publicacoes => List.unmodifiable(_itens.values);
  bool contem(Publicacao p) => _itens.containsKey(p.id);

  void entrar() {
    if (_ativa) return;
    _ativa = true;
    notifyListeners();
  }

  void sair() {
    if (!_ativa && _itens.isEmpty) return;
    _ativa = false;
    _itens.clear();
    notifyListeners();
  }

  /// Marca ou desmarca; marcar a primeira já entra no modo de seleção.
  void alternar(Publicacao p) {
    _ativa = true;
    if (_itens.remove(p.id) == null) _itens[p.id] = p;
    notifyListeners();
  }

  /// Marca todas de [lista]; se já estavam todas marcadas, desmarca.
  void alternarTodas(List<Publicacao> lista) {
    _ativa = true;
    if (lista.every(contem)) {
      for (final p in lista) {
        _itens.remove(p.id);
      }
    } else {
      for (final p in lista) {
        _itens[p.id] = p;
      }
    }
    notifyListeners();
  }

  /// Troca pelas versões novas (ex.: depois de pôr numa pasta).
  void atualizar(Iterable<Publicacao> novas) {
    for (final p in novas) {
      if (_itens.containsKey(p.id)) _itens[p.id] = p;
    }
    notifyListeners();
  }
}
