// Modo offline, aba Salvas (pastas) e e-mail de teste.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/armazenamento_local.dart';
import 'package:pje_publicacoes/core/erros.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/perfil/perfil_page.dart';
import 'package:pje_publicacoes/features/publicacoes/publicacao_detalhe_page.dart';
import 'package:pje_publicacoes/features/salvas/lista_filtrada_page.dart';

import '../helpers.dart';

void main() {
  setUpAll(prepararFormatos);

  group('offline', () {
    late bool semRede;
    late FakePjeRepository repo;

    Future<void> montar(WidgetTester tester, {Size tamanho = celular}) async {
      semRede = false;
      repo = FakePjeRepository(simularErro: (_) => semRede ? erroRede : null);
      await montarApp(
        tester,
        repo: repo,
        armazenamento: ArmazenamentoMemoria(),
        tamanho: tamanho,
      );
      await tester.pumpAndSettle();
    }

    Future<void> cairRede(WidgetTester tester) async {
      semRede = true;
      // Qualquer chamada detecta a falta de rede; aqui, puxar para atualizar a lista.
      await irPara(tester, 'Buscar');
      await tester.enterText(
        find.byKey(const Key('campo-busca-historico')),
        'tutela',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }

    testWidgets('sem rede: aviso e busca local', (tester) async {
      await montar(tester);
      await cairRede(tester);
      expect(find.byKey(const Key('faixa-offline')), findsOneWidget);
      expect(find.textContaining('Sem internet · dados de'), findsOneWidget);
      // Busca local funcionou.
      expect(
        cartoes(tester).every((p) => p.texto.contains('tutela de urgência')),
        isTrue,
      );
      expect(cartoes(tester), isNotEmpty);
      // Busca ao vivo explica que precisa de internet.
      await irPara(tester, 'Geral');
      expect(find.text('A busca geral precisa de internet'), findsOneWidget);
      expect(find.byKey(const Key('botao-buscar-pje')), findsNothing);
    });

    testWidgets('marcar lida offline entra na fila e é enviada na volta', (
      tester,
    ) async {
      await montar(tester);
      await cairRede(tester);
      await irPara(tester, 'Hoje');
      final antes = repo.chamadas['atualizarPublicacao'] ?? 0;
      await tocarVisivel(tester, find.byKey(const Key('marca-nova')).first);
      expect(find.byType(PublicacaoDetalhePage), findsOneWidget);
      expect(find.text('Lida'), findsOneWidget);
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 alteração na fila'), findsOneWidget);

      semRede = false;
      await tester.tap(find.text('Tentar').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('faixa-offline')), findsNothing);
      expect(find.text('Conexão de volta. Dados atualizados.'), findsOneWidget);
      expect(repo.chamadas['atualizarPublicacao']! > antes, isTrue);
    });

    testWidgets('abre sem rede com os dados guardados da última vez', (
      tester,
    ) async {
      final disco = ArmazenamentoMemoria();
      var semRede2 = false;
      final r = FakePjeRepository(
        simularErro: (_) => semRede2 ? erroRede : null,
      );
      await montarApp(tester, repo: r, armazenamento: disco);
      await tester.pumpAndSettle();
      // "Fecha" e abre de novo, agora sem rede.
      semRede2 = true;
      await tester.pumpWidget(const SizedBox());
      final sessao = await montarApp(tester, repo: r, armazenamento: disco);
      expect(sessao.offline, isTrue);
      expect(find.byKey(const Key('resumo-frase')), findsOneWidget);
      expect(find.byKey(const Key('faixa-offline')), findsOneWidget);
    });
  });

  group('Salvas e pastas', () {
    testWidgets('lista pastas com contagem, cria pasta e abre uma pasta', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      await salvarExemplos(repo);
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Salvas');
      expect(find.text('Todas as salvas'), findsOneWidget);
      expect(find.text('Sem pasta'), findsOneWidget);
      expect(find.text('Audiência'), findsOneWidget);
      expect(find.text('Citação'), findsOneWidget);

      await tester.tap(find.text('Nova pasta'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('nome-pasta')),
        'Cliente Silva',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
      await tester.pumpAndSettle();
      expect(find.text('Cliente Silva'), findsOneWidget);

      await tester.tap(find.text('Audiência'));
      await tester.pumpAndSettle();
      expect(find.byType(ListaFiltradaPage), findsOneWidget);
      expect(cartoes(tester), isNotEmpty);
      expect(
        cartoes(tester).every((p) => p.texto.contains('audiência')),
        isTrue,
      );
    });

    testWidgets('nome de pasta repetido mostra o erro', (tester) async {
      final repo = FakePjeRepository();
      await salvarExemplos(repo);
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Salvas');
      await tester.tap(find.text('Nova pasta'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('nome-pasta')), 'audiencia');
      await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
      await tester.pumpAndSettle();
      expect(find.text('Já existe uma pasta com esse nome.'), findsOneWidget);
    });

    testWidgets('apagar pasta mantém as publicações salvas', (tester) async {
      final repo = FakePjeRepository();
      await salvarExemplos(repo);
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Salvas');
      final antes = (await repo.listarPublicacoes(
        1,
        const FiltroPublicacoes(somenteFavoritas: true),
      )).total;
      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('Audiência'),
            matching: find.byType(ListTile),
          ),
          matching: find.byTooltip('Opções da pasta'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apagar pasta'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Apagar'));
      await tester.pumpAndSettle();
      expect(find.text('Audiência'), findsNothing);
      expect(
        (await repo.listarPublicacoes(
          1,
          const FiltroPublicacoes(somenteFavoritas: true),
        )).total,
        antes,
      );
    });

    testWidgets('tirar das salvas pelo marcador do cartão', (tester) async {
      final repo = FakePjeRepository();
      await salvarExemplos(repo);
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Salvas');
      await tester.tap(find.text('Todas as salvas'));
      await tester.pumpAndSettle();
      final antes = (await repo.listarPublicacoes(
        1,
        const FiltroPublicacoes(somenteFavoritas: true),
      )).total;
      await tester.tap(find.byTooltip('Salva (alterar pastas)').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Salva'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('salvar-concluir')));
      await tester.pumpAndSettle();
      expect(
        (await repo.listarPublicacoes(
          1,
          const FiltroPublicacoes(somenteFavoritas: true),
        )).total,
        antes - 1,
      );
    });
  });

  testWidgets('e-mail de teste no perfil', (tester) async {
    final repo = FakePjeRepository();
    await montarApp(tester, repo: repo);
    await irPara(tester, 'Perfil');
    await tocarVisivel(
      tester,
      find.text('Enviar e-mail de teste'),
      pagina: PerfilPage,
    );
    expect(repo.emailsDeTeste, ['maria@exemplo.com']);
    expect(find.textContaining('E-mail de teste enviado'), findsOneWidget);
  });

  testWidgets('falha de SMTP mostra a mensagem do servidor', (tester) async {
    final repo = FakePjeRepository(
      simularErro: (op) => op == 'enviarEmailTeste'
          ? const ApiException(
              'email_falhou',
              'O servidor de e-mail recusou a senha.',
              status: 502,
            )
          : null,
    );
    await montarApp(tester, repo: repo);
    await irPara(tester, 'Perfil');
    await tocarVisivel(
      tester,
      find.text('Enviar e-mail de teste'),
      pagina: PerfilPage,
    );
    expect(find.text('O servidor de e-mail recusou a senha.'), findsOneWidget);
  });
}
