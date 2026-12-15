import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/app.dart';
import 'package:pje_publicacoes/core/api_client.dart';
import 'package:pje_publicacoes/core/config_store.dart';
import 'package:pje_publicacoes/core/login.dart';
import 'package:pje_publicacoes/data/models/conta.dart';
import 'package:pje_publicacoes/data/models/respostas.dart';
import 'package:pje_publicacoes/data/repositories/conta_repository.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/exportar/exportador_pdf.dart';
import 'package:pje_publicacoes/features/sessao/sessao_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const _cfg = ConfigLogin(
  dominio: 'dig.auth.sa-east-1.amazoncognito.com',
  clienteId: 'cliente',
);

/// Servidor de demonstração que diz ter login.
class _RepoComLogin extends FakePjeRepository {
  _RepoComLogin({super.comPerfil, this.cfg = _cfg});
  final ConfigLogin cfg;

  @override
  Future<Saude> saude({bool verificarPje = false}) async => Saude(login: cfg);
}

class _LoginFalso implements ServicoLogin {
  int entradas = 0;
  int saidas = 0;
  ProvedorLogin? ultimo;

  @override
  Future<Tokens> entrar(
    ConfigLogin cfg,
    ProvedorLogin provedor, {
    bool outraConta = false,
  }) async {
    entradas++;
    ultimo = provedor;
    return Tokens(
      idToken: 'id-$entradas',
      refreshToken: 'refresh',
      expiraEm: DateTime.now().add(const Duration(hours: 1)),
    );
  }

  @override
  Future<Tokens> renovar(ConfigLogin cfg, Tokens tokens) async => Tokens(
    idToken: 'renovado',
    refreshToken: tokens.refreshToken,
    expiraEm: DateTime.now().add(const Duration(hours: 1)),
  );

  @override
  Future<void> sair(ConfigLogin cfg, Tokens tokens) async => saidas++;
}

Future<(SessaoController, SharedPreferences)> _montar(
  WidgetTester tester, {
  required FakePjeRepository repo,
  required _LoginFalso login,
  required FakeContaRepository conta,
  Map<String, Object> prefs = const {},
}) async {
  definirTamanho(tester, celular);
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final sessao = SessaoController(
    config: ConfigStore(p),
    criarRepositorio: (_, _) => repo,
    criarDemo: FakePjeRepository.new,
    login: login,
    criarConta: (_, _, _) => conta,
  );
  await tester.pumpWidget(
    PjeApp(sessao: sessao, exportador: ExportadorPdf(podeCompartilhar: true)),
  );
  await sessao.iniciar();
  await tester.pumpAndSettle();
  return (sessao, p);
}

