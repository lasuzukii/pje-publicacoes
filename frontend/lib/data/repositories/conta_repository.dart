import '../../core/api_client.dart';
import '../../core/erros.dart';
import '../models/conta.dart';

/// Conta da pessoa logada, escritório e convites (rotas `/api/conta`).
/// Separado de `PjeRepository` porque só existe com login.
abstract interface class ContaRepository {
  Future<Conta> obter();

  /// [aparencia]: estagiário (desenho e cor) e tratamento da conta toda; o
  /// servidor copia para todos os advogados dela.
  Future<Conta> atualizar({
    String? nome,
    int? perfilId,
    bool mudarPerfil,
    Map<String, String>? aparencia,
  });
  Future<Conta> atualizarEscritorio({String? nome, String? tipo});

  /// Cria um escritório com a pessoa como dona e abre ele.
  Future<Conta> criarEscritorio(String nome);

  /// Abre outro dos escritórios da pessoa.
  Future<Conta> abrirEscritorio(int id);

  /// Exclui um escritório que a pessoa criou. Todos saem dele; os advogados
  /// continuam de quem os monitora. Devolve a conta já com outro aberto.
  Future<Conta> excluirEscritorio(int id);
  Future<List<Convite>> listarConvites();
  Future<Convite> convidar(String email);
  Future<void> cancelarConvite(int id);

  /// Entra num escritório pelo código do escritório (qualquer pessoa) ou
  /// por um convite antigo feito para o e-mail dela.
  Future<Conta> aceitarConvite(String codigo);

  /// Troca o código de convite do escritório aberto (só quem administra).
  Future<Conta> novoCodigo();

  /// Põe no escritório aberto advogados que a pessoa monitora.
  Future<Conta> adicionarAdvogados(List<int> perfis);

  /// Tira um advogado do escritório aberto (ele continua monitorado).
  Future<void> tirarAdvogado(int perfilId);

  /// O dono remove alguém, ou a própria pessoa sai do escritório.
  Future<void> removerMembro(String id);

  /// Traz para a conta os perfis criados antes do login (exige a chave antiga).
  Future<int> importarPerfisAntigos();

  /// Menções com @ que a pessoa recebeu, das mais novas para as mais antigas.
  Future<PaginaNotificacoes> listarNotificacoes({int pagina = 1});
  Future<void> marcarNotificacaoLida(int id);
  Future<void> marcarTodasNotificacoesLidas();
}

class HttpContaRepository implements ContaRepository {
  HttpContaRepository(this._api);

  final ApiClient _api;

  Map<String, dynamic> _mapa(dynamic j) => j as Map<String, dynamic>;

  @override
  Future<Conta> obter() async =>
      Conta.fromJson(_mapa(await _api.get('/conta')));

  @override
  Future<Conta> atualizar({
    String? nome,
    int? perfilId,
    bool mudarPerfil = false,
    Map<String, String>? aparencia,
  }) async => Conta.fromJson(
    _mapa(
      await _api.put(
        '/conta',
        corpo: {
          'nome': ?nome,
          if (mudarPerfil) 'perfil_id': perfilId,
          ...?aparencia,
        },
      ),
    ),
  );

  @override
  Future<Conta> atualizarEscritorio({String? nome, String? tipo}) async =>
      Conta.fromJson(
        _mapa(
          await _api.put(
            '/conta/escritorio',
            corpo: {'nome': ?nome, 'tipo': ?tipo},
          ),
        ),
      );

  @override
  Future<Conta> criarEscritorio(String nome) async => Conta.fromJson(
    _mapa(await _api.post('/conta/escritorios', corpo: {'nome': nome})),
  );

  @override
  Future<Conta> abrirEscritorio(int id) async => Conta.fromJson(
    _mapa(await _api.put('/conta/escritorio-aberto', corpo: {'id': id})),
  );

  @override
  Future<Conta> excluirEscritorio(int id) async =>
      Conta.fromJson(_mapa(await _api.delete('/conta/escritorios/$id')));

  @override
  Future<List<Convite>> listarConvites() async => [
    for (final c in (await _api.get('/conta/convites') as List))
      Convite.fromJson(_mapa(c)),
  ];

  @override
  Future<Convite> convidar(String email) async => Convite.fromJson(
    _mapa(await _api.post('/conta/convites', corpo: {'email': email.trim()})),
  );

  @override
  Future<void> cancelarConvite(int id) => _api.delete('/conta/convites/$id');

  @override
  Future<Conta> aceitarConvite(String codigo) async => Conta.fromJson(
    _mapa(
      await _api.post(
        '/conta/convites/aceitar',
        corpo: {'codigo': codigo.trim()},
      ),
    ),
  );

