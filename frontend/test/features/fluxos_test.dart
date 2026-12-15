// Testes de widget que simulam o uso real do app (fluxos F1–F5 de
// docs/ARQUITETURA.md), com o repositório falso.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/erros.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/perfil/perfil_page.dart';
import 'package:pje_publicacoes/features/publicacoes/publicacao_detalhe_page.dart';
import 'package:pje_publicacoes/features/sessao/sessao_controller.dart';

import 'package:pje_publicacoes/features/publicacoes/publicacoes_page.dart';

import '../helpers.dart';

void main() {
  setUpAll(prepararFormatos);

  group('F1 primeiro acesso', () {
    testWidgets('configuração → novo perfil → resumo', (tester) async {
      final repo = FakePjeRepository(comPerfil: false);
      final sessao = await montarApp(tester, repo: repo, conectado: false);

      expect(sessao.etapa, EtapaSessao.configuracao);
      expect(find.text('Configuração'), findsOneWidget);
      // Servidor padrão já vem preenchido.
      // Endereço e chave ficam escondidos em "Avançado".
      expect(find.byKey(const Key('config-chave')), findsNothing);
      await tester.tap(find.byKey(const Key('config-avancado')));
      await tester.pumpAndSettle();
      expect(find.text('http://52.67.160.198'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('config-chave')),
        'minha-chave',
      );
      await tester.tap(find.byKey(const Key('config-conectar')));
      await tester.pumpAndSettle();

      expect(
        find.text('Muito prazer, chefe! Quem eu devo acompanhar?'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('perfil-nome')),
        'Maria Souza',
      );
      await tester.enterText(find.byKey(const Key('perfil-oab')), '123456/sp');
      await tester.pump(const Duration(seconds: 5)); // aviso "Conectado" some
      await tester.pumpAndSettle();
      await tocarNoFormulario(tester, find.byKey(const Key('perfil-salvar')));

      expect(sessao.etapa, EtapaSessao.pronto);
      expect(find.byKey(const Key('resumo-frase')), findsOneWidget);
      expect(repo.chamadas['criarPerfil'], 1);
      // O nome é fixo: o do app.
      expect(sessao.estagiario.nome, 'Digníssimo Estagiário');
    });

    testWidgets('perfil: UF obrigatória quando há OAB', (tester) async {
      await montarApp(tester, repo: FakePjeRepository(comPerfil: false));
      await tester.enterText(
        find.byKey(const Key('perfil-nome')),
        'Maria Souza',
      );
      await tester.enterText(find.byKey(const Key('perfil-oab')), '999999');
      await tocarNoFormulario(tester, find.byKey(const Key('perfil-salvar')));
      expect(find.text('Escolha a UF. Ex.: 999999/SP'), findsOneWidget);
    });

    testWidgets('perfil: só o número da OAB já preenche nome e UF', (
      tester,
    ) async {
      final repo = FakePjeRepository(comPerfil: false);
      await montarApp(tester, repo: repo);
      await tester.enterText(find.byKey(const Key('perfil-oab')), '98.765');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('98765/RJ'), findsOneWidget);
      expect(find.text('CARLOS PEREIRA'), findsWidgets);
      expect(find.textContaining('OAB encontrada no Diário'), findsOneWidget);
      await tocarNoFormulario(tester, find.byKey(const Key('perfil-salvar')));
      expect(find.byKey(const Key('oab-corrigir')), findsNothing);
      expect(repo.chamadas['criarPerfil'], 1);
    });

    testWidgets('perfil: OAB que não aparece no Diário pede confirmação', (
      tester,
    ) async {
      final repo = FakePjeRepository(comPerfil: false);
      await montarApp(tester, repo: repo);
      await tester.enterText(
        find.byKey(const Key('perfil-nome')),
        'Maria Souza',
      );
      await tester.enterText(find.byKey(const Key('perfil-oab')), '111111/SP');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('Não achei essa OAB'), findsOneWidget);
      await tocarNoFormulario(tester, find.byKey(const Key('perfil-salvar')));
      expect(find.text('Confira a OAB'), findsOneWidget);
      await tester.tap(find.byKey(const Key('oab-corrigir')));
      await tester.pumpAndSettle();
      expect(repo.chamadas['criarPerfil'], isNull);
      await tocarNoFormulario(tester, find.byKey(const Key('perfil-salvar')));
      await tester.tap(find.byKey(const Key('oab-cadastrar-assim')));
      await tester.pumpAndSettle();
      expect(repo.chamadas['criarPerfil'], 1);
    });

    testWidgets('chave errada mostra mensagem clara', (tester) async {
      final repo = FakePjeRepository(
        simularErro: (op) => op == 'listarPerfis' ? erroChave : null,
      );
      await montarApp(tester, repo: repo, conectado: false);
      await tester.tap(find.byKey(const Key('config-avancado')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('config-chave')), 'errada');
      await tester.tap(find.byKey(const Key('config-conectar')));
      await tester.pumpAndSettle();
      expect(find.text('Chave de acesso incorreta.'), findsOneWidget);
    });

    testWidgets('servidor fora do ar mostra mensagem clara', (tester) async {
      final repo = FakePjeRepository(simularErro: (op) => erroRede);
      await montarApp(tester, repo: repo, conectado: false);
      await tester.tap(find.byKey(const Key('config-conectar')));
      await tester.pumpAndSettle();
      expect(
        find.text('Servidor fora do ar ou endereço errado.'),
        findsOneWidget,
      );
    });

    testWidgets('servidor salvo mas fora do ar: tentar de novo ou configurar', (
      tester,
    ) async {
      ApiException? erro = erroRede;
      final repo = FakePjeRepository(simularErro: (_) => erro);
      final sessao = await montarApp(tester, repo: repo);
      expect(sessao.etapa, EtapaSessao.erroConexao);
      expect(find.text('Não foi possível conectar'), findsOneWidget);
      expect(find.text('Configuração'), findsOneWidget);

      erro = null;
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('resumo-frase')), findsOneWidget);
    });

    testWidgets('modo demonstração entra sem servidor', (tester) async {
      await montarApp(tester, conectado: false);
      await tester.tap(find.byKey(const Key('config-demo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('resumo-frase')), findsOneWidget);
      expect(find.text('Demonstração: dados fictícios'), findsOneWidget);
    });
  });

  group('F2 resumo diário', () {
    testWidgets('mostra publicações de hoje e quantas são novas', (
      tester,
    ) async {
      await montarApp(tester);
      expect(
        find.textContaining(
          'Separei 3 publicações nas últimas 24h. 2 são novas',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('marca-nova')), findsNWidgets(2));
    });

    testWidgets('puxar para baixo busca novas no PJe e avisa', (tester) async {
      final repo = FakePjeRepository();
      await montarApp(tester, repo: repo);
      expect(find.byKey(const Key('resumo-buscar-novas')), findsNothing);
      await puxarParaAtualizar(tester);
      expect(find.text('2 publicações novas encontradas.'), findsOneWidget);
      expect(
        find.textContaining(
          'Separei 5 publicações nas últimas 24h. 4 são novas',
        ),
        findsOneWidget,
      );
    });

    testWidgets('sem publicações hoje mostra estado vazio com ação', (
      tester,
    ) async {
      final repo = FakePjeRepository(comPerfil: false);
      await repo.criarPerfil(const PerfilEntrada(nome: 'Fulano de Tal'));
      await montarApp(tester, repo: repo);
      expect(find.text('Nada novo nas últimas 24h'), findsOneWidget);
      expect(
        find.text('Nada novo nas últimas 24h. Fico de olho e aviso.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('resumo-atualizar')), findsOneWidget);
    });

    testWidgets('marcar todas do dia como lidas', (tester) async {
      await montarApp(tester);
      await tester.tap(find.byTooltip('Mais opções'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar todas do dia como lidas'));
      await tester.pumpAndSettle();
      expect(find.text('2 publicações marcadas como lidas'), findsOneWidget);
      expect(find.byKey(const Key('marca-nova')), findsNothing);
    });

    testWidgets('enviar resumo por e-mail', (tester) async {
      await montarApp(tester);
      await tester.tap(find.byTooltip('Mais opções'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar resumo por e-mail'));
      await tester.pumpAndSettle();
      expect(
        find.text('Resumo enviado para maria@exemplo.com.'),
        findsOneWidget,
      );
    });
  });

  group('F3 histórico com busca por texto e data', () {
    testWidgets('busca por palavra, sem acento e em maiúsculas', (
      tester,
    ) async {
      await montarApp(tester);
      await irPara(tester, 'Publicações');
      final total = find.textContaining(RegExp(r'^\d+ publicações$'));
      expect(total, findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('campo-busca-historico')),
        'TUTELA URGENCIA',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      final achadas = cartoes(tester);
      expect(achadas, isNotEmpty);
      expect(
        achadas.every((p) => p.texto.contains('tutela de urgência')),
        isTrue,
      );
    });

    testWidgets('nada encontrado → limpar filtros', (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Publicações');
      await tester.enterText(
        find.byKey(const Key('campo-busca-historico')),
        'xyzzy',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Nada encontrado'), findsOneWidget);
      await tocarVisivel(
        tester,
        find.widgetWithText(OutlinedButton, 'Limpar filtros'),
      );
      expect(
        find.descendant(
          of: find.byType(PublicacoesPage),
          matching: find.textContaining(RegExp(r'^\d+ publicações$')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('filtro "Não lidas"', (tester) async {
      final repo = FakePjeRepository();
      final sessao = await montarApp(tester, repo: repo);
      await irPara(tester, 'Publicações');
      await filtrar(tester, () async {
        await tester.tap(find.byKey(const Key('filtro-nao-lidas')));
        await tester.pumpAndSettle();
      });
      expect(find.text('Filtrar (1)'), findsOneWidget);
      final n = sessao.perfil.naoLidas;
      expect(
        find.text('$n ${n == 1 ? 'publicação' : 'publicações'}'),
        findsOneWidget,
      );
    });

    testWidgets('filtro por período usa o seletor de datas em português', (
      tester,
    ) async {
      await montarApp(tester, tamanho: computador);
      await irPara(tester, 'Publicações');
      await tester.tap(find.byKey(const Key('botao-filtrar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filtro-periodo')));
      await tester.pumpAndSettle();
      expect(find.text('Escolha o período'), findsOneWidget);
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();
    });

    testWidgets('abrir detalhe marca como lida, favorita e anota', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      final sessao = await montarApp(tester, repo: repo);
      final antes = sessao.perfil.naoLidas;

      await tester.tap(find.byKey(const Key('marca-nova')).first);
      await tester.pumpAndSettle();
      expect(find.text('Documento original'), findsOneWidget);
      expect(find.text('Lida'), findsOneWidget);
      expect(sessao.perfil.naoLidas, antes - 1);

      // Salvar numa pasta pela folha "Salvar".
      await tester.tap(find.byKey(const Key('detalhe-salvar')));
      await tester.pumpAndSettle();
      expect(find.text('Salvar publicação'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('nova-pasta')),
        'Cliente João',
      );
      await tester.tap(find.byTooltip('Criar pasta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('salvar-concluir')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Publicação salva.').evaluate().isNotEmpty ||
            find.text('Pastas atualizadas.').evaluate().isNotEmpty,
        isTrue,
      );
      expect(
        find.descendant(
          of: find.byType(PublicacaoDetalhePage),
          matching: find.text('Cliente João'),
        ),
        findsOneWidget,
      );

      // A anotação fica na aba lateral, com data e hora.
      await tester.tap(find.byKey(const Key('detalhe-anotacoes')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('anotacao-nova')),
        'Prazo até sexta',
      );
      await tester.tap(find.byKey(const Key('anotacao-salvar')));
      await tester.pumpAndSettle();
      expect(find.text('Anotação salva, chefe.'), findsOneWidget);
      expect(repo.chamadas['criarAnotacao'], 1);
      expect(find.text('Prazo até sexta'), findsOneWidget);
      await tester.tap(find.byKey(const Key('anotacoes-fechar')));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('marca-nova')), findsOneWidget);
      expect(find.byIcon(Icons.bookmark), findsWidgets);
    });
  });

  group('F4 busca ao vivo no PJe', () {
    testWidgets('sem filtros explica o que preencher', (tester) async {
      final repo = FakePjeRepository();
      await salvarExemplos(repo);
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Buscar no Diário');
      // Tudo aberto, avisa que um campo basta e o botão só liga com algo preenchido.
      // A explicação fica no "?" do topo.
      await tester.tap(find.byKey(const Key('ajuda')).last);
      await tester.pumpAndSettle();
      expect(find.textContaining('um campo já basta'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ajuda-entendi')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('busca-parte')), findsOneWidget);
      expect(find.byKey(const Key('busca-texto')), findsOneWidget);
      expect(find.byKey(const Key('botao-buscar-pje')), findsOneWidget);
      expect(
        tester
            .widget<ButtonStyleButton>(
              find.byKey(const Key('botao-buscar-pje')),
            )
            .onPressed,
        isNull,
      );
      expect(find.byKey(const Key('busca-falta')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('busca-principal')),
        '123456',
      );
      await tester.pump();
      expect(find.textContaining('Falta a UF da OAB'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('busca-principal')),
        '123456/SP',
      );
      await tester.pump();
      expect(
        tester
            .widget<ButtonStyleButton>(
              find.byKey(const Key('botao-buscar-pje')),
            )
            .onPressed,
        isNotNull,
      );
      expect(find.byKey(const Key('busca-falta')), findsNothing);
      expect(repo.chamadas['buscarNoPje'], isNull);
    });

    testWidgets('"Usar meus dados" busca pela OAB e mostra resultados', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      await salvarExemplos(repo);
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Buscar no Diário');
      await tester.tap(find.text('Usar meus dados'));
      await tester.pumpAndSettle();
      expect(find.text('123456/SP'), findsOneWidget);
      await tester.tap(find.byKey(const Key('botao-buscar-pje')));
      await tester.pumpAndSettle();
      expect(repo.chamadas['buscarNoPje'], 1);
      expect(find.textContaining('resultados'), findsOneWidget);
      // Já salvas no perfil aparecem com o marcador.
      expect(find.byIcon(Icons.bookmark), findsWidgets);
    });

    testWidgets('busca por outro advogado e salva no perfil', (tester) async {
      final repo = FakePjeRepository();
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Buscar no Diário');
      await tester.enterText(
        find.byKey(const Key('busca-principal')),
        'Carlos Pereira',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('botao-buscar-pje')));
      await tester.pumpAndSettle();
      final salvar = find.byTooltip('Salvar');
      expect(salvar, findsWidgets);
      await tocarVisivel(tester, salvar.first);
      expect(find.text('Salvar publicação'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('nova-pasta')),
        'Cliente Carlos',
      );
      await tester.tap(find.byTooltip('Criar pasta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('salvar-concluir')));
      await tester.pumpAndSettle();
      expect(find.text('Publicação salva.'), findsOneWidget);
      expect(repo.chamadas['criarPasta'], 1);
      expect(repo.chamadas['definirPastas'], 1);
    });

    testWidgets('filtro de texto junto com nome', (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Buscar no Diário');
      await tester.enterText(
        find.byKey(const Key('busca-principal')),
        'Maria Souza',
      );
      await tester.pump();
      await tester.enterText(find.byKey(const Key('busca-texto')), 'audiência');
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('botao-buscar-pje')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('botao-buscar-pje')));
      await tester.pumpAndSettle();
      final achadas = cartoes(tester);
      expect(achadas, isNotEmpty);
      expect(achadas.every((p) => p.texto.contains('audiência')), isTrue);
    });

    testWidgets('PJe pedindo para esperar (429) mostra mensagem', (
      tester,
    ) async {
      final repo = FakePjeRepository(
        simularErro: (op) => op == 'buscarNoPje' ? erroLimite : null,
      );
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Buscar no Diário');
      await tester.enterText(find.byKey(const Key('busca-principal')), 'Maria');
      await tester.pump();
      await tester.tap(find.byKey(const Key('botao-buscar-pje')));
      await tester.pumpAndSettle();
      expect(
        find.text('O PJe pediu para esperar. Tente em instantes.'),
        findsOneWidget,
      );
      expect(find.text('Tentar de novo'), findsOneWidget);
    });
  });

  group('F5 e perfil', () {
    testWidgets('editar perfil', (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Configurações');
      await tester.tap(find.byTooltip('Editar advogado'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('perfil-nome')),
        'Maria Souza Lima',
      );
      await tocarNoFormulario(tester, find.text('Salvar alterações'));
      await tester.pumpAndSettle();
      expect(find.text('Maria Souza Lima'), findsOneWidget);
    });

    testWidgets(
      'lê o Diário sozinho ao abrir e ao voltar (no máx. a cada 30 min)',
      (tester) async {
        final repo = FakePjeRepository();
        final sessao = await montarApp(
          tester,
          repo: repo,
          lerDiarioSozinho: true,
        );
        expect(repo.chamadas['sincronizar'], 1);
        await sessao.lerDiarioSozinho();
        expect(repo.chamadas['sincronizar'], 1, reason: 'acabou de ler');
      },
    );

    testWidgets('criar segundo perfil e trocar', (tester) async {
      final sessao = await montarApp(tester);
      await irPara(tester, 'Configurações');
      await tocarVisivel(
        tester,
        find.byKey(const Key('perfil-monitorar-mais')),
        pagina: PerfilPage,
      );
      await tester.enterText(
        find.byKey(const Key('perfil-nome')),
        'Carlos Pereira',
      );
      await tocarNoFormulario(tester, find.byKey(const Key('perfil-salvar')));
      await tester.pumpAndSettle();
      // continua no advogado aberto; troca pela lista
      expect(sessao.perfil.nome, 'Maria Souza');
      expect(sessao.perfis, hasLength(2));

      await tocarVisivel(tester, find.text('Carlos Pereira'));
      expect(sessao.perfil.nome, 'Carlos Pereira');
    });

    testWidgets('excluir perfil pede confirmação', (tester) async {
      final sessao = await montarApp(tester);
      await irPara(tester, 'Configurações');
      await tocarVisivel(
        tester,
        find.byKey(const Key('perfil-excluir')),
        pagina: PerfilPage,
      );
      expect(find.text('Parar de monitorar Maria Souza?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(sessao.etapa, EtapaSessao.pronto);

      await tocarVisivel(
        tester,
        find.byKey(const Key('perfil-excluir')),
        pagina: PerfilPage,
      );
      await tester.tap(find.byKey(const Key('perfil-excluir-confirmar')));
      await tester.pumpAndSettle();
      // sem nenhum advogado: vai direto para "Monitorar advogado"
      expect(sessao.etapa, EtapaSessao.novoPerfil);
      expect(
        find.text('Muito prazer, chefe! Quem eu devo acompanhar?'),
        findsOneWidget,
      );
    });

    testWidgets('excluir um advogado abre outro sozinho', (tester) async {
      final repo = FakePjeRepository();
      await repo.criarPerfil(const PerfilEntrada(nome: 'Carlos Pereira'));
      final sessao = await montarApp(tester, repo: repo);
      final antes = sessao.perfil;
      await irPara(tester, 'Configurações');
      await tocarVisivel(
        tester,
        find.byKey(const Key('perfil-excluir')),
        pagina: PerfilPage,
      );
      await tester.tap(find.byKey(const Key('perfil-excluir-confirmar')));
      await tester.pumpAndSettle();
      expect(sessao.etapa, EtapaSessao.pronto);
      expect(sessao.perfis.map((p) => p.id), isNot(contains(antes.id)));
      expect(sessao.perfil.id, isNot(antes.id));
      expect(find.textContaining('Agora você está vendo'), findsOneWidget);
    });

    testWidgets('sincronizar escolhendo o período', (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Configurações');
      await tester.tap(find.byKey(const Key('perfil-ultima-atualizacao')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 dias'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('2 publicações novas encontradas.'),
        findsOneWidget,
      );
    });

    testWidgets('configuração abre e volta sem perder o perfil', (
      tester,
    ) async {
      final sessao = await montarApp(tester);
      await irPara(tester, 'Configurações');
      await abrirAbaDoPerfil(tester, 'perfil-aba-conta');
      await tocarVisivel(
        tester,
        find.text('Configuração do servidor'),
        pagina: PerfilPage,
      );
      expect(sessao.etapa, EtapaSessao.configuracao);
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(sessao.etapa, EtapaSessao.pronto);
    });
  });
}
