import 'dart:async';

import 'package:material_ui/material_ui.dart' show Color, ThemeMode;
import 'package:flutter/foundation.dart';

import '../../core/api_client.dart';
import '../../core/armazenamento_local.dart';
import '../../core/config_store.dart';
import '../../core/constantes.dart';
import '../../core/login.dart';
import '../../data/models/conta.dart';
import '../../data/repositories/conta_repository.dart';
import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/tema.dart';
import '../../core/texto.dart';
import '../../core/voz.dart';
import '../../data/models/pasta.dart';
import '../../data/models/perfil.dart';
import '../../data/models/publicacao.dart';
import '../../data/repositories/cache_pje_repository.dart';
import '../../data/repositories/fake_pje_repository.dart';
import '../../data/repositories/http_pje_repository.dart';
import '../../data/repositories/pje_repository.dart';

/// Em que ponto do fluxo de entrada o app está (ver F1 em docs/ARQUITETURA.md).
enum EtapaSessao {
  iniciando,
  entrar,
  configuracao,
  erroConexao,
  novoPerfil,
  pronto,
}

typedef CriarRepositorio = PjeRepository Function(
  String servidor,
  String chave,
);

/// Monta o acesso às rotas de conta (`/api/conta`). [token] entrega o login.
typedef CriarRepositorioConta = ContaRepository Function(
  String servidor,
  String chave,
  FonteToken token,
);

PjeRepository criarRepositorioHttp(String servidor, String chave) =>
    HttpPjeRepository(ApiClient(servidor: servidor, chave: chave));

PjeRepository criarRepositorioDemo() =>
    FakePjeRepository(atraso: const Duration(milliseconds: 350));

/// Estado global do app: conexão, perfis e perfil escolhido.
class SessaoController extends ChangeNotifier {
  SessaoController({
    required this._config,
    this._criarRepositorio,
    this._criarDemo = criarRepositorioDemo,
    this._armazenamento,
    ServicoLogin? login,
    CriarRepositorioConta? criarConta,
    bool? lerDiarioSozinho,
  }) : _lerSozinho = lerDiarioSozinho ?? _criarRepositorio == null,
       _login = login ?? LoginCognito(),
       _criarConta =
           criarConta ??
           ((s, c, t) =>
               HttpContaRepository(ApiClient(servidor: s, chave: c, token: t)));

  final ServicoLogin _login;

  /// Lê o Diário sozinho ao abrir o app, ao trocar de perfil e ao voltar
  /// para o app (desligado nos testes, que trocam o repositório).
  final bool _lerSozinho;
  final _ultimaLeitura = <int, DateTime>{};

  /// Procura publicações novas no Diário sem a pessoa pedir (no máximo a
  /// cada 30 minutos por perfil). Achou novas: as telas recarregam.
  Future<void> lerDiarioSozinho() async {
    final p = _perfil;
    final r = _repo;
    if (!_lerSozinho || p == null || r == null || _modoDemo || offline) return;
    final agora = DateTime.now();
    final ultima = _ultimaLeitura[p.id];
    if (ultima != null && agora.difference(ultima).inMinutes < 30) return;
    _ultimaLeitura[p.id] = agora;
    try {
      final s = await r.sincronizar(p.id, dias: 3);
      if (s.novas > 0 && _perfil?.id == p.id) await dadosAlterados();
    } on ApiException {
      // sem PJe agora: tenta de novo na próxima vez
      _ultimaLeitura.remove(p.id);
    }
  }

  final CriarRepositorioConta _criarConta;

  /// Onde guardar a cópia offline. Sem ele, o app não funciona offline.
  final ArmazenamentoLocal? _armazenamento;

  final ConfigStore _config;
  final CriarRepositorio? _criarRepositorio;
  final PjeRepository Function() _criarDemo;

