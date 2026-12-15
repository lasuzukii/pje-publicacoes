// Botão "Atualizar" das Últimas 24h: lê o Diário desde o último aviso e
// mostra a hora da última leitura.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/resumo/resumo_page.dart';

import '../helpers.dart';

void main() {
  setUpAll(prepararFormatos);

  test('texto da hora da última leitura', () {
    final agora = DateTime(2026, 12, 15, 10);
    expect(
      textoAtualizado(DateTime(2026, 12, 15, 9, 5), agora: agora),
      'Atualizado às 09:05',
    );
    expect(
      textoAtualizado(DateTime(2026, 12, 14, 22, 10), agora: agora),
      'Atualizado ontem às 22:10',
    );
    expect(
      textoAtualizado(DateTime(2026, 12, 10, 8), agora: agora),
      'Atualizado em 10/12/2026 às 08:00',
    );
    expect(textoAtualizado(null), 'Ainda não li o Diário para você');
    expect(
      textoDesdeAviso(DateTime(2026, 12, 14, 7), agora: agora),
      'Atualizar lê o Diário desde o último aviso (ontem às 07:00).',
    );
  });

  testWidgets('Atualizar lê o Diário desde o aviso e mostra a hora', (
    tester,
  ) async {
    final repo = FakePjeRepository();
    await montarApp(tester, repo: repo);
    expect(find.textContaining('Atualizar lê o Diário'), findsOneWidget);
    await tester.tap(find.byKey(const Key('resumo-atualizar-diario')));
    await tester.pumpAndSettle();
    expect(repo.chamadas['sincronizar'], 1);
    final agora = DateTime.now();
    final hh = agora.hour.toString().padLeft(2, '0');
    expect(find.textContaining('Atualizado às $hh:'), findsOneWidget);
  });
}
