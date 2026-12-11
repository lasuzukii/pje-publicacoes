import 'package:flutter/foundation.dart';

import '../../core/api_client.dart';
import '../../core/config_store.dart';
import '../../core/erros.dart';
import '../../data/models/perfil.dart';
import '../../data/repositories/fake_pje_repository.dart';
import '../../data/repositories/http_pje_repository.dart';
import '../../data/repositories/pje_repository.dart';

/// Em que ponto do fluxo de entrada o app está (ver F1 em docs/ARQUITETURA.md).
enum EtapaSessao { iniciando, configuracao, erroConexao, novoPerfil, pronto }

typedef CriarRepositorio = PjeRepository Function(String servidor, String chave);

PjeRepository criarRepositorioHttp(String servidor, String chave) =>
    HttpPjeRepository(ApiClient(servidor: servidor, chave: chave));

PjeRepository criarRepositorioDemo() =>
    FakePjeRepository(atraso: const Duration(milliseconds: 350));

/// Estado global do app: conexão, perfis e perfil escolhido.
class SessaoController extends ChangeNotifier {
  SessaoController({
    required this._config,
    this._criarRepositorio = criarRepositorioHttp,
    this._criarDemo = criarRepositorioDemo,
  });

  final ConfigStore _config;
  final CriarRepositorio _criarRepositorio;
  final PjeRepository Function() _criarDemo;

  EtapaSessao _etapa = EtapaSessao.iniciando;
  EtapaSessao get etapa => _etapa;

  PjeRepository? _repo;
  PjeRepository get repo => _repo!;
  bool get conectado => _repo != null;

  bool _modoDemo = false;
  bool get modoDemo => _modoDemo;

  String get servidor => _config.servidor ?? '';
  String get chave => _config.chave;

  List<Perfil> _perfis = const [];
  List<Perfil> get perfis => _perfis;

  Perfil? _perfil;
  Perfil get perfil => _perfil!;
  Perfil? get perfilOuNulo => _perfil;

  ApiException? _erro;
  /// Erro que levou a [EtapaSessao.erroConexao] ou à configuração.
  ApiException? get erro => _erro;

  /// Muda sempre que dados de publicações mudam em massa (sincronizar,
  /// marcar todas, trocar de perfil). As telas recarregam quando muda.
  int _versaoDados = 0;
  int get versaoDados => _versaoDados;

  bool get podeVoltarDaConfiguracao => _repo != null && _perfil != null;

  void _ir(EtapaSessao e) {
    _etapa = e;
    notifyListeners();
  }

  /// Decide a primeira tela.
  Future<void> iniciar() async {
    _erro = null;
    _ir(EtapaSessao.iniciando);
    if (_config.modoDemo) {
      _modoDemo = true;
      _repo = _criarDemo();
    } else if (_config.servidor == null) {
      _ir(EtapaSessao.configuracao);
      return;
    } else {
      _modoDemo = false;
      _repo = _criarRepositorio(_config.servidor!, _config.chave);
    }
    try {
      await _carregarPerfis();
    } on ApiException catch (e) {
      _erro = e;
      _ir(e.chaveInvalida ? EtapaSessao.configuracao : EtapaSessao.erroConexao);
    }
  }

  Future<void> _carregarPerfis() async {
    final lista = await repo.listarPerfis();
    _perfis = lista;
    if (lista.isEmpty) {
      _perfil = null;
      _ir(EtapaSessao.novoPerfil);
      return;
    }
    final salvo = _config.perfilId;
    _perfil = lista.firstWhere((p) => p.id == salvo, orElse: () => lista.first);
    _versaoDados++;
    _ir(EtapaSessao.pronto);
  }

  /// "Testar e conectar": valida servidor e chave. Lança [ApiException].
  Future<void> conectar(String servidor, String chave) async {
    final s = ApiClient.normalizarServidor(servidor);
    if (s.isEmpty) {
      throw const ApiException(
          CodigosErro.enderecoInvalido, 'Informe o endereço do servidor.');
    }
    final novo = _criarRepositorio(s, chave.trim());
    await novo.saude();
    await novo.listarPerfis(); // valida a chave
    await _config.salvarConexao(s, chave.trim());
    _repo = novo;
    _modoDemo = false;
    _erro = null;
    await _carregarPerfis();
  }

  Future<void> entrarModoDemo() async {
    await _config.salvarModoDemo(true);
    _modoDemo = true;
    _repo = _criarDemo();
    _erro = null;
    await _carregarPerfis();
  }

  void abrirConfiguracao() => _ir(EtapaSessao.configuracao);

  void voltarDaConfiguracao() {
    if (podeVoltarDaConfiguracao) _ir(EtapaSessao.pronto);
  }

  Future<void> escolherPerfil(Perfil p) async {
    _perfil = p;
    await _config.salvarPerfil(p.id);
    _versaoDados++;
    _ir(EtapaSessao.pronto);
  }

  Future<Perfil> criarPerfil(PerfilEntrada entrada) async {
    final p = await repo.criarPerfil(entrada);
    _perfis = [..._perfis, p];
    await escolherPerfil(p);
    return p;
  }

  Future<void> atualizarPerfil(PerfilEntrada entrada) async {
    final p = await repo.atualizarPerfil(perfil.id, entrada);
    _perfis = [for (final x in _perfis) x.id == p.id ? p : x];
    _perfil = p;
    notifyListeners();
  }

  Future<void> excluirPerfilAtual() async {
    await repo.excluirPerfil(perfil.id);
    await _config.salvarPerfil(null);
    await _carregarPerfis();
  }

  /// Relê contagens (não lidas, total) do perfil atual. Falhas são ignoradas.
  Future<void> atualizarContadores() async {
    final atual = _perfil;
    if (atual == null) return;
    try {
      final p = await repo.obterPerfil(atual.id);
      if (_perfil?.id != p.id) return;
      _perfil = p;
      _perfis = [for (final x in _perfis) x.id == p.id ? p : x];
      notifyListeners();
    } on ApiException {
      // contador é só informativo
    }
  }

  /// Avisa todas as telas que os dados mudaram (e relê contadores).
  Future<void> dadosAlterados() async {
    _versaoDados++;
    notifyListeners();
    await atualizarContadores();
  }

  Future<void> recarregarPerfis() async {
    final lista = await repo.listarPerfis();
    _perfis = lista;
    notifyListeners();
  }
}