  PjeRepository _montar(String servidor, String chave) {
    final base =
        _criarRepositorio?.call(servidor, chave) ??
        HttpPjeRepository(
          ApiClient(servidor: servidor, chave: chave, token: _fonteToken),
        );
    final arm = _armazenamento;
    if (arm == null || base is CachePjeRepository) return base;
    // cada pessoa tem a sua cópia offline (vários logins no mesmo aparelho)
    final conta = _conta;
    return CachePjeRepository(
      base,
      arm,
      espaco: conta == null ? servidor : '$servidor#${conta.id}',
    );
  }

  // ---------------------------------------------------------------- login

  ConfigLogin? _cfgLogin;
  Tokens? _tokens;
  Conta? _conta;
  ContaRepository? _contaRepo;

  /// Servidor com login (Google ou e-mail): mostra a tela de entrada.
  bool get loginDisponivel => _cfgLogin != null;

  /// Pessoa logada (null no acesso só com chave ou no modo demonstração).
  Conta? get conta => _conta;
  bool get logado => _conta != null;
  ContaRepository get contaRepo => _contaRepo!;

  Future<String?>? _renovando;

  /// Entrega o token para o [ApiClient], renovando quando vence.
  Future<String?> _fonteToken({bool renovar = false}) async {
    final t = _tokens;
    final cfg = _cfgLogin;
    if (t == null || cfg == null) return null;
    if (!renovar && !t.vencido) return t.idToken;
    return _renovando ??= () async {
      try {
        final novo = await _login.renovar(cfg, t);
        _tokens = novo;
        await _config.salvarLogin(cfg, novo);
        return novo.idToken;
      } on ApiException catch (e) {
        if (e.sessaoExpirada) {
          scheduleMicrotask(() => _sessaoTerminou(e));
        }
        rethrow;
      } finally {
        _renovando = null;
      }
    }();
  }

  Future<void> _sessaoTerminou(ApiException e) async {
    _tokens = null;
    _conta = null;
    await _config.salvarLogin(_cfgLogin, null);
    _erro = e;
    _ir(EtapaSessao.entrar);
  }

  /// "Entrar com Google" / "Entrar com e-mail". Lança [LoginCancelado] ou
  /// [ApiException].
  Future<void> entrar(ProvedorLogin provedor) async {
    final cfg = _cfgLogin;
    if (cfg == null) {
      throw const ApiException(
        CodigosErro.erroServidor,
        'Este servidor ainda não tem login. Use a chave de acesso.',
      );
    }
    final t = await _login.entrar(cfg, provedor);
    await _abrirComTokens(t);
  }

  /// Abre a conta destes tokens (login novo ou troca de conta).
  Future<void> _abrirComTokens(Tokens t, {int? perfilId}) async {
    _tokens = t;
    _conta = null;
    _contaRepo = null;
    _perfil = null;
    _perfis = const [];
    _pastas = const [];
    _naoLidasNotificacoes = 0;
    await _config.salvarLogin(_cfgLogin, t);
    await _config.salvarPerfil(perfilId);
    _erro = null;
    _ir(EtapaSessao.iniciando);
    try {
      await _abrirConta();
      // a conta aberta não fica na lista das outras
      final id = _conta?.id;
      final outras = _config.outrasContas;
      if (outras.any((m) => _idDaGuardada(m) == id)) {
        await _config.salvarOutrasContas([
          for (final m in outras)
            if (_idDaGuardada(m) != id) m,
        ]);
      }
      await _carregarPerfis();
    } on ApiException catch (e) {
      _erro = e;
      _ir(e.sessaoExpirada ? EtapaSessao.entrar : EtapaSessao.erroConexao);
    }
  }

  // ------------------------------------------- várias contas no aparelho

  static String? _idDaGuardada(Map<String, dynamic> m) =>
      (m['conta'] as Map?)?['id'] as String?;

  /// Outras contas que entraram neste aparelho (troca rápida, cada pessoa
  /// com o seu e-mail).
  List<Conta> get outrasContas => [
    for (final m in _config.outrasContas)
      if (m['conta'] case final Map<String, dynamic> c) Conta.fromJson(c),
  ];

