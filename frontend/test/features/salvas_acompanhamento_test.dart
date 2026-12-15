// Salvas em três abas: Pastas, Processos e Clientes acompanhados.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/publicacoes/publicacao_detalhe_page.dart';
import 'package:pje_publicacoes/features/salvas/lista_filtrada_page.dart';
import 'package:pje_publicacoes/shared/widgets/publicacao_card.dart';

import '../helpers.dart';

void main() {
  setUpAll(prepararFormatos);

  Future<FakePjeRepository> abrirSalvas(WidgetTester tester) async {
    final repo = FakePjeRepository();
    await salvarExemplos(repo);
    await montarApp(tester, repo: repo);
    await irPara(tester, 'Salvas');
    return repo;
  }

  Future<void> abrirAba(WidgetTester tester, String chave) async {
    await tester.tap(find.byKey(Key(chave)));
    await tester.pumpAndSettle();
  }

  testWidgets('três abas, cada uma com o seu botão', (tester) async {
    await abrirSalvas(tester);
    expect(find.text('Pastas'), findsWidgets);
    expect(find.text('Todas as salvas'), findsOneWidget);
    expect(find.text('Nova pasta'), findsOneWidget);
    await abrirAba(tester, 'aba-processos');
    expect(find.text('Nenhum processo acompanhado ainda.'), findsOneWidget);
    expect(find.text('Acompanhar processo'), findsOneWidget);
    await abrirAba(tester, 'aba-clientes');
    expect(find.text('Nenhum cliente acompanhado ainda.'), findsOneWidget);
    expect(find.text('Acompanhar cliente'), findsOneWidget);
  });

  testWidgets('no computador as três aparecem lado a lado, sem abas', (
    tester,
  ) async {
    final repo = FakePjeRepository();
    await salvarExemplos(repo);
    await montarApp(tester, repo: repo, tamanho: computador);
    await irPara(tester, 'Salvas');
    expect(find.byKey(const Key('aba-processos')), findsNothing);
    expect(find.byKey(const Key('salvas-aba-pastas')), findsOneWidget);
    expect(find.byKey(const Key('salvas-aba-processos')), findsOneWidget);
    expect(find.byKey(const Key('salvas-aba-clientes')), findsOneWidget);
    expect(find.text('Todas as salvas'), findsOneWidget);
    expect(find.text('Nenhum processo acompanhado ainda.'), findsOneWidget);
    expect(find.text('Nenhum cliente acompanhado ainda.'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(find.byKey(const Key('salvas-novo-processo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('numero-processo')), findsOneWidget);
  });

  testWidgets('acompanhar processo na publicação junta tudo em Processos', (
    tester,
  ) async {
    final repo = await abrirSalvas(tester);
    await tester.tap(find.text('Todas as salvas'));
    await tester.pumpAndSettle();
    final pub = cartoes(tester).first;
    await tester.tap(find.byType(PublicacaoCard).first);
    await tester.pumpAndSettle();
    expect(find.byType(PublicacaoDetalhePage), findsOneWidget);
    // o botão fica abaixo do quadro "Para quem é o prazo": rola até ele
    final botao = find.byKey(const Key('detalhe-acompanhar-processo'));
    await tester.scrollUntilVisible(
      botao,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Acompanhar processo'), findsOneWidget);
    await tester.tap(botao);
    await tester.pumpAndSettle();
    expect(find.textContaining('Acompanhando, chefe.'), findsOneWidget);
    expect(find.text('Acompanhando · em Salvas > Processos'), findsOneWidget);
    expect(
      (await repo.listarProcessos(1)).single.numeroProcesso,
      pub.numeroProcesso,
    );

    // ao lado do "copiar", um botão leva ao processo com suas publicações
    final ir = find.byKey(const Key('detalhe-abrir-processo'));
    expect(ir, findsOneWidget);
    await tester.ensureVisible(ir);
    await tester.pumpAndSettle();
    await tester.tap(ir);
    await tester.pumpAndSettle();
    expect(find.byType(ListaFiltradaPage), findsOneWidget);
    expect(find.text('Processo ${pub.processo}'), findsOneWidget);
    expect(find.byType(PublicacaoCard), findsWidgets);
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    await abrirAba(tester, 'aba-processos');
    expect(find.text('Processos (1)'), findsOneWidget);
    await tester.tap(find.text(pub.processo));
    await tester.pumpAndSettle();
    expect(find.byType(ListaFiltradaPage), findsOneWidget);
    expect(cartoes(tester), isNotEmpty);
    expect(
      cartoes(tester).every((p) => p.numeroProcesso == pub.numeroProcesso),
      isTrue,
    );
  });

  testWidgets('seção Cliente: acompanhar a parte manda para Clientes', (
    tester,
  ) async {
    final repo = await abrirSalvas(tester);
    await tester.tap(find.text('Todas as salvas'));
    await tester.pumpAndSettle();
    final parte = cartoes(tester).first.destinatarios.first.nome;
    await tester.tap(find.byType(PublicacaoCard).first);
    await tester.pumpAndSettle();
    final secao = find.byKey(const Key('secao-cliente'));
    await tester.scrollUntilVisible(
      secao,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('detalhe-dados')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tocarVisivel(tester, secao);
    expect(find.textContaining('Quem é o seu cliente aqui?'), findsOneWidget);
    await tocarVisivel(
      tester,
      find.byKey(ValueKey('acompanhar-cliente-$parte')),
    );
    final clientes = await repo.listarClientes(1);
    expect(clientes, hasLength(1));
    expect(clientes.single.processos, isNotEmpty);
    expect(find.textContaining('Cliente: '), findsOneWidget);
    // A seção continua aberta depois de acompanhar.
    expect(
      find.byKey(ValueKey('cliente-acompanhado-${clientes.single.id}')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    await abrirAba(tester, 'aba-clientes');
    expect(find.text(clientes.single.nome), findsOneWidget);
    await tester.tap(find.text(clientes.single.nome));
    await tester.pumpAndSettle();
    expect(find.text('Todas as publicações do cliente'), findsOneWidget);
    // Acompanhar um processo do cliente pela própria aba.
    await tester.tap(find.byTooltip('Acompanhar processo').first);
    await tester.pumpAndSettle();
    expect(await repo.listarProcessos(1), hasLength(1));
    // O cliente continua aberto na aba.
    expect(find.text('Todas as publicações do cliente'), findsOneWidget);
  });

  testWidgets('número de processo inválido mostra o erro', (tester) async {
    await abrirSalvas(tester);
    await abrirAba(tester, 'aba-processos');
    await tester.tap(find.byKey(const Key('salvas-novo-processo')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('numero-processo')), '123');
    await tester.tap(find.widgetWithText(FilledButton, 'Acompanhar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Número do processo inválido'), findsOneWidget);
  });
}
