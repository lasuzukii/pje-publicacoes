import 'dart:async';

import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:flutter/foundation.dart';

import '../../core/api_client.dart';
import '../../core/armazenamento_local.dart';
import '../../core/config_store.dart';
import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/voz.dart';
import '../../data/models/pasta.dart';
import '../../data/models/perfil.dart';
import '../../data/models/publicacao.dart';
import '../../data/repositories/cache_pje_repository.dart';
import '../../data/repositories/fake_pje_repository.dart';
import '../../data/repositories/http_pje_repository.dart';
import '../../data/repositories/pje_repository.dart';

/// Em que ponto do fluxo de entrada o app está (ver F1 em docs/ARQUITETURA.md).
enum EtapaSessao { iniciando, configuracao, erroConexao, novoPerfil, pronto }

typedef CriarRepositorio = PjeRepository Function(
  String servidor,
  String chave,
);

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
    this._armazenamento,
  });

  /// Onde guardar a cópia offline. Sem ele, o app não funciona offline.
  final ArmazenamentoLocal? _armazenamento;

  final ConfigStore _config;
  final CriarRepositorio _criarRepositorio;
  final PjeRepository Function() _criarDemo;

  PjeRepository _montar(String servidor, String chave) {
    final base = _criarRepositorio(servidor, chave);
    final arm = _armazenamento;
    if (arm == null || base is CachePjeRepository) return base;
    return CachePjeRepository(base, arm, espaco: servidor);
  }

  void _usar(PjeRepository novo) {
    final antigo = _repo;
    if (antigo is EstadoConexao) {
      (antigo as EstadoConexao).removeListener(_conexaoMudou);
    }
    _repo = novo;
    if (novo is EstadoConexao) {
      (novo as EstadoConexao).addListener(_conexaoMudou);
    }
    _estavaOffline = false;
    _pendentesAntes = pendentes;
    _recusadasAntes = _conexao?.recusadas ?? 0;
  }

  bool _estavaOffline = false;
  int _pendentesAntes = 0;
  int _recusadasAntes = 0;

  void _conexaoMudou() {
    final agora = offline;
    final voltou = _estavaOffline && !agora;
    // A fila acabou de ser enviada: os números do servidor mudaram.
    final filaEnviada = !agora && _pendentesAntes > 0 && pendentes == 0;
    final recusadas = _conexao?.recusadas ?? 0;
    if (recusadas > _recusadasAntes) {
      final n = recusadas - _recusadasAntes;
      _avisoFila = n == 1
          ? 'O servidor recusou 1 alteração feita sem internet. '
                'Confira a publicação e faça de novo.'
          : 'O servidor recusou $n alterações feitas sem internet. '
                'Confira as publicações e faça de novo.';
    }
    _recusadasAntes = recusadas;
    _estavaOffline = agora;
    _pendentesAntes = pendentes;
    notifyListeners();
    if (voltou || filaEnviada) unawaited(dadosAlterados());
  }

  /// Aviso para mostrar uma vez (ex.: alteração offline recusada).
  String? _avisoFila;
  String? pegarAvisoFila() {
    final a = _avisoFila;
    _avisoFila = null;
    return a;
  }

  EstadoConexao? get _conexao =>
      _repo is EstadoConexao ? _repo as EstadoConexao : null;

  /// Sem conexão com o servidor: mostrando dados guardados no aparelho.
  bool get offline => _conexao?.offline ?? false;
  DateTime? get salvoEm => _conexao?.salvoEm;
  int get pendentes => _conexao?.pendentes ?? 0;

  Future<bool> tentarReconectar() async =>
      await _conexao?.tentarReconectar() ?? true;

  EtapaSessao _etapa = EtapaSessao.iniciando;
  EtapaSessao get etapa => _etapa;

  PjeRepository? _repo;
  PjeRepository get repo => _repo!;
  bool get conectado => _repo != null;

  bool _modoDemo = false;
  bool get modoDemo => _modoDemo;

  String get servidor => _config.servidor ?? '';

  /// Aparência escolhida neste aparelho: claro, escuro ou o do sistema.
  ThemeMode get modoTema => switch (_config.tema) {
    'claro' => ThemeMode.light,
    'escuro' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  Future<void> escolherModoTema(ThemeMode m) async {
    await _config.salvarTema(switch (m) {
      ThemeMode.light => 'claro',
      ThemeMode.dark => 'escuro',
      ThemeMode.system => 'sistema',
    });
    notifyListeners();
  }

  /// Tamanho da letra neste aparelho (1 = o do sistema).
  double get tamanhoLetra => _config.tamanhoLetra;

  Future<void> escolherTamanhoLetra(double v) async {
    await _config.salvarTamanhoLetra(v);
    notifyListeners();
  }

  String get chave => _config.chave;

  List<Perfil> _perfis = const [];
  List<Perfil> get perfis => _perfis;

  Perfil? _perfil;
  Perfil get perfil => _perfil!;
  Perfil? get perfilOuNulo => _perfil;

  /// "Procurar no Diário oficial": leva o termo para a aba Geral.
  String? _buscaPendente;
  int _pedidoBusca = 0;
  int get pedidoBusca => _pedidoBusca;

  void pedirBuscaNoPje(String termo) {
    _buscaPendente = termo.trim();
    _pedidoBusca++;
    notifyListeners();
  }

  /// A aba de busca pega o termo pedido (uma vez só).
  String? pegarBuscaPendente() {
    final t = _buscaPendente;
    _buscaPendente = null;
    return t;
  }

  /// Estagiário do perfil atual (define cor e voz do app).
  Estagiario get estagiario => _perfil?.estagiario ?? Estagiario.padrao;

  /// Salva o estagiário (nome, desenho e cor) do perfil atual no servidor.
  Future<void> escolherEstagiario(Estagiario e) async {
    final p = perfil;
    await atualizarPerfil(
      PerfilEntrada(
        nome: p.nome,
        oabNumero: p.oabNumero,
        oabUf: p.oabUf,
        email: p.email,
        receberEmail: p.receberEmail,
        estagiario: e,
        resumoHora: p.resumoHora,
        tratamento: p.tratamento,
      ),
    );
  }

  @override
  void notifyListeners() {
    // As falas do estagiário seguem o tratamento do perfil atual.
    Voz.tratamento = _perfil?.tratamento ?? Tratamento.doutor;
    super.notifyListeners();
  }

  ApiException? _erro;

  /// Erro que levou a [EtapaSessao.erroConexao] ou à configuração.
  ApiException? get erro => _erro;

  /// Muda sempre que dados de publicações mudam em massa (sincronizar,
  /// marcar todas, trocar de perfil). As telas recarregam quando muda.
  int _versaoDados = 0;
  int get versaoDados => _versaoDados;

  /// Muda quando publicações são salvas/removidas ou trocam de pasta.
  int _versaoSalvas = 0;
  int get versaoSalvas => _versaoSalvas;

  void salvasAlteradas() {
    _versaoSalvas++;
    notifyListeners();
    unawaited(carregarPastas());
    unawaited(atualizarContadores());
  }

  /// Publicações alteradas (lida, salva, anotação, pastas). Todas as listas
  /// abertas ouvem e trocam o cartão na hora, sem recarregar.
  final _alteracoes = StreamController<Publicacao>.broadcast();
  Stream<Publicacao> get alteracoes => _alteracoes.stream;

  /// Avisa as outras abas e relê os contadores (não lidas, salvas).
  void publicacaoAlterada(Publicacao p) {
    if (!_alteracoes.isClosed) _alteracoes.add(p);
    unawaited(atualizarContadores());
  }

  @override
  void dispose() {
    _alteracoes.close();
    super.dispose();
  }

  /// Pastas do perfil atual (os nomes aparecem como etiquetas nas publicações).
  List<Pasta> _pastas = const [];
  List<Pasta> get pastas => _pastas;

  /// Relê as pastas. Falhas são ignoradas (as etiquetas só somem).
  Future<void> carregarPastas() async {
    final p = _perfil;
    if (p == null || _repo == null) return;
    try {
      definirPastas(await repo.listarPastas(p.id));
    } on ApiException {
      // só informativo
    }
  }

  void definirPastas(List<Pasta> pastas) {
    _pastas = List.unmodifiable(pastas);
    notifyListeners();
  }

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
      _usar(_criarDemo());
    } else if (_config.servidor == null) {
      _ir(EtapaSessao.configuracao);
      return;
    } else {
      _modoDemo = false;
      _usar(_montar(_config.servidor!, _config.chave));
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
    _preCarregar();
    unawaited(carregarPastas());
  }

  /// "Testar e conectar": valida servidor e chave. Lança [ApiException].
  Future<void> conectar(String servidor, String chave) async {
    final s = ApiClient.normalizarServidor(servidor);
    if (s.isEmpty) {
      throw const ApiException(
        CodigosErro.enderecoInvalido,
        'Informe o endereço do servidor.',
      );
    }
    final novo = _montar(s, chave.trim());
    await novo.saude();
    await novo.listarPerfis(); // valida a chave
    await _config.salvarConexao(s, chave.trim());
    _usar(novo);
    _modoDemo = false;
    _erro = null;
    await _carregarPerfis();
  }

  Future<void> entrarModoDemo() async {
    await _config.salvarModoDemo(true);
    _modoDemo = true;
    _usar(_criarDemo());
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
    _pastas = const [];
    _ir(EtapaSessao.pronto);
    _preCarregar();
    unawaited(carregarPastas());
  }

  /// Guarda no aparelho o histórico recente do perfil (para o modo offline).
  void _preCarregar() {
    final r = _repo;
    final p = _perfil;
    if (r is CachePjeRepository && p != null && !r.offline) {
      unawaited(r.preCarregar(p.id));
    }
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