  /// Guarda a conta aberta na lista das outras (antes de trocar).
  Future<void> _guardarContaAtual() async {
    final conta = _conta;
    final t = _tokens;
    if (conta == null || t == null) return;
    await _config.salvarOutrasContas([
      for (final m in _config.outrasContas)
        if (_idDaGuardada(m) != conta.id) m,
      {'tokens': t.toJson(), 'conta': conta.toJson(), 'perfil_id': _perfil?.id},
    ]);
  }

  /// "Entrar com outra conta": a atual continua guardada para trocar depois.
  /// Lança [LoginCancelado] (nada muda) ou [ApiException].
  Future<void> entrarComOutraConta(ProvedorLogin provedor) async {
    final cfg = _cfgLogin;
    if (cfg == null) {
      throw const ApiException(
        CodigosErro.erroServidor,
        'Este servidor ainda não tem login.',
      );
    }
    final t = await _login.entrar(cfg, provedor, outraConta: true);
    await _guardarContaAtual();
    await _abrirComTokens(t);
  }

  /// Troca para outra conta já guardada neste aparelho.
  Future<void> trocarConta(String contaId) async {
    final guardada = _config.outrasContas
        .where((m) => _idDaGuardada(m) == contaId)
        .firstOrNull;
    final t = Tokens.fromJson(guardada?['tokens']);
    if (guardada == null || t == null) return;
    await _guardarContaAtual();
    await _abrirComTokens(
      t,
      perfilId: (guardada['perfil_id'] as num?)?.toInt(),
    );
  }

  /// Lê a conta, importa os perfis antigos (se o aparelho tinha a chave) e
  /// monta o repositório desta pessoa.
  Future<void> _abrirConta() async {
    final s = servidor;
    final chave = _config.chave;
    final repoConta = _criarConta(s, chave, _fonteToken);
    Conta conta;
    try {
      conta = await repoConta.obter();
    } on ApiException catch (e) {
      final guardada = _config.contaGuardada;
      if (!e.faltaDeConexao || guardada == null) rethrow;
      // sem internet: abre com a cópia guardada no aparelho
      _conta = Conta.fromJson(guardada);
      _contaRepo = _criarConta(s, '', _fonteToken);
      _modoDemo = false;
      _usar(_montar(s, ''));
      return;
    }
    if (chave.isNotEmpty && conta.dono) {
      try {
        await repoConta.importarPerfisAntigos();
      } on ApiException catch (e) {
        if (e.faltaDeConexao) rethrow;
        // chave antiga errada: segue sem importar
      }
      await _config.apagarChave();
      conta = await repoConta.obter();
    }
    _conta = conta;
    _naoLidasNotificacoes = conta.notificacoesNaoLidas;
    await _config.salvarConta(conta.toJson());
    _contaRepo = _criarConta(s, '', _fonteToken);
    _modoDemo = false;
    _usar(_montar(s, ''));
  }

  /// Relê a conta (depois de convidar, entrar num escritório etc.).
  Future<void> recarregarConta() async {
    final r = _contaRepo;
    if (r == null) return;
    _conta = await r.obter();
    _naoLidasNotificacoes = _conta!.notificacoesNaoLidas;
    await _config.salvarConta(_conta!.toJson());
    notifyListeners();
  }

  /// Troca a conta exibida (resposta de uma rota de `/api/conta`).
  void definirConta(Conta c) {
    _conta = c;
    unawaited(_config.salvarConta(c.toJson()));
    notifyListeners();
  }

  /// Entrou num escritório: os perfis mudam.
  Future<void> contaMudouDeEscritorio(Conta c) async {
    _conta = c;
    // o advogado aberto continua o mesmo (os advogados são da conta)
    await _config.salvarPerfil(_perfil?.id);
    _usar(_montar(servidor, ''));
    await _carregarPerfis();
  }