  @override
  Future<Conta> novoCodigo() async =>
      Conta.fromJson(_mapa(await _api.post('/conta/escritorio/codigo')));

  @override
  Future<Conta> adicionarAdvogados(List<int> perfis) async => Conta.fromJson(
    _mapa(
      await _api.post('/conta/escritorio/advogados', corpo: {'perfis': perfis}),
    ),
  );

  @override
  Future<void> tirarAdvogado(int perfilId) =>
      _api.delete('/conta/escritorio/advogados/$perfilId');

  @override
  Future<void> removerMembro(String id) => _api.delete('/conta/membros/$id');

  @override
  Future<int> importarPerfisAntigos() async =>
      ((await _api.post('/conta/importar') as Map)['importados'] as num)
          .toInt();

  @override
  Future<PaginaNotificacoes> listarNotificacoes({int pagina = 1}) async =>
      PaginaNotificacoes.fromJson(
        _mapa(
          await _api.get('/conta/notificacoes', parametros: {'pagina': pagina}),
        ),
      );

  @override
  Future<void> marcarNotificacaoLida(int id) =>
      _api.post('/conta/notificacoes/$id/lida');

  @override
  Future<void> marcarTodasNotificacoesLidas() =>
      _api.post('/conta/notificacoes/lidas');
}

/// Conta simulada (testes). Uma pessoa, dona de uma conta individual.
class FakeContaRepository implements ContaRepository {
  FakeContaRepository({
    this.id = 'u_1',
    this.nome = 'Maria Souza',
    this.email = 'maria@exemplo.com',
    this.perfilId,
    List<Convite>? recebidos,
  }) : recebidos = recebidos ?? [];

  final String id;
  String nome;
  final String email;
  int? perfilId;
  String nomeEscritorio = 'Maria Souza';
  String tipo = 'individual';
  final List<Membro> outros = [];
  final List<Convite> convites = [];
  final List<Convite> recebidos;
  int importados = 0;
  int _proximo = 1;

  /// Escritório aberto e os outros da pessoa (os testes põem aqui).
  int idAberto = 1;
  String papel = 'dono';
  final List<EscritorioDaConta> outrosEscritorios = [];
  int _proximoEscritorio = 100;

  /// Menções recebidas (os testes põem aqui).
  final List<Notificacao> notificacoes = [];

  /// Última escolha de estagiário/tratamento mandada para a conta.
  Map<String, String>? ultimaAparencia;

  /// Advogados do escritório aberto e o código de convite dele.
  final List<AdvogadoDoEscritorio> advogados = [];
  String codigo = 'K7M2QX9P';

  /// Escritórios que aceitam um código (os testes põem aqui): código → nome.
  final Map<String, String> codigosDeEscritorio = {};

  /// Advogados desta conta (os testes põem aqui): id → nome. Só estes podem
  /// ir para o escritório.
  final Map<int, String> meusPerfis = {};

  Membro get _eu => Membro(
    id: id,
    nome: nome,
    email: email,
    perfilId: perfilId,
    papel: papel,
  );

  EscritorioDaConta get _aberto => EscritorioDaConta(
    id: idAberto,
    nome: nomeEscritorio,
    tipo: tipo,
    papel: papel,
    aberto: true,
  );

  void _guardarAberto() {
    if (tipo != 'individual') outrosEscritorios.add(_aberto);
  }

  Conta get _conta => Conta(
    eu: _eu,
    escritorios: [
      _aberto,
      for (final e in outrosEscritorios)
        EscritorioDaConta(id: e.id, nome: e.nome, tipo: e.tipo, papel: e.papel),
    ],
    escritorio: Escritorio(
      id: idAberto,
      nome: nomeEscritorio,
      tipo: tipo,
      membros: [_eu, ...outros],
      advogados: List.of(advogados),
      codigo: tipo == 'escritorio' ? codigo : null,
    ),
    convitesRecebidos: List.of(recebidos),
    notificacoesNaoLidas: notificacoes.where((n) => !n.lida).length,
  );

  @override
  Future<Conta> obter() async => _conta;

  @override
  Future<Conta> atualizar({
    String? nome,
    int? perfilId,
    bool mudarPerfil = false,
    Map<String, String>? aparencia,
  }) async {
    if (aparencia != null) ultimaAparencia = aparencia;
    if (nome != null) this.nome = nome;
    if (mudarPerfil) this.perfilId = perfilId;
    return _conta;
  }

  @override
  Future<Conta> atualizarEscritorio({String? nome, String? tipo}) async {
    if (nome != null) nomeEscritorio = nome;
    if (tipo != null) this.tipo = tipo;
    return _conta;
  }

