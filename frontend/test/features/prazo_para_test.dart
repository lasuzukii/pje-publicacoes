import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers.dart';

/// "Para quem é o prazo": cartão e detalhe da publicação.
void main() {
  setUpAll(prepararFormatos);

  testWidgets('cartão com prazo diz para quem é e o detalhe mostra as partes', (
    tester,
  ) async {
    await montarApp(tester);
    final linha = find.byKey(const Key('cartao-prazo-para'));
    expect(linha, findsWidgets);
    expect(tester.widget<Text>(linha.first).data, startsWith('Para: '));
    await tocarVisivel(tester, linha.first);
    await tester.pumpAndSettle();
    final painel = find.byKey(const Key('detalhe-prazo-para'));
    expect(painel, findsOneWidget);
    expect(
      find.descendant(of: painel, matching: find.text('Para quem é')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: painel,
        matching: find.byKey(const Key('detalhe-advogados-intimados')),
      ),
      findsOneWidget,
    );
  });
}