  /// Abre outro dos escritórios da pessoa (perfis e colegas de lá).
  Future<void> abrirEscritorio(int id) async {
    final r = _contaRepo;
    if (r == null || _conta?.escritorio.id == id) return;
    await contaMudouDeEscritorio(await r.abrirEscritorio(id));
  }

  /// Cria um escritório (a conta individual vira ele) e abre.
  Future<void> criarEscritorio(String nome) async {
    final r = _contaRepo;
    if (r == null) return;
    final antes = _conta?.escritorio.id;
    final c = await r.criarEscritorio(nome);
    if (c.escritorio.id == antes) {
      definirConta(c);
    } else {
      await contaMudouDeEscritorio(c);
    }
  }

  /// Sai da conta neste aparelho e volta para a tela de entrada.
  Future<void> sair() async {
    final cfg = _cfgLogin;
    final t = _tokens;
    _tokens = null;
    _conta = null;
    _contaRepo = null;
    _naoLidasNotificacoes = 0;
    _perfil = null;
    _perfis = const [];
    _pastas = const [];
    await _config.salvarLogin(cfg, null);
    await _config.salvarConta(null);
    await _config.salvarPerfil(null);
    _erro = null;
    if (cfg != null && t != null) unawaited(_login.sair(cfg, t));
    // Outras pessoas deste aparelho: a tela de entrada pergunta "Quem está
    // usando?" (não abre a conta de ninguém sozinha).
    _ir(EtapaSessao.entrar);
  }

  /// "Usar chave de acesso": abre a configuração antiga (servidor + chave).
  void usarChaveDeAcesso() => _ir(EtapaSessao.configuracao);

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

  /// Advogados que esta conta monitora (a lista do seletor "Vendo" e de
  /// Configurações > Advogados). Sem login, todos. Com login, os da conta
  /// (`meu`); os dos colegas aparecem só na aba Buscar, com filtro.
  List<Perfil> get perfisMonitorados => logado
      ? [
          for (final p in _perfis)
            if (eMeu(p)) p,
        ]
      : _perfis;

  /// O advogado é desta conta. Servidor antigo (sem `meu`): os que não são
  /// de outra pessoa do escritório.
  bool eMeu(Perfil p) {
    if (!logado) return true;
    final m = p.meu;
    if (m != null) return m;
    final conta = _conta!;
    if (p.usuarioId != null) return 'u_${p.usuarioId}' == conta.id;
    return !conta.escritorio.membros.any(
      (x) => x.id != conta.id && x.perfilId == p.id,
    );
  }

  /// Já monitora este advogado (mesma OAB com a mesma UF, ou mesmo nome)?
  /// Devolve o que já existe. [ignorar] = o perfil que está sendo editado.
  Perfil? advogadoRepetido(PerfilEntrada e, {int? ignorar}) {
    final nome = normalizar(e.nome).trim().replaceAll(RegExp(r'\s+'), ' ');
    for (final p in perfisMonitorados) {
      if (p.id == ignorar) continue;
      final mesmaOab =
          e.oabNumero.isNotEmpty &&
          p.oabNumero == e.oabNumero &&
          p.oabUf.toUpperCase() == e.oabUf.toUpperCase();
      final mesmoNome =
          normalizar(p.nome).trim().replaceAll(RegExp(r'\s+'), ' ') == nome;
      if (mesmaOab || mesmoNome) return p;
    }
    return null;
  }

  /// Escritório com mais de um advogado: a aba Buscar pesquisa nas
  /// publicações de todos e filtra por advogado.
  bool get temColegas => logado && _perfis.any((p) => !eMeuAdvogado(p));

  /// O perfil aberto ou um cadastro repetido dele (mesma OAB ou mesmo nome):
  /// aparece como "você", nunca de novo pelo nome.
  bool eMeuAdvogado(Perfil p) {
    final eu = _perfil;
    if (eu == null) return false;
    if (p.id == eu.id) return true;
    if (p.oab.isNotEmpty && p.oab == eu.oab) return true;
    final nome = normalizar(p.nome).trim();
    return nome.isNotEmpty && nome == normalizar(eu.nome).trim();
  }

