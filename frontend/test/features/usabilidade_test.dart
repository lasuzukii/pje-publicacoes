// Testes de usabilidade: tamanhos de tela, texto grande, estados de
// carregando/vazio/erro e diretrizes de acessibilidade.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/publicacoes/publicacao_detalhe_page.dart';
import 'package:pje_publicacoes/features/sessao/sessao_controller.dart';
import 'package:pje_publicacoes/shared/widgets/publicacao_card.dart';

import '../helpers.dart';

const abas = ['Hoje', 'Buscar', 'Salvas', 'Geral', 'Perfil'];

void main() {
  setUpAll(prepararFormatos);

  group('layout responsivo', () {
    final tamanhos = {
      'celular pequeno (320x568)': celularPequeno,
      'celular (390x844)': celular,
      'tablet (820x1180)': tablet,
      'computador (1366x768)': computador,
    };
    for (final MapEntry(key: nome, value: tamanho) in tamanhos.entries) {
      testWidgets('todas as abas sem estouro de layout: $nome', (tester) async {
        await montarApp(tester, tamanho: tamanho);
        final lateral = tamanho.width >= 700;
        expect(
          find.byType(NavigationRail),
          lateral ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(NavigationBar),
          lateral ? findsNothing : findsOneWidget,
        );
        for (final aba in abas) {
          await irPara(tester, aba);
          expect(tester.takeException(), isNull, reason: 'aba $aba');
        }
        // Busca com resultados também cabe na tela.
        await irPara(tester, 'Geral');
        await tocarVisivel(tester, find.text('Usar meus dados'));
        await tocarVisivel(tester, find.byKey(const Key('botao-buscar-pje')));
        await tester.pumpAndSettle();
        expect(find.textContaining('resultados'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'no celular a busca recolhe o formulário e mostra os resultados',
      (tester) async {
        await montarApp(tester);
        await irPara(tester, 'Geral');
        await tester.tap(find.text('Usar meus dados'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('botao-buscar-pje')));
        await tester.pumpAndSettle();
        expect(find.text('Alterar busca'), findsOneWidget);
        expect(find.byKey(const Key('busca-principal')), findsNothing);
        await tester.tap(find.text('Alterar busca'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('busca-principal')), findsOneWidget);
        expect(
          find.text('123456/SP'),
          findsOneWidget,
        ); // não perdeu o que digitou
      },
    );

    testWidgets('no computador formulário e resultados ficam lado a lado', (
      tester,
    ) async {
      await montarApp(tester, tamanho: computador);
      await irPara(tester, 'Geral');
      await tester.tap(find.text('Usar meus dados'));
      await tester.pumpAndSettle();
      // Antes de buscar: formulário e área de resultados lado a lado.
      expect(find.byKey(const Key('busca-principal')), findsOneWidget);
      expect(find.text('Pesquisa ao vivo no Diário oficial'), findsOneWidget);
      await tester.tap(find.byKey(const Key('botao-buscar-pje')));
      await tester.pumpAndSettle();
      // Depois: o formulário vira uma faixa e lista + detalhe ocupam a tela.
      expect(find.text('Alterar busca'), findsOneWidget);
      expect(find.textContaining('resultados'), findsOneWidget);
      expect(find.text('Escolha uma publicação, patrão'), findsOneWidget);
      await tester.tap(find.byType(PublicacaoCard).first);
      await tester.pumpAndSettle();
      expect(find.byType(PublicacaoDetalhePage), findsOneWidget);
      expect(find.byType(PublicacaoCard), findsWidgets); // a lista continua
      expect(find.byTooltip('Voltar'), findsNothing);
    });

    testWidgets('no computador o Hoje abre a publicação ao lado da lista', (
      tester,
    ) async {
      await montarApp(tester, tamanho: computador);
      await tester.tap(find.byKey(const Key('marca-nova')).first);
      await tester.pumpAndSettle();
      expect(find.byType(PublicacaoDetalhePage), findsOneWidget);
      expect(find.byKey(const Key('resumo-frase')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('detalhe da publicação cabe no celular pequeno', (
      tester,
    ) async {
      await montarApp(tester, tamanho: celularPequeno);
      // No celular pequeno o cabeçalho ocupa a tela: rola até os cartões.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tocarVisivel(tester, find.byKey(const Key('marca-nova')).first);
      expect(find.byType(PublicacaoDetalhePage), findsOneWidget);
      // Ações sempre à mão, no rodapé.
      expect(find.byKey(const Key('detalhe-compartilhar')), findsOneWidget);
      expect(find.byKey(const Key('detalhe-salvar')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Texto da publicação'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(PublicacaoDetalhePage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('texto grande (acessibilidade 1,3x) no celular', (
      tester,
    ) async {
      await montarApp(tester, escalaTexto: 1.3);
      for (final aba in abas) {
        await irPara(tester, aba);
        expect(tester.takeException(), isNull, reason: 'aba $aba');
      }
    });

    testWidgets('telas de entrada cabem no celular pequeno', (tester) async {
      await montarApp(tester, conectado: false, tamanho: celularPequeno);
      expect(find.text('Configuração'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('config-conectar')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('estados de carregando, vazio e erro', () {
    testWidgets('carregando: entrada, resumo e busca', (tester) async {
      final repo = FakePjeRepository(atraso: const Duration(milliseconds: 500));
      final sessao = await montarApp(tester, repo: repo, esperar: false);
      expect(find.text('Conectando ao servidor...'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(sessao.etapa, EtapaSessao.pronto);
      expect(
        find.text('Um instante, doutor. Separando o resumo...'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('resumo-frase')), findsOneWidget);

      await irPara(tester, 'Geral');
      await tester.tap(find.text('Usar meus dados'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('botao-buscar-pje')));
      await tester.pump();
      expect(
        find.text('Pesquisando no Diário oficial, patrão...'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    });

    testWidgets('erro no resumo: mensagem e tentar de novo', (tester) async {
      var falhar = true;
      final repo = FakePjeRepository(
        simularErro: (op) => falhar && op == 'resumo' ? erroRede : null,
      );
      await montarApp(tester, repo: repo);
      expect(find.text('Não foi possível carregar'), findsOneWidget);
      expect(
        find.text('Servidor fora do ar ou endereço errado.'),
        findsOneWidget,
      );
      falhar = false;
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('resumo-frase')), findsOneWidget);
      expect(find.text('Não foi possível carregar'), findsNothing);
    });

    testWidgets('chave revogada no meio do uso leva à Configuração', (
      tester,
    ) async {
      var revogada = false;
      final repo = FakePjeRepository(
        simularErro: (op) =>
            revogada && op == 'listarPublicacoes' ? erroChave : null,
      );
      final sessao = await montarApp(tester, repo: repo);
      revogada = true;
      await irPara(tester, 'Buscar');
      await puxarParaAtualizar(tester);
      expect(find.text('Chave de acesso incorreta'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5)); // aviso some
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir Configuração'));
      await tester.pumpAndSettle();
      expect(sessao.etapa, EtapaSessao.configuracao);
      expect(find.text('Chave de acesso'), findsOneWidget);
    });

    testWidgets('erro ao sincronizar aparece como aviso sem quebrar a tela', (
      tester,
    ) async {
      final repo = FakePjeRepository(
        simularErro: (op) => op == 'sincronizar' ? erroLimite : null,
      );
      await montarApp(tester, repo: repo);
      await puxarParaAtualizar(tester);
      expect(
        find.text('O PJe pediu para esperar. Tente em instantes.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('resumo-frase')), findsOneWidget);
    });

    testWidgets('perfil sem publicações: histórico vazio explica o que fazer', (
      tester,
    ) async {
      final repo = FakePjeRepository(comPerfil: false);
      await montarApp(tester, repo: repo);
      await tester.enterText(
        find.byKey(const Key('perfil-nome')),
        'Fulano Sem Publicações',
      );
      await tocarNoFormulario(tester, find.byKey(const Key('perfil-salvar')));
      await irPara(tester, 'Buscar');
      expect(find.text('Ainda não separei nada, chefe'), findsOneWidget);

      expect(find.widgetWithText(FilledButton, 'Atualizar'), findsOneWidget);
    });

    testWidgets('busca ao vivo sem resultados', (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Geral');
      await tester.enterText(
        find.byKey(const Key('busca-principal')),
        'Ninguém Existe',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('botao-buscar-pje')));
      await tester.pumpAndSettle();
      expect(find.text('Nada encontrado no PJe'), findsOneWidget);
    });

    testWidgets('selo de não lidas na navegação acompanha a leitura', (
      tester,
    ) async {
      final sessao = await montarApp(tester);
      final n = sessao.perfil.naoLidas;
      Finder selo(int x) => find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == '$x não lidas',
      );
      expect(selo(n), findsOneWidget);
      await tester.tap(find.byKey(const Key('marca-nova')).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(selo(n - 1), findsOneWidget);
    });
  });

  group('acessibilidade', () {
    for (final (nome, tamanho) in [
      ('celular', celular),
      ('computador', computador),
    ]) {
      testWidgets('alvos de toque e rótulos ($nome)', (tester) async {
        final semantica = tester.ensureSemantics();
        await montarApp(tester, tamanho: tamanho);
        for (final aba in abas) {
          await irPara(tester, aba);
          await expectLater(
            tester,
            meetsGuideline(androidTapTargetGuideline),
            reason: aba,
          );
          await expectLater(
            tester,
            meetsGuideline(labeledTapTargetGuideline),
            reason: aba,
          );
        }
        semantica.dispose();
      });
    }

    testWidgets('contraste de texto (tema claro)', (tester) async {
      final semantica = tester.ensureSemantics();
      await montarApp(tester);
      for (final aba in abas) {
        await irPara(tester, aba);
        await expectLater(
          tester,
          meetsGuideline(textContrastGuideline),
          reason: aba,
        );
      }
      semantica.dispose();
    });
  });
}
