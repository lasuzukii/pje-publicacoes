import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/app.dart';
import 'package:pje_publicacoes/core/config_store.dart';
import 'package:pje_publicacoes/core/login.dart';
import 'package:pje_publicacoes/data/models/conta.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/data/models/respostas.dart';
import 'package:pje_publicacoes/data/repositories/conta_repository.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/exportar/exportador_pdf.dart';
import 'package:pje_publicacoes/features/perfil/perfil_page.dart';
import 'package:pje_publicacoes/features/publicacoes/mencoes.dart';
import 'package:pje_publicacoes/features/publicacoes/publicacao_detalhe_page.dart';
import 'package:pje_publicacoes/features/sessao/sessao_controller.dart';
import 'package:pje_publicacoes/shared/widgets/publicacao_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const _cfg = ConfigLogin(dominio: 'dig.auth.amazoncognito.com', clienteId: 'c');

class _RepoComLogin extends FakePjeRepository {
  @override
  Future<Saude> saude({bool verificarPje = false}) async => Saude(login: _cfg);
}

class _LoginFalso implements ServicoLogin {
  @override
  Future<Tokens> entrar(
    ConfigLogin cfg,
    ProvedorLogin provedor, {
    bool outraConta = false,
  }) async => throw UnimplementedError();
  @override
  Future<Tokens> renovar(ConfigLogin cfg, Tokens tokens) async => tokens;
  @override
  Future<void> sair(ConfigLogin cfg, Tokens tokens) async {}
}

class _LoginOutraConta implements ServicoLogin {
  _LoginOutraConta(this.aoEntrar);
  final VoidCallback aoEntrar;
  bool outraConta = false;

  @override
  Future<Tokens> entrar(
    ConfigLogin cfg,
    ProvedorLogin provedor, {
    bool outraConta = false,
  }) async {
    this.outraConta = outraConta;
    aoEntrar();
    return Tokens(
      idToken: 'carlos',
      refreshToken: 'r2',
      expiraEm: DateTime.now().add(const Duration(hours: 1)),
    );
  }

  @override
  Future<Tokens> renovar(ConfigLogin cfg, Tokens tokens) async => tokens;
  @override
  Future<void> sair(ConfigLogin cfg, Tokens tokens) async {}
}

const _joao = Membro(
  id: 'u_2',
  nome: 'Carlos Pereira',
  email: 'carlos@exemplo.com',
  papel: 'membro',
  perfilId: 2,
);

/// Maria (perfil 1, dona) e Carlos (perfil 2) no mesmo escritório, com a
/// sessão já guardada (abre sem pedir login).
Future<(SessaoController, _RepoComLogin, FakeContaRepository)> _montar(
  WidgetTester tester, {
  int? perfilDaMaria = 1,
  Size tamanho = celular,
  List<Notificacao> notificacoes = const [],
}) async {
  definirTamanho(tester, tamanho);
  final repo = _RepoComLogin();
  await repo.criarPerfil(
    const PerfilEntrada(
      nome: 'Carlos Pereira',
      oabNumero: '98765',
      oabUf: 'RJ',
    ),
  );
  final conta = FakeContaRepository(perfilId: perfilDaMaria)
    ..tipo = 'escritorio'
    ..nomeEscritorio = 'Souza & Pereira'
    ..outros.add(_joao)
    ..notificacoes.addAll(notificacoes);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final config = ConfigStore(prefs);
  await config.salvarServidor('https://servidor-teste');
  await config.salvarLogin(
    _cfg,
    Tokens(
      idToken: 'x',
      refreshToken: 'r',
      expiraEm: DateTime.now().add(const Duration(hours: 1)),
    ),
  );
  final sessao = SessaoController(
    config: config,
    criarRepositorio: (_, _) => repo,
    criarDemo: FakePjeRepository.new,
    login: _LoginFalso(),
    criarConta: (_, _, _) => conta,
  );
  await tester.pumpWidget(
    PjeApp(sessao: sessao, exportador: ExportadorPdf(podeCompartilhar: true)),
  );
  await sessao.iniciar();
  await tester.pumpAndSettle();
  return (sessao, repo, conta);
}

