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

part 'sessao_avisos.dart';
part 'sessao_contas.dart';
part 'sessao_perfis.dart';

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

  // Estado da sessão (os métodos ficam nos arquivos sessao_*.dart, em extensions)

  ConfigLogin? _cfgLogin;

  Tokens? _tokens;

  Conta? _conta;

  ContaRepository? _contaRepo;

  Future<String?>? _renovando;

  int _naoLidasNotificacoes = 0;

  /// Switch "Documento original" do detalhe: lembra a escolha ao abrir a
  /// próxima publicação (enquanto o app estiver aberto).
  bool verOriginal = false;

  /// Muda quando chegam notificações novas (a aba recarrega).
  int _versaoNotificacoes = 0;

  /// "Gerenciar advogados" (seletor no topo das abas): abre Configurações
  /// na aba Advogados.
  int _pedidoConfiguracoes = 0;

  /// "Procurar no Diário oficial": leva o termo para a aba Geral.
  String? _buscaPendente;

  int _pedidoBusca = 0;

  String? _corAberturaSalva;

  /// "Advogado: Todos": Novidades e Publicações mostram os de todos os
  /// advogados da conta, cada item com o nome do advogado.
  bool _todosOsAdvogados = false;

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
}