  /// Colegas do escritório (sem o perfil aberto e sem cadastros repetidos
  /// dele), um por advogado.
  List<Perfil> get colegasDoEscritorio {
    final vistos = <String>{};
    return [
      for (final p in _perfis)
        if (!eMeuAdvogado(p) &&
            vistos.add(p.oab.isNotEmpty ? p.oab : normalizar(p.nome)))
          p,
    ];
  }

  /// Nome do advogado (perfil) do escritório; "" se não achar.
  String nomeDoPerfil(int id) {
    for (final p in _perfis) {
      if (p.id == id) return p.nome;
    }
    return '';
  }

  /// Quem do escritório tem a publicação, para o selo do cartão: "Você e +2",
  /// "Ana Reis" ou "Ana Reis e +1". Vazio quando é só sua (ou sem colegas).
  /// [nomes] vai na dica ao passar o mouse, um por linha.
  ({String rotulo, List<String> nomes}) advogadosDaPublicacao(Publicacao p) {
    const nada = (rotulo: '', nomes: <String>[]);
    if (!temColegas || p.perfisEscritorio.isEmpty) return nada;
    final meus = {
      for (final x in _perfis)
        if (eMeuAdvogado(x)) x.id,
    };
    if (p.perfisEscritorio.every(meus.contains)) return nada;
    final souEu = p.perfisEscritorio.any(meus.contains);
    final outros = <String>{
      for (final id in p.perfisEscritorio)
        if (!meus.contains(id) && nomeDoPerfil(id).isNotEmpty) nomeDoPerfil(id),
    }.toList();
    if (outros.isEmpty) return nada;
    final nomes = [if (souEu) 'Você', ...outros];
    final rotulo = souEu
        ? 'Você e +${outros.length}'
        : outros.length == 1
        ? outros.first
        : '${outros.first} e +${outros.length - 1}';
    return (rotulo: rotulo, nomes: nomes);
  }

  String rotuloAdvogados(Publicacao p) => advogadosDaPublicacao(p).rotulo;

  /// Perfis do escritório que ainda não são de ninguém (criados antes do
  /// login): a pessoa pode dizer "este sou eu".
  List<Perfil> get perfisSemDono {
    final conta = _conta;
    // v1.5: todo advogado tem dono (o servidor manda `meu`)
    if (conta == null || _perfis.any((p) => p.meu != null)) return const [];
    final usados = {
      for (final m in conta.escritorio.membros)
        if (m.perfilId != null && m.id != conta.id) m.perfilId,
    };
    return [
      for (final p in _perfis)
        if (!usados.contains(p.id)) p,
    ];
  }

  /// "Este perfil é meu": vira a OAB da pessoa e o app passa a abrir nele.
  Future<void> assumirPerfil(Perfil p) async {
    final c = await contaRepo.atualizar(perfilId: p.id, mudarPerfil: true);
    definirConta(c);
    await escolherPerfil(p);
  }

  // ------------------------------------------------------- notificações

  int _naoLidasNotificacoes = 0;

  /// Menções com @ ainda não vistas (selo da aba Notificações).
  /// Busca o documento original de uma publicação pelo perfil atual (para
  /// os PDFs); null sem perfil.
  Future<Uint8List> Function(Publicacao)? get baixarOriginal {
    final id = perfilOuNulo?.id;
    if (id == null) return null;
    return (p) => repo.baixarOriginal(id, p.id);
  }

  /// Switch "Documento original" do detalhe: lembra a escolha ao abrir a
  /// próxima publicação (enquanto o app estiver aberto).
  bool verOriginal = false;

  int get notificacoesNaoLidas => _naoLidasNotificacoes;

