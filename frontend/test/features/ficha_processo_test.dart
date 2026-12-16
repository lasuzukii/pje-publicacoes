// Ficha do processo no detalhe da publicação: faixas e "Editar situação".
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/erros.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/shared/widgets/publicacao_card.dart';

import '../helpers.dart';

void main() {
  setUpAll(prepararFormatos);

  Future<(FakePjeRepository, String)> abrirDetalhe(
    WidgetTester tester, {
    Size? tamanho,
  }) async {
    final repo = FakePjeRepository();
    await salvarExemplos(repo);
    await montarApp(tester, repo: repo, tamanho: tamanho ?? celular);
    await irPara(tester, 'Salvas');
    await tester.tap(find.text('Todas as salvas'));
    await tester.pumpAndSettle();
    final card = tester.widget<PublicacaoCard>(
      find.byType(PublicacaoCard).first,
    );
    await tester.tap(find.byType(PublicacaoCard).first);
    await tester.pumpAndSettle();
    return (repo, card.publicacao.numeroProcesso);
  }

  for (final (nome, tamanho) in [
    ('celular', celular),
    ('computador', computador),
  ]) {
    testWidgets('ficha com faixas e situação editável no $nome', (
      tester,
    ) async {
      final (repo, numero) = await abrirDetalhe(tester, tamanho: tamanho);
      final ficha = find.byKey(const Key('ficha-processo'));
      await tester.scrollUntilVisible(
        find.byKey(const Key('ficha-situacao')),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(ficha, findsOneWidget);
      for (final t in [
        'IDENTIFICAÇÃO',
        'CLASSIFICAÇÃO',
        'ONDE ESTÁ',
        'SITUAÇÃO',
      ]) {
        expect(
          find.descendant(of: ficha, matching: find.text(t)),
          findsOneWidget,
          reason: t,
        );
      }
      expect(find.text('Mais detalhes'), findsNothing);
      expect(find.text('+ Definir'), findsNWidgets(4));

      final editar = find.byKey(const Key('ficha-editar-situacao'));
      await tester.scrollUntilVisible(
        editar,
        -100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(editar);
      await tester.pumpAndSettle();
      expect(find.text('Situação do processo'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Ativo'));
      await tester.pump();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Aguardando citação'));
      await tester.pump();
      final salvar = find.byKey(const Key('situacao-salvar'));
      await tester.ensureVisible(salvar);
      await tester.tap(salvar);
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: ficha, matching: find.text('Ativo')),
        findsOneWidget,
      );
      expect(find.text('Aguardando citação'), findsOneWidget);
      expect(find.text('+ Definir'), findsNWidgets(2));
      expect(find.textContaining('Situação definida'), findsOneWidget);
      expect(
        (await repo.situacaoDoProcesso(1, numero)).fase,
        'Aguardando citação',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('dados do DataJud entram na ficha', (tester) async {
    await abrirDetalhe(tester, tamanho: computador);
    final ficha = find.byKey(const Key('ficha-processo'));
    await tester.scrollUntilVisible(
      find.byKey(const Key('ficha-andamentos-todos')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    for (final t in ['Distribuição', 'Segurança', 'Assuntos', 'Sistema']) {
      expect(
        find.descendant(of: ficha, matching: find.text(t)),
        findsOneWidget,
        reason: t,
      );
    }
    expect(find.text('ÚLTIMOS ANDAMENTOS'), findsOneWidget);
    expect(find.textContaining('DataJud (CNJ), consultado em'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ficha-andamentos-todos')));
    await tester.pumpAndSettle();
    expect(find.text('Andamentos do processo'), findsOneWidget);
    expect(find.text('Distribuição (sorteio)'), findsWidgets);
  });

  testWidgets('DataJud lento: mostra "Consultando" e pergunta de novo', (
    tester,
  ) async {
    final repo = FakePjeRepository()..datajudRespostasBuscando = 1;
    await salvarExemplos(repo);
    await montarApp(tester, repo: repo, tamanho: computador);
    await irPara(tester, 'Salvas');
    await tester.tap(find.text('Todas as salvas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PublicacaoCard).first);
    // Sem pumpAndSettle: o "Consultando" gira até a resposta.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(
      find.byKey(const Key('ficha-datajud-consultando'), skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Distribuição', skipOffstage: false), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('ficha-datajud-consultando'), skipOffstage: false),
      findsNothing,
    );
    expect(find.text('Distribuição', skipOffstage: false), findsOneWidget);
    expect(repo.chamadas['processoNoDatajud'], 2);
  });

  testWidgets('falha do DataJud não aparece e não impede a ficha', (
    tester,
  ) async {
    final repo = FakePjeRepository()
      ..simularErro = (op) => op == 'processoNoDatajud'
          ? const ApiException(
              'erro_interno',
              'DataJud fora do ar',
              status: 500,
            )
          : null;
    await salvarExemplos(repo);
    await montarApp(tester, repo: repo, tamanho: computador);
    await irPara(tester, 'Salvas');
    await tester.tap(find.text('Todas as salvas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PublicacaoCard).first);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('ficha-processo'), skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Distribuição', skipOffstage: false), findsNothing);
    expect(
      find.byKey(const Key('ficha-datajud-consultando'), skipOffstage: false),
      findsNothing,
    );
  });
}
