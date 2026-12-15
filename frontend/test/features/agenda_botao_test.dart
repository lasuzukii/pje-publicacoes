import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/prazos.dart';
import 'package:pje_publicacoes/shared/widgets/publicacao_card.dart';

import '../helpers.dart';

void main() {
  setUpAll(prepararFormatos);

  testWidgets('detalhe com prazo mostra "Adicionar ao Google Agenda"', (
    tester,
  ) async {
    await montarApp(tester);
    await irPara(tester, 'Publicações');
    final comPrazo = find.byWidgetPredicate(
      (w) => w is PublicacaoCard && prazoDe(w.publicacao) != null,
    );
    expect(comPrazo, findsWidgets);
    await tocarVisivel(tester, comPrazo.first);
    final botao = find.byKey(const Key('detalhe-prazo-agenda'));
    expect(botao, findsOneWidget);
    expect(find.text('Adicionar ao Google Agenda'), findsOneWidget);
  });

  testWidgets('"Como contei" abre o calendário da contagem por cima', (
    tester,
  ) async {
    await montarApp(tester);
    await irPara(tester, 'Publicações');
    final comPrazo = find.byWidgetPredicate(
      (w) =>
          w is PublicacaoCard &&
          prazoDe(w.publicacao) != null &&
          contagemDoPrazo(w.publicacao, prazoDe(w.publicacao)!) != null &&
          !prazoDe(w.publicacao)!.editada,
    );
    expect(comPrazo, findsWidgets);
    await tocarVisivel(tester, comPrazo.first);
    final comoContei = find.byKey(const Key('detalhe-prazo-regra'));
    expect(comoContei, findsOneWidget);
    await tocarVisivel(tester, comoContei);
    expect(find.byKey(const Key('calendario-prazo')), findsOneWidget);
    expect(find.text('Como contei'), findsOneWidget);
    expect(find.textContaining('Vence em'), findsWidgets);
    await tester.tap(find.byKey(const Key('calendario-prazo-fechar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calendario-prazo')), findsNothing);
  });
}