  @override
  Future<Conta> criarEscritorio(String nome) async {
    // v1.5: sempre um escritório novo e vazio; os advogados continuam da
    // pessoa
    _guardarAberto();
    idAberto = _proximoEscritorio++;
    outros.clear();
    advogados.clear();
    nomeEscritorio = nome;
    tipo = 'escritorio';
    papel = 'dono';
    return _conta;
  }

  @override
  Future<Conta> abrirEscritorio(int id) async {
    final i = outrosEscritorios.indexWhere((e) => e.id == id);
    if (i < 0) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        'Escritório não encontrado.',
      );
    }
    final alvo = outrosEscritorios.removeAt(i);
    _guardarAberto();
    idAberto = alvo.id;
    nomeEscritorio = alvo.nome;
    tipo = alvo.tipo;
    papel = alvo.papel;
    outros.clear();
    advogados.clear();
    return _conta;
  }

  @override
  Future<Conta> excluirEscritorio(int id) async {
    if (id != idAberto) {
      outrosEscritorios.removeWhere((e) => e.id == id);
      return _conta;
    }
    outros.clear();
    advogados.clear();
    convites.clear();
    if (outrosEscritorios.isNotEmpty) {
      final alvo = outrosEscritorios.removeAt(0);
      idAberto = alvo.id;
      nomeEscritorio = alvo.nome;
      tipo = alvo.tipo;
      papel = alvo.papel;
    } else {
      idAberto = _proximoEscritorio++;
      nomeEscritorio = nome;
      tipo = 'individual';
      papel = 'dono';
    }
    return _conta;
  }

  @override
  Future<List<Convite>> listarConvites() async => List.of(convites);

  @override
  Future<Convite> convidar(String email) async {
    if (!email.contains('@')) {
      throw const ApiException(
        CodigosErro.parametrosInvalidos,
        'E-mail inválido.',
      );
    }
    tipo = 'escritorio';
    final c = Convite(id: _proximo++, email: email, codigo: 'ABCD2345');
    convites.add(c);
    return c;
  }

  @override
  Future<void> cancelarConvite(int id) async =>
      convites.removeWhere((c) => c.id == id);

  @override
  Future<Conta> aceitarConvite(String codigo) async {
    final limpo = codigo.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    final c = recebidos.where((c) => c.codigo == limpo);
    final doEscritorio = codigosDeEscritorio[limpo];
    if (c.isEmpty && doEscritorio == null) {
      throw const ApiException(
        'convite_invalido',
        'Não achei um escritório com este código. Confira e tente de novo.',
      );
    }
    _guardarAberto();
    idAberto = _proximoEscritorio++;
    outros.clear();
    advogados.clear();
    nomeEscritorio = doEscritorio ?? c.first.escritorio;
    tipo = 'escritorio';
    papel = 'membro';
    recebidos.clear();
    return _conta;
  }

  @override
  Future<Conta> novoCodigo() async {
    codigo = codigo == 'K7M2QX9P' ? 'R4T8WZ2N' : 'K7M2QX9P';
    return _conta;
  }

  @override
  Future<Conta> adicionarAdvogados(List<int> perfis) async {
    for (final id in perfis) {
      final nome = meusPerfis[id];
      if (nome == null) {
        throw const ApiException(
          CodigosErro.naoEncontrado,
          'Perfil não encontrado.',
        );
      }
      if (advogados.any((a) => a.perfilId == id)) continue;
      advogados.add(
        AdvogadoDoEscritorio(
          perfilId: id,
          nome: nome,
          monitoradoPorId: this.id,
          monitoradoPorNome: this.nome,
        ),
      );
    }
    tipo = 'escritorio';
    return _conta;
  }

  @override
  Future<void> tirarAdvogado(int perfilId) async =>
      advogados.removeWhere((a) => a.perfilId == perfilId);

  @override
  Future<void> removerMembro(String id) async =>
      outros.removeWhere((m) => m.id == id);

  @override
  Future<int> importarPerfisAntigos() async => importados;

  @override
  Future<PaginaNotificacoes> listarNotificacoes({int pagina = 1}) async =>
      PaginaNotificacoes(
        itens: pagina == 1 ? List.of(notificacoes) : const [],
        naoLidas: notificacoes.where((n) => !n.lida).length,
      );

  @override
  Future<void> marcarNotificacaoLida(int id) async {
    for (var i = 0; i < notificacoes.length; i++) {
      if (notificacoes[i].id == id) {
        notificacoes[i] = notificacoes[i].copyWith(lida: true);
      }
    }
  }

  @override
  Future<void> marcarTodasNotificacoesLidas() async {
    for (var i = 0; i < notificacoes.length; i++) {
      notificacoes[i] = notificacoes[i].copyWith(lida: true);
    }
  }
}