void main() {
  setUpAll(prepararFormatos);

  testWidgets(
    'servidor com login: 1º acesso entra com Google e cria o perfil',
    (tester) async {
      final login = _LoginFalso();
      final conta = FakeContaRepository(
        recebidos: [
          const Convite(
            id: 9,
            email: 'maria@exemplo.com',
            codigo: 'XY23ZW45',
            escritorio: 'Souza & Lima',
          ),
        ],
      );
      final (sessao, prefs) = await _montar(
        tester,
        repo: _RepoComLogin(comPerfil: false),
        login: login,
        conta: conta,
      );
      expect(sessao.etapa, EtapaSessao.entrar);
      expect(find.byKey(const Key('entrar-google')), findsOneWidget);
      expect(find.byKey(const Key('entrar-email')), findsOneWidget);

      await tester.tap(find.byKey(const Key('entrar-google')));
      await tester.pumpAndSettle();
      expect(login.ultimo, ProvedorLogin.google);
      expect(sessao.logado, isTrue);
      expect(sessao.etapa, EtapaSessao.novoPerfil);
      expect(prefs.getString('login_tokens'), contains('id-1'));
      // o convite recebido aparece logo no 1º acesso
      expect(find.text('Convite do escritório Souza & Lima'), findsOneWidget);
      expect(find.text('Sair'), findsOneWidget);
    },
  );

  testWidgets('quem usava a chave entra e os perfis antigos vêm junto', (
    tester,
  ) async {
    final login = _LoginFalso();
    final conta = FakeContaRepository(perfilId: 1)..importados = 1;
    final (sessao, prefs) = await _montar(
      tester,
      repo: _RepoComLogin(),
      login: login,
      conta: conta,
      prefs: {'servidor': 'http://servidor-teste', 'chave': 'chave-velha'},
    );
    expect(sessao.etapa, EtapaSessao.entrar);
    await tester.tap(find.byKey(const Key('entrar-email')));
    await tester.pumpAndSettle();
    expect(sessao.etapa, EtapaSessao.pronto);
    expect(sessao.perfil.id, 1);
    expect(prefs.getString('chave'), isNull);

    // Perfil: conta e "Sair da conta" antes da configuração do servidor
    await irPara(tester, 'Configurações');
    await abrirAbaDoPerfil(tester, 'perfil-aba-conta');
    await tester.scrollUntilVisible(
      find.byKey(const Key('perfil-sair')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('perfil-lista-conta')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const Key('perfil-conta')), findsOneWidget);
    await tester.tap(find.byKey(const Key('perfil-sair')));
    await tester.pumpAndSettle();
    expect(sessao.etapa, EtapaSessao.entrar);
    expect(sessao.logado, isFalse);
    expect(prefs.getString('login_tokens'), isNull);
    expect(login.saidas, 1);
  });

  testWidgets('com login, o app troca o http://IP pelo endereço HTTPS', (
    tester,
  ) async {
    final (sessao, prefs) = await _montar(
      tester,
      repo: _RepoComLogin(
        cfg: const ConfigLogin(
          dominio: 'd.amazoncognito.com',
          clienteId: 'c',
          servidor: 'https://52-67-160-198.sslip.io',
        ),
      ),
      login: _LoginFalso(),
      conta: FakeContaRepository(perfilId: 1),
      prefs: {'servidor': 'http://52.67.160.198', 'chave': 'k'},
    );
    expect(sessao.etapa, EtapaSessao.entrar);
    expect(prefs.getString('servidor'), 'https://52-67-160-198.sslip.io');
  });

  testWidgets('sessão guardada abre direto, sem pedir login', (tester) async {
    final login = _LoginFalso();
    final tokens = Tokens(
      idToken: 'x',
      refreshToken: 'r',
      expiraEm: DateTime.now().add(const Duration(hours: 1)),
    );
    final cfg = ConfigStore(
      await (() async {
        SharedPreferences.setMockInitialValues({});
        return SharedPreferences.getInstance();
      })(),
    );
    await cfg.salvarServidor('http://servidor-teste');
    await cfg.salvarLogin(_cfg, tokens);
    final prefs = await SharedPreferences.getInstance();
    final valores = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
    final (sessao, _) = await _montar(
      tester,
      repo: _RepoComLogin(),
      login: login,
      conta: FakeContaRepository(perfilId: 1),
      prefs: valores,
    );
    expect(sessao.etapa, EtapaSessao.pronto);
    expect(login.entradas, 0);
    expect(sessao.conta?.nome, 'Maria Souza');
  });

  test('ApiClient manda o token e renova uma vez depois de 401', () async {
    final vistos = <String?>[];
    final api = ApiClient(
      servidor: 'http://s',
      chave: '',
      token: ({bool renovar = false}) async => renovar ? 'novo' : 'velho',
      cliente: MockClient((req) async {
        vistos.add(req.headers['Authorization']);
        expect(req.headers.containsKey('X-API-Key'), isFalse);
        return req.headers['Authorization'] == 'Bearer novo'
            ? http.Response('[]', 200)
            : http.Response(
                '{"detail":{"codigo":"sessao_expirada","mensagem":"Sua sessão expirou. Entre de novo."}}',
                401,
              );
      }),
    );
    expect(await api.get('/perfis'), isEmpty);
    expect(vistos, ['Bearer velho', 'Bearer novo']);
  });

  test('401 de sessão vencida vira sessaoExpirada', () {
    final e = ApiClient.erroDaResposta(401, {
      'detail': {
        'codigo': 'sessao_expirada',
        'mensagem': 'Sua sessão expirou.',
      },
    });
    expect(e.sessaoExpirada, isTrue);
    expect(ApiClient.erroDaResposta(401, null).chaveInvalida, isTrue);
  });

  test('Conta lê o JSON do contrato', () {
    final c = Conta.fromJson({
      'id': 'u_3',
      'nome': 'João',
      'email': 'j@x.com',
      'foto_url': null,
      'papel': 'membro',
      'perfil_id': 7,
      'escritorio': {
        'id': 2,
        'nome': 'Souza & Lima',
        'tipo': 'escritorio',
        'membros': [
          {
            'id': 'u_1',
            'nome': 'Maria',
            'email': 'm@x.com',
            'papel': 'dono',
            'perfil_id': 1,
          },
        ],
      },
      'convites_recebidos': <Object>[],
    });
    expect(c.dono, isFalse);
    expect(c.perfilId, 7);
    expect(c.escritorio.individual, isFalse);
    expect(c.escritorio.membros.single.dono, isTrue);
    expect(Conta.fromJson(c.toJson()).escritorio.nome, 'Souza & Lima');
  });
}