  /// Muda quando chegam notificações novas (a aba recarrega).
  int _versaoNotificacoes = 0;
  int get versaoNotificacoes => _versaoNotificacoes;

  /// Relê quantas notificações faltam ver (o app chama ao trocar de aba e ao
  /// voltar para a frente). Falhas são ignoradas.
  Future<void> atualizarNotificacoes() async {
    final r = _contaRepo;
    if (r == null || offline) return;
    try {
      final pag = await r.listarNotificacoes();
      definirNotificacoesNaoLidas(pag.naoLidas);
    } on ApiException {
      // só informativo
    }
  }

  void definirNotificacoesNaoLidas(int n) {
    if (n == _naoLidasNotificacoes) return;
    if (n > _naoLidasNotificacoes) _versaoNotificacoes++;
    _naoLidasNotificacoes = n;
    notifyListeners();
  }

  /// "Gerenciar advogados" (seletor no topo das abas): abre Configurações
  /// na aba Advogados.
  int _pedidoConfiguracoes = 0;
  int get pedidoConfiguracoes => _pedidoConfiguracoes;

  void pedirConfiguracoes() {
    _pedidoConfiguracoes++;
    notifyListeners();
  }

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

  /// Advogado novo: o mesmo estagiário da conta, numa cor que nenhum outro
  /// advogado dela usa (a cor mostra que trocou de advogado).
  Estagiario estagiarioParaNovoAdvogado() {
    final base = _perfil?.estagiario ?? Estagiario.padrao;
    final usadas = {
      for (final p in perfisMonitorados) p.estagiario.corPrincipal,
    };
    final livre = CorEstagiario.todas.where((c) => !usadas.contains(c));
    return base.copyWith(
      corPrincipal: livre.isEmpty ? base.corPrincipal : livre.first,
    );
  }

  /// Estagiário do perfil atual (define cor e voz do app).
  Estagiario get estagiario => _perfil?.estagiario ?? Estagiario.padrao;

  /// Fundo da abertura animada: o do tema do último estagiário aberto neste
  /// aparelho (guardado, porque o perfil só chega do servidor depois).
  Color fundoAbertura({required bool escuro}) {
    final salvo = escuro
        ? _config.fundoAberturaEscuro
        : _config.fundoAberturaClaro;
    final cor = corDeHex(salvo);
    if (cor != null) return cor;
    final t = escuro ? temaEscuro() : temaClaro();
    return t.scaffoldBackgroundColor;
  }

  String? _corAberturaSalva;

  void _lembrarFundoAbertura() {
    final p = _perfil;
    if (p == null || p.estagiario.corPrincipal.id == _corAberturaSalva) return;
    _corAberturaSalva = p.estagiario.corPrincipal.id;
    unawaited(
      _config.salvarFundosAbertura(
        hexDeCor(temaClaro(p.estagiario).scaffoldBackgroundColor),
        hexDeCor(temaEscuro(p.estagiario).scaffoldBackgroundColor),
      ),
    );
  }

