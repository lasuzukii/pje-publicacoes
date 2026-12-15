import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/formatos.dart';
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

  testWidgets('passar o mouse num dia do calendário mostra o motivo', (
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
    final pub = tester.widget<PublicacaoCard>(comPrazo.first).publicacao;
    await tocarVisivel(tester, comPrazo.first);
    await tocarVisivel(tester, find.byKey(const Key('detalhe-prazo-regra')));
    final venc = contagemDoPrazo(pub, prazoDe(pub)!)!.vencimento;
    final dia = find.byKey(Key('calendario-dia-${dataApi(venc)}'));
    await tester.ensureVisible(dia);
    await tester.pumpAndSettle();

    final motivo = find.textContaining(RegExp(r'\(vencimento|: vencimento'));
    expect(motivo, findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(dia));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    // aparece sem tocar: nada escolhido na barra de baixo
    expect(find.byKey(const Key('calendario-dia-escolhido')), findsNothing);
    expect(motivo, findsOneWidget);
  });

  testWidgets(
    'no calendário toca numa data, define como prazo, confirma e desfaz',
    (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Publicações');
      final comPrazo = find.byWidgetPredicate(
        (w) =>
            w is PublicacaoCard &&
            w.publicacao.salva &&
            prazoDe(w.publicacao) != null &&
            !prazoDe(w.publicacao)!.audiencia &&
            contagemDoPrazo(w.publicacao, prazoDe(w.publicacao)!) != null &&
            !prazoDe(w.publicacao)!.editada,
      );
      expect(comPrazo, findsWidgets);
      final pub = tester.widget<PublicacaoCard>(comPrazo.first).publicacao;
      await tocarVisivel(tester, comPrazo.first);
      // não existe mais "Editar data final": tudo é no calendário
      expect(find.byKey(const Key('detalhe-prazo-editar')), findsNothing);
      expect(find.byKey(const Key('bolinha-confirmado')), findsNothing);

      await tocarVisivel(tester, find.byKey(const Key('detalhe-prazo-regra')));
      final calculada = contagemDoPrazo(pub, prazoDe(pub)!)!.vencimento;
      final nova = calculada.add(const Duration(days: 1));
      await tocarVisivel(
        tester,
        find.byKey(Key('calendario-dia-${dataApi(nova)}')),
      );
      expect(find.byKey(const Key('calendario-dia-escolhido')), findsOneWidget);
      await tocarVisivel(
        tester,
        find.byKey(const Key('calendario-definir-prazo')),
      );
      expect(find.textContaining('definido por você'), findsWidgets);
      await tester.tap(find.byKey(const Key('calendario-prazo-fechar')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('detalhe-prazo-data'))).data,
        contains('definido por você'),
      );

      // segurar o dedo mostra quem definiu e quando
      await tester.longPress(find.byKey(const Key('detalhe-prazo-data')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Prazo definido por você em'), findsWidgets);
      await tester.pumpAndSettle(const Duration(seconds: 3));

      // confirmar: bolinha verde no detalhe e no cartão da lista
      await tocarVisivel(tester, find.byKey(const Key('prazo-confirmar')));
      expect(find.byKey(const Key('detalhe-prazo-confirmado')), findsOneWidget);
      expect(find.byKey(const Key('bolinha-confirmado')), findsWidgets);

      // desfazer
      await tocarVisivel(tester, find.byKey(const Key('prazo-desconfirmar')));
      expect(find.byKey(const Key('detalhe-prazo-confirmado')), findsNothing);
      expect(find.byKey(const Key('prazo-confirmar')), findsOneWidget);

      // voltar para a calculada pelo calendário
      await tocarVisivel(tester, find.byKey(const Key('detalhe-prazo-regra')));
      await tocarVisivel(
        tester,
        find.byKey(const Key('calendario-voltar-calculada')),
      );
      expect(find.textContaining('definido por você'), findsNothing);
    },
  );

  testWidgets('prazo confirmado mostra a bolinha verde no cartão', (
    tester,
  ) async {
    await montarApp(tester);
    await irPara(tester, 'Publicações');
    final comPrazo = find.byWidgetPredicate(
      (w) =>
          w is PublicacaoCard &&
          w.publicacao.salva &&
          prazoDe(w.publicacao) != null &&
          !prazoDe(w.publicacao)!.audiencia,
    );
    await tocarVisivel(tester, comPrazo.first);
    await tocarVisivel(tester, find.byKey(const Key('prazo-confirmar')));
    // celular: volta para a lista
    final voltar = find.byTooltip('Voltar');
    if (voltar.evaluate().isNotEmpty) {
      await tester.tap(voltar.first);
      await tester.pumpAndSettle();
    }
    expect(
      find.descendant(
        of: find.byType(PublicacaoCard),
        matching: find.byKey(const Key('bolinha-confirmado')),
      ),
      findsOneWidget,
    );
  });
}
