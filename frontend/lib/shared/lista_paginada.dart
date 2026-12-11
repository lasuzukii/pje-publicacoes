import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/publicacao.dart';
import '../data/models/respostas.dart';

/// Estado de uma lista paginada de publicações (carregando, erro, itens,
/// "carregar mais"). Usado pelo histórico e pela busca ao vivo.
class ListaPaginada extends ChangeNotifier {
  ListaPaginada(this._buscar);

  Future<Pagina> Function(int pagina) _buscar;

  List<Publicacao> itens = const [];
  int total = 0;
  bool temMais = false;
  bool carregando = false;
  bool carregandoMais = false;
  bool carregouAlgumaVez = false;
  Object? erro;
  Object? erroMais;
  int _pagina = 0;
  int _geracao = 0;
  bool _descartado = false;

  set buscar(Future<Pagina> Function(int pagina) f) => _buscar = f;

  Future<void> carregar() async {
    final g = ++_geracao;
    carregando = true;
    erro = null;
    erroMais = null;
    _avisar();
    try {
      final pag = await _buscar(1);
      if (g != _geracao) return;
      itens = pag.itens;
      total = pag.total;
      temMais = pag.temMais;
      _pagina = 1;
      carregouAlgumaVez = true;
    } catch (e) {
      if (g != _geracao) return;
      erro = e;
    }
    carregando = false;
    _avisar();
  }

  Future<void> carregarMais() async {
    if (carregandoMais || !temMais || carregando) return;
    final g = _geracao;
    carregandoMais = true;
    erroMais = null;
    _avisar();
    try {
      final pag = await _buscar(_pagina + 1);
      if (g != _geracao) return;
      final ids = itens.map((p) => p.id).toSet();
      itens = [...itens, ...pag.itens.where((p) => !ids.contains(p.id))];
      temMais = pag.temMais;
      _pagina++;
    } catch (e) {
      if (g != _geracao) return;
      erroMais = e;
    }
    carregandoMais = false;
    _avisar();
  }

  StreamSubscription<Publicacao>? _sub;

  /// Troca o cartão quando a publicação muda em outra aba.
  void acompanhar(Stream<Publicacao> alteracoes) =>
      _sub ??= alteracoes.listen((p) {
        if (itens.any((x) => x.id == p.id)) substituir(p);
      });

  void substituir(Publicacao p) {
    itens = [for (final x in itens) x.id == p.id ? p : x];
    _avisar();
  }

  void limpar() {
    _geracao++;
    itens = const [];
    total = 0;
    temMais = false;
    carregando = false;
    carregouAlgumaVez = false;
    erro = null;
    _avisar();
  }

  void _avisar() {
    if (!_descartado) notifyListeners();
  }

  @override
  void dispose() {
    _descartado = true;
    _sub?.cancel();
    super.dispose();
  }
}