  /// Salva o estagiário (desenho e cor) do perfil atual no servidor.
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
    _lembrarFundoAbertura();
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
    _cfgLogin = _config.login;
    _tokens = _config.tokens;
    try {
      if (_config.modoDemo) {
        _modoDemo = true;
        _usar(_criarDemo());
      } else if (_config.servidor == null) {
        // 1º uso: se o servidor padrão tem login, já mostra a entrada
        if (await _procurarLogin(Constantes.servidorSugerido())) return;
        _ir(EtapaSessao.configuracao);
        return;
      } else if (_tokens != null && _cfgLogin != null) {
        await _abrirConta();
      } else {
        // acesso por chave: pergunta do login junto com os perfis (sem atrasar)
        _modoDemo = false;
        _usar(_montar(_config.servidor!, _config.chave));
        final sondagem = _sondarLogin(_config.servidor!);
        final pedido = repo.listarPerfis()
          ..ignore(); // o erro, se houver, é lido logo abaixo
        if (await _mostrarEntradaSeTiverLogin(await sondagem)) return;
        await _carregarPerfis(pedido);
        return;
      }
      await _carregarPerfis();
    } on ApiException catch (e) {
      _erro = e;
      _ir(
        e.sessaoExpirada
            ? EtapaSessao.entrar
            : e.chaveInvalida
            ? EtapaSessao.configuracao
            : EtapaSessao.erroConexao,
      );
    }
  }

  /// Pergunta ao servidor se ele tem login (null = não tem ou sem internet).
  Future<ConfigLogin?> _sondarLogin(String s) async {
    try {
      return (await (_criarRepositorio?.call(s, '') ??
                  HttpPjeRepository(ApiClient(servidor: s, chave: '')))
              .saude())
          .login;
    } on ApiException {
      return null; // sem internet: segue com o que tem (modo offline)
    }
  }

  Future<bool> _procurarLogin(String s) async {
    final cfg = await _sondarLogin(s);
    if (cfg != null) await _config.salvarServidor(s);
    return _mostrarEntradaSeTiverLogin(cfg);
  }

  /// Servidor com login: vai para a entrada (a chave antiga, se houver, fica
  /// guardada para importar os perfis depois do login).
  Future<bool> _mostrarEntradaSeTiverLogin(ConfigLogin? cfg) async {
    if (cfg == null) return false;
    _cfgLogin = cfg;
    final seguro = cfg.servidor;
    if (seguro != null && seguro.startsWith('https://') && seguro != servidor) {
      await _config.salvarServidor(ApiClient.normalizarServidor(seguro));
    }
    await _config.salvarLogin(cfg, null);
    _ir(EtapaSessao.entrar);
    return true;
  }

  Future<void> _carregarPerfis([Future<List<Perfil>>? pedido]) async {
    final lista = await (pedido ?? repo.listarPerfis());
    _perfis = lista;
    final conta = _conta;
    final novoModelo = lista.any((p) => p.meu != null);
    // Com login, abre sempre num advogado desta conta. Sem nenhum: "Monitorar
    // advogado". (Servidor antigo: sem a OAB da pessoa, cadastra ou diz
    // qual perfil do escritório é o seu.)
    final semAdvogado = conta == null
        ? lista.isEmpty
        : novoModelo
        ? perfisMonitorados.isEmpty
        : !lista.any((p) => p.id == conta.perfilId);
    if (semAdvogado) {
      _perfil = null;
      _ir(EtapaSessao.novoPerfil);
      return;
    }
    // abre no último advogado escolhido (se ainda puder); senão, com login,
    // na OAB da pessoa
    final salvo = _config.perfilId;
    final padrao = conta?.perfilId;
    final meus = perfisMonitorados;
    _perfil =
        meus.where((p) => p.id == salvo).firstOrNull ??
        meus.where((p) => p.id == padrao).firstOrNull ??
        meus.firstOrNull ??
        lista.first;
    _versaoDados++;
    _ir(EtapaSessao.pronto);
    _preCarregar();
    unawaited(carregarPastas());
    unawaited(lerDiarioSozinho());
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

  /// Foto do advogado (enviada ou a da conta Google); nula tira.
  Future<void> mudarFotoDoPerfil(Perfil alvo, String? foto) async {
    final p = await repo.mudarFotoDoPerfil(alvo.id, foto);
    _perfis = [for (final x in _perfis) x.id == p.id ? p : x];
    if (_perfil?.id == p.id) _perfil = p;
    notifyListeners();
    // a lista de advogados do escritório mostra a foto também
    if (logado) unawaited(recarregarConta().catchError((_) {}));
  }

  /// "Advogado: Todos": Novidades e Publicações mostram os de todos os
  /// advogados da conta, cada item com o nome do advogado.
  bool _todosOsAdvogados = false;
  bool get todosOsAdvogados =>
      _todosOsAdvogados && perfisMonitorados.length > 1;

  void verTodosOsAdvogados(bool sim) {
    if (sim == _todosOsAdvogados) return;
    _todosOsAdvogados = sim;
    _versaoDados++;
    notifyListeners();
  }

  /// Nome do advogado de um item da lista "Todos os advogados".
  String? advogadoDoItem(Publicacao p) {
    if (p.perfilId == null || perfisMonitorados.length < 2) return null;
    for (final x in _perfis) {
      if (x.id == p.perfilId) return x.nome;
    }
    return null;
  }

  Future<void> escolherPerfil(Perfil p) async {
    _todosOsAdvogados = false;
    _perfil = p;
    await _config.salvarPerfil(p.id);
    _versaoDados++;
    _pastas = const [];
    _ir(EtapaSessao.pronto);
    _preCarregar();
    unawaited(carregarPastas());
    unawaited(lerDiarioSozinho());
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
    final igual = advogadoRepetido(entrada);
    if (igual != null) {
      throw ApiException(
        'perfil_repetido',
        'Você já monitora ${igual.nome}${igual.oab.isEmpty ? '' : ' (OAB ${igual.oab})'}.',
      );
    }
    final p = await repo.criarPerfil(entrada);
    _perfis = [..._perfis, p];
    // continua no advogado aberto; só abre o novo se for o primeiro
    if (_perfil == null) {
      await escolherPerfil(p);
    } else {
      notifyListeners();
    }
    if (logado) unawaited(recarregarConta().catchError((_) {}));
    return p;
  }

  Future<void> atualizarPerfil(PerfilEntrada entrada) async {
    final igual = advogadoRepetido(entrada, ignorar: perfil.id);
    if (igual != null) {
      throw ApiException(
        'perfil_repetido',
        'Você já monitora ${igual.nome}${igual.oab.isEmpty ? '' : ' (OAB ${igual.oab})'}.',
      );
    }
    final antes = perfil;
    final p = await repo.atualizarPerfil(perfil.id, entrada);
    _perfis = [for (final x in _perfis) x.id == p.id ? p : x];
    _perfil = p;
    notifyListeners();
    // a cor é de cada advogado; o estagiário e o tratamento são da conta
    final mudouAparencia =
        antes.estagiario.icone.id != p.estagiario.icone.id ||
        antes.tratamento != p.tratamento;
    if (logado && mudouAparencia) await _aparenciaParaAConta(p);
  }

  /// Estagiário, cor e doutor/doutora valem para a conta toda: o servidor
  /// copia para todos os advogados dela (os e-mails saem iguais).
  Future<void> _aparenciaParaAConta(Perfil p) async {
    try {
      await contaRepo.atualizar(
        aparencia: {
          'estagiario_icone': p.estagiario.icone.id,
          'tratamento': p.tratamento.name,
        },
      );
    } on ApiException {
      return; // servidor antigo: fica só neste advogado
    }
    _perfis = [
      for (final x in _perfis)
        eMeu(x)
            ? x.copyWith(
                estagiario: x.estagiario.copyWith(icone: p.estagiario.icone),
                tratamento: p.tratamento,
              )
            : x,
    ];
    notifyListeners();
  }

  /// Para de monitorar o advogado aberto e abre outro da conta; se não
  /// sobrar nenhum, vai para "Monitorar advogado".
  Future<void> excluirPerfilAtual() => excluirPerfil(perfil);

  Future<void> excluirPerfil(Perfil alvo) async {
    await repo.excluirPerfil(alvo.id);
    final eraOAberto = _perfil?.id == alvo.id;
    if (eraOAberto) await _config.salvarPerfil(null);
    if (logado) {
      try {
        await recarregarConta();
      } on ApiException {
        // a lista de advogados do escritório só fica desatualizada
      }
    }
    if (eraOAberto) {
      await _carregarPerfis();
    } else {
      _perfis = [
        for (final p in _perfis)
          if (p.id != alvo.id) p,
      ];
      notifyListeners();
    }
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
