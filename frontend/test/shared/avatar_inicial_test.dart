import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/estagiarios.dart';
import 'package:pje_publicacoes/core/tema.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/shared/widgets/foto_advogado.dart';

void main() {
  test('inicial do nome', () {
    expect(inicialDoNome('  ana souza'), 'A');
    expect(inicialDoNome('Érica'), 'É');
    expect(inicialDoNome(''), '?');
  });

  testWidgets('sem foto, mostra a inicial na cor do estagiário', (
    tester,
  ) async {
    const perfil = Perfil(
      id: 1,
      nome: 'Pedro Gonzalez',
      estagiario: Estagiario(corPrincipal: CorEstagiario.terracota),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: temaClaro(),
        home: const Scaffold(body: FotoAdvogado(perfil)),
      ),
    );
    expect(find.text('P'), findsOneWidget);
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.backgroundColor, CorEstagiario.terracota.cor);
    expect(avatar.foregroundImage, isNull);
  });

  test('a escala do tema usa só três tamanhos', () {
    for (final tema in [temaClaro(), temaEscuro()]) {
      final t = tema.textTheme;
      final tamanhos = {
        for (final s in [
          t.displayLarge,
          t.displayMedium,
          t.displaySmall,
          t.headlineLarge,
          t.headlineMedium,
          t.headlineSmall,
          t.titleLarge,
          t.titleMedium,
          t.titleSmall,
          t.bodyLarge,
          t.bodyMedium,
          t.bodySmall,
          t.labelLarge,
          t.labelMedium,
          t.labelSmall,
        ])
          s!.fontSize,
      };
      expect(tamanhos, {
        TamanhoFonte.titulo,
        TamanhoFonte.corpo,
        TamanhoFonte.apoio,
      });
    }
  });
}