void main() {
  setUpAll(prepararFormatos);

  testWidgets('colega com e-mail próprio não entra na troca de perfil', (
    tester,
  ) async {
    final (sessao, _, _) = await _montar(tester);
    expect(sessao.etapa, EtapaSessao.pronto);
    expect(sessao.perfil.id, 1);
    // o perfil do Carlos é dele: aparece só na aba Buscar
    expect(sessao.perfisMonitorados.map((p) => p.id), [1]);
    await irPara(tester, 'Configurações');
    expect(find.text('Trocar de perfil'), findsNothing);
    // aba Advogados: só o próprio (aberto), e o "Monitorar advogado"
    await abrirAbaDoPerfil(tester, 'perfil-aba-monitorar');
    expect(find.byKey(const Key('perfil-cartao-perfil')), findsOneWidget);
    expect(find.byKey(const ValueKey('perfil-monitorado-2')), findsNothing);
    expect(find.byKey(const Key('perfil-monitorar-mais')), findsOneWidget);
    // aba Conta: "Adicionar conta" junto do e-mail
    await abrirAbaDoPerfil(tester, 'perfil-aba-conta');
    await tester.scrollUntilVisible(
      find.byKey(const Key('entrar-outra-conta')),
      120,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('perfil-lista-conta')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const Key('entrar-outra-conta')), findsOneWidget);
    expect(find.text('Adicionar outra conta'), findsOneWidget);
    // Com login, o servidor é o padrão: sem a tela de configuração.
    expect(find.text('Configuração do servidor'), findsNothing);
    expect(find.text('Monitorar advogado'), findsNothing);
    expect(find.byType(PerfilPage), findsOneWidget);
  });

  testWidgets('duas pessoas no mesmo computador trocam de conta', (
    tester,
  ) async {
    definirTamanho(tester, celular);
    final repo = _RepoComLogin();
    await repo.criarPerfil(
      const PerfilEntrada(
        nome: 'Carlos Pereira',
        oabNumero: '98765',
        oabUf: 'RJ',
      ),
    );
    final maria = FakeContaRepository(perfilId: 1);
    final carlos = FakeContaRepository(
      id: 'u_2',
      nome: 'Carlos Pereira',
      email: 'carlos@exemplo.com',
      perfilId: 2,
    );
    var atual = maria;
    final login = _LoginOutraConta(() => atual = carlos);
    SharedPreferences.setMockInitialValues({});
    final config = ConfigStore(await SharedPreferences.getInstance());
    await config.salvarServidor('https://servidor-teste');
    await config.salvarLogin(
      _cfg,
      Tokens(
        idToken: 'maria',
        refreshToken: 'r',
        expiraEm: DateTime.now().add(const Duration(hours: 1)),
      ),
    );
    final sessao = SessaoController(
      config: config,
      criarRepositorio: (_, _) => repo,
      criarDemo: FakePjeRepository.new,
      login: login,
      criarConta: (_, _, _) => atual,
    );
    await tester.pumpWidget(
      PjeApp(sessao: sessao, exportador: ExportadorPdf(podeCompartilhar: true)),
    );
    await sessao.iniciar();
    await tester.pumpAndSettle();
    expect(sessao.conta!.nome, 'Maria Souza');
    expect(sessao.outrasContas, isEmpty);

    // Entra o Carlos; a Maria fica guardada para a troca rápida.
    await irPara(tester, 'Configurações');
    await tocarVisivel(
      tester,
      find.byKey(const Key('entrar-outra-conta')),
      pagina: PerfilPage,
    );
    await tester.tap(find.byKey(const Key('outra-conta-email')));
    await tester.pumpAndSettle();
    expect(login.outraConta, isTrue);
    expect(sessao.conta!.nome, 'Carlos Pereira');
    expect(sessao.perfil.id, 2);
    expect(sessao.outrasContas.map((c) => c.nome), ['Maria Souza']);

    // Volta para a Maria com um toque.
    atual = maria;
    await irPara(tester, 'Configurações');
    await tocarVisivel(
      tester,
      find.byKey(const ValueKey('trocar-conta-u_1')),
      pagina: PerfilPage,
    );
    expect(sessao.conta!.nome, 'Maria Souza');
    expect(sessao.perfil.id, 1);
    expect(sessao.outrasContas.map((c) => c.nome), ['Carlos Pereira']);
  });

  testWidgets('sem OAB ligada: diz qual perfil é o seu', (tester) async {
    final (sessao, _, conta) = await _montar(tester, perfilDaMaria: null);
    expect(sessao.etapa, EtapaSessao.novoPerfil);
    // o perfil do Carlos já é dele: só o 1 aparece
    expect(find.byKey(const ValueKey('assumir-perfil-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('assumir-perfil-2')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('assumir-perfil-1')));
    await tester.pumpAndSettle();
    expect(sessao.etapa, EtapaSessao.pronto);
    expect(sessao.perfil.id, 1);
    expect(conta.perfilId, 1);
  });

  testWidgets('Buscar mostra o escritório e filtra por advogado', (
    tester,
  ) async {
    final (sessao, repo, _) = await _montar(tester);
    final doCarlos = await repo.listarPublicacoes(2, const FiltroPublicacoes());
    final minhas = await repo.listarPublicacoes(1, const FiltroPublicacoes());
    expect(doCarlos.total, greaterThan(0));
    await irPara(tester, 'Publicações');
    expect(find.byKey(const Key('filtro-advogado')), findsNothing);
    // Todos (padrão): as do escritório
    final todas = await repo.listarPublicacoes(
      1,
      const FiltroPublicacoes(escritorio: true),
    );
    expect(find.text('${todas.total} publicações'), findsOneWidget);
    // Só as do Carlos, com o nome dele no cartão
    await _escolherAdvogado(tester, const ValueKey('advogado-2'));
    expect(find.text('${doCarlos.total} publicações'), findsOneWidget);
    expect(find.byKey(const Key('cartao-advogado')), findsWidgets);
    expect(find.textContaining('Carlos Pereira'), findsWidgets);
    expect(find.text('Filtrar (1)'), findsOneWidget);
    // Minhas
    await _escolherAdvogado(tester, const Key('advogado-eu'));
    expect(find.text('${minhas.total} publicações'), findsOneWidget);
    expect(sessao.perfil.id, 1); // continua no perfil dela
  });

  testWidgets('anotação em publicação do colega com @ avisa o colega', (
    tester,
  ) async {
    final (_, repo, _) = await _montar(tester, tamanho: computador);
    await irPara(tester, 'Publicações');
    await _escolherAdvogado(tester, const ValueKey('advogado-2'));
    await tester.tap(find.byType(PublicacaoCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detalhe-anotacoes')).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('anotacao-nova')), 'Olá @Car');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mencao-u_2')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('anotacao-nova')),
      'Olá @Carlos Pereira confere o prazo',
    );
    await tester.tap(find.byKey(const Key('anotacao-salvar')));
    await tester.pumpAndSettle();
    expect(repo.mencoes, ['u_2']);
    expect(find.textContaining('Avisei Carlos Pereira'), findsOneWidget);
    // a anotação foi para o perfil do Carlos: não entrou nas da Maria
    final minhas = await repo.listarPublicacoes(1, const FiltroPublicacoes());
    final doCarlos = await repo.listarPublicacoes(2, const FiltroPublicacoes());
    expect(doCarlos.itens.where((p) => p.anotacoes.isNotEmpty), hasLength(1));
    expect(minhas.itens.where((p) => p.anotacoes.isNotEmpty), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Escritório > Notificações: selo e abre no comentário', (
    tester,
  ) async {
    final (sessao, repo, conta) = await _montar(tester);
    final pub = (await repo.listarPublicacoes(
      1,
      const FiltroPublicacoes(),
    )).itens.first;
    final nota = await repo.criarAnotacao(1, pub.id, '@Maria Souza confere?');
    conta.notificacoes.add(
      Notificacao(
        id: 1,
        publicacaoId: pub.id,
        anotacaoId: nota.id,
        autorNome: 'Carlos Pereira',
        autorId: 'u_2',
        perfilId: 1,
        texto: '@Maria Souza confere?',
        titulo: 'Intimação · TJSP',
        criadaEm: DateTime(2026, 12, 11, 15),
      ),
    );
    await sessao.atualizarNotificacoes();
    await tester.pumpAndSettle();
    expect(naNavegacao('Notificações'), findsNothing);
    expect(naNavegacao('Escritório'), findsOneWidget);
    expect(find.byKey(const Key('selo-notificacoes')), findsOneWidget);
    await irPara(tester, 'Escritório');
    await tester.tap(find.byKey(const Key('escritorio-notificacoes')));
    await tester.pumpAndSettle();
    expect(find.text('Carlos Pereira mencionou você'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('notificacao-1')));
    await tester.pumpAndSettle();
    expect(find.byType(PublicacaoDetalhePage), findsOneWidget);
    // já abre nas anotações, com o comentário em destaque
    expect(find.byKey(const Key('anotacoes-aba')), findsOneWidget);
    expect(find.text('@Maria Souza confere?'), findsWidgets);
    expect(conta.notificacoes.single.lida, isTrue);
    await tester.tap(find.byKey(const Key('anotacoes-fechar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Voltar').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('selo-notificacoes')), findsNothing);
  });

  testWidgets(
    'Escritório: um escritório abre direto, com pessoas e advogados',
    (tester) async {
      final (sessao, _, conta) = await _montar(tester);
      conta.advogados.add(
        const AdvogadoDoEscritorio(
          perfilId: 2,
          nome: 'Carlos Pereira',
          oabNumero: '98765',
          oabUf: 'RJ',
          monitoradoPorId: 'u_2',
          monitoradoPorNome: 'Carlos Pereira',
        ),
      );
      await sessao.recarregarConta();
      await irPara(tester, 'Escritório');
      final lista = find.byKey(const Key('escritorio-detalhe'));
      expect(lista, findsOneWidget);
      expect(find.text('Souza & Pereira'), findsWidgets);
      expect(
        find.byKey(const ValueKey('escritorio-membro-u_1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('escritorio-membro-u_2')),
        findsOneWidget,
      );
      expect(find.textContaining('(você)'), findsOneWidget);
      expect(find.byKey(const Key('escritorio-adicionar')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('escritorio-advogado-2')),
        200,
        scrollable: find
            .descendant(of: lista, matching: find.byType(Scrollable))
            .first,
      );
      expect(find.textContaining('monitorado por Carlos'), findsOneWidget);
      for (final chave in ['conta-criar-escritorio', 'escritorio-entrar']) {
        await tester.scrollUntilVisible(
          find.byKey(Key(chave)),
          200,
          scrollable: find
              .descendant(of: lista, matching: find.byType(Scrollable))
              .first,
        );
        expect(find.byKey(Key(chave)), findsOneWidget, reason: chave);
      }
      // trocar de conta fica em Configurações
      expect(find.byKey(const Key('entrar-outra-conta')), findsNothing);
    },
  );

  testWidgets('Adicionar > Convidar pessoas mostra o código para copiar', (
    tester,
  ) async {
    final (_, _, conta) = await _montar(tester);
    await irPara(tester, 'Escritório');
    await tester.tap(find.byKey(const Key('escritorio-adicionar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adicionar-convidar')));
    await tester.pumpAndSettle();
    expect(find.text('K7M2-QX9P'), findsOneWidget);
    String? copiado;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiado = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.tap(find.byKey(const Key('convite-copiar')));
    await tester.pumpAndSettle();
    expect(copiado, 'K7M2QX9P');
    // quem administra troca o código
    await tester.tap(find.byKey(const Key('convite-novo-codigo')));
    await tester.pumpAndSettle();
    expect(conta.codigo, 'R4T8WZ2N');
    expect(find.text('R4T8-WZ2N'), findsOneWidget);
  });

  testWidgets('Adicionar > meus advogados põe o advogado no escritório', (
    tester,
  ) async {
    final (_, _, conta) = await _montar(tester);
    conta.meusPerfis[1] = 'Maria Souza';
    await irPara(tester, 'Escritório');
    expect(find.byKey(const ValueKey('escritorio-advogado-1')), findsNothing);
    await tester.tap(find.byKey(const Key('escritorio-adicionar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adicionar-advogados')));
    await tester.pumpAndSettle();
    // o do colega não aparece para marcar
    expect(find.byKey(const ValueKey('meu-advogado-2')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('meu-advogado-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('meus-advogados-ok')));
    await tester.pumpAndSettle();
    expect(conta.advogados.map((a) => a.perfilId), [1]);
    expect(
      find.byKey(const ValueKey('escritorio-advogado-1'), skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('computador: escritório e notificações lado a lado', (
    tester,
  ) async {
    await _montar(tester, tamanho: computador);
    await irPara(tester, 'Escritório');
    expect(find.byKey(const Key('escritorio-detalhe')), findsOneWidget);
    expect(
      find.byKey(const Key('escritorio-notificacoes-lado')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('escritorio-notificacoes')), findsNothing);
  });

  testWidgets('em dois escritórios: cartões para escolher e filtro na Buscar', (
    tester,
  ) async {
    final (sessao, _, conta) = await _montar(tester);
    conta.outrosEscritorios.add(
      const EscritorioDaConta(id: 7, nome: 'Lima Advogados'),
    );
    await sessao.recarregarConta();
    await irPara(tester, 'Escritório');
    expect(find.byKey(const ValueKey('escritorio-cartao-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('escritorio-cartao-7')), findsOneWidget);
    expect(find.byKey(const ValueKey('escritorio-membro-u_1')), findsNothing);
    // escolher abre o escritório e mostra a lista e o convidar
    await tester.tap(find.byKey(const ValueKey('escritorio-cartao-7')));
    await tester.pumpAndSettle();
    expect(sessao.conta!.escritorio.id, 7);
    expect(find.byKey(const Key('escritorio-nome')), findsOneWidget);
    expect(find.byKey(const ValueKey('escritorio-membro-u_1')), findsOneWidget);
    // voltar para os cartões
    await tester.tap(find.byKey(const Key('escritorio-voltar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('escritorio-cartao-1')), findsOneWidget);
    // Buscar > Filtrar: escolher o escritório troca o aberto
    await irPara(tester, 'Publicações');
    await tester.tap(find.byKey(const Key('botao-filtrar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('filtro-escritorio')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('escritorio-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mostrar resultados'));
    await tester.pumpAndSettle();
    expect(sessao.conta!.escritorio.id, 1);
  });

  testWidgets('quem criou exclui o escritório, depois de confirmar', (
    tester,
  ) async {
    final (sessao, _, conta) = await _montar(tester);
    await irPara(tester, 'Escritório');
    final lista = find.byKey(const Key('escritorio-detalhe'));
    final excluir = find.byKey(const Key('escritorio-excluir'));
    await tester.scrollUntilVisible(
      excluir,
      200,
      scrollable: find
          .descendant(of: lista, matching: find.byType(Scrollable))
          .first,
    );
    await tester.drag(lista, const Offset(0, -300));
    await tester.pumpAndSettle();
    // cancelar não exclui
    await tester.tap(excluir);
    await tester.pumpAndSettle();
    expect(find.text('Excluir Souza & Pereira?'), findsOneWidget);
    expect(find.textContaining('Não dá para desfazer'), findsOneWidget);
    expect(find.textContaining('1 pessoa além de você'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(sessao.conta!.escritorio.individual, isFalse);
    // confirmar exclui e volta para "Criar escritório"
    await tester.tap(excluir);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('escritorio-excluir-confirmar')));
    await tester.pumpAndSettle();
    expect(sessao.conta!.escritorio.individual, isTrue);
    expect(conta.outros, isEmpty);
    expect(find.text('Souza & Pereira foi excluído.'), findsOneWidget);
    expect(find.byKey(const Key('conta-criar-escritorio')), findsOneWidget);
  });

  testWidgets('membro não vê "Excluir escritório"', (tester) async {
    final (sessao, _, conta) = await _montar(tester);
    conta.papel = 'membro';
    await sessao.recarregarConta();
    await irPara(tester, 'Escritório');
    expect(find.byKey(const Key('escritorio-excluir')), findsNothing);
    expect(
      find.byKey(const Key('escritorio-sair'), skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('sem escritório: só criar e entrar', (tester) async {
    final (sessao, _, conta) = await _montar(tester);
    conta
      ..tipo = 'individual'
      ..outros.clear();
    await sessao.recarregarConta();
    await irPara(tester, 'Escritório');
    expect(find.textContaining('Um escritório junta pessoas'), findsOneWidget);
    expect(find.byKey(const Key('escritorio-adicionar')), findsNothing);
    expect(find.byKey(const Key('conta-criar-escritorio')), findsOneWidget);
    expect(find.byKey(const Key('escritorio-entrar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('conta-criar-escritorio')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('escritorio-texto')), 'Novo');
    await tester.tap(find.byKey(const Key('escritorio-texto-ok')));
    await tester.pumpAndSettle();
    expect(sessao.conta!.escritorio.nome, 'Novo');
    // abre o escritório novo (nunca o cadastro de advogado)
    expect(sessao.etapa, EtapaSessao.pronto);
    expect(find.byKey(const Key('escritorio-adicionar')), findsOneWidget);
  });

  testWidgets('cadastro repetido do próprio advogado não aparece como colega', (
    tester,
  ) async {
    final (sessao, repo, _) = await _montar(tester);
    // outro perfil com a mesma OAB do perfil aberto (cadastro repetido)
    final eu = sessao.perfil;
    final repetido = await repo.criarPerfil(
      PerfilEntrada(nome: eu.nome, oabNumero: eu.oabNumero, oabUf: eu.oabUf),
    );
    await sessao.recarregarPerfis();
    await tester.pumpAndSettle();
    expect(sessao.eMeuAdvogado(repetido), isTrue);
    expect(sessao.colegasDoEscritorio.map((p) => p.nome), ['Carlos Pereira']);
    await irPara(tester, 'Publicações');
    await tester.tap(find.byKey(const Key('botao-filtrar')));
    await tester.pumpAndSettle();
    final noFiltro = find.byKey(const Key('filtro-advogado'));
    expect(
      find.descendant(of: noFiltro, matching: find.byType(FilterChip)),
      findsNWidgets(3), // Todos, eu e o Carlos
    );
    expect(find.byKey(ValueKey('advogado-${repetido.id}')), findsNothing);
  });

  testWidgets('barra com 6 abas cabe no celular pequeno', (tester) async {
    await _montar(tester, tamanho: celularPequeno);
    expect(naNavegacao('Escritório'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('menções: acha os colegas citados e insere o nome', () {
    const colegas = [_joao, Membro(id: 'u_3', nome: 'Ana Reis')];
    expect(mencoesNoTexto('fala @carlos pereira e @Ana', colegas), [
      'u_2',
      'u_3',
    ]);
    expect(mencoesNoTexto('fala @Carlo e @Anabela', colegas), isEmpty);
    expect(mencoesNoTexto('@Ana Réis veja', colegas), ['u_3']);
    final v = inserirMencao(
      const TextEditingValue(
        text: 'Oi @Car',
        selection: TextSelection.collapsed(offset: 7),
      ),
      _joao,
    );
    expect(v.text, 'Oi @Carlos Pereira ');
    expect(mencaoEmDigitacao(v), isNull);
    expect(
      mencaoEmDigitacao(
        const TextEditingValue(
          text: 'e-mail@x',
          selection: TextSelection.collapsed(offset: 8),
        ),
      ),
      isNull,
    );
  });
}

/// Abre "Filtrar", toca no advogado (pelo nome) e mostra os resultados.
Future<void> _escolherAdvogado(WidgetTester tester, Key chave) async {
  await tester.tap(find.byKey(const Key('botao-filtrar')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('filtro-advogado')), findsOneWidget);
  final noFiltro = find.byKey(const Key('filtro-advogado'));
  Finder nome(String t) =>
      find.descendant(of: noFiltro, matching: find.text(t));
  expect(nome('Todos'), findsOneWidget);
  expect(find.byKey(const Key('advogado-eu')), findsOneWidget);
  expect(nome('Carlos Pereira'), findsOneWidget);
  // vários podem ficar marcados: começa do "Todos" e marca só este
  await tester.tap(find.byKey(const Key('advogado-todos')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(chave));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('filtro-aplicar')));
  await tester.pumpAndSettle();
}
