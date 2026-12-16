import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/shared/widgets/lista_com_busca.dart';

void main() {
  group('combinaBusca', () {
    test('sem acento, maiúscula ou ordem das palavras', () {
      expect(combinaBusca('jose silva', ['JOSÉ DA SILVA']), isTrue);
      expect(combinaBusca('silva maria', ['José da Silva']), isFalse);
      expect(combinaBusca('', ['qualquer']), isTrue);
    });

    test('número do processo com ou sem pontuação', () {
      const n = '0001234-56.2026.8.26.0100';
      expect(combinaBusca('00012345620', [n]), isTrue);
      expect(combinaBusca('1234-56.2026', ['00012345620268260100']), isTrue);
      expect(combinaBusca('9999', [n]), isFalse);
    });
  });

  Future<void> montar(
    WidgetTester tester, {
    int quantos = 35,
    double altura = 100,
  }) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final itens = [for (var i = 1; i <= quantos; i++) 'Cliente $i'];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Text('cabeçalho da página'),
              Expanded(
                child: ListaComBusca<String>(
                  chaveCampo: const Key('campo'),
                  itens: itens,
                  textos: (x) => [x],
                  dica: 'Buscar cliente',
                  construir: (_, x) => SizedBox(
                    height: altura,
                    child: Text(x, key: ValueKey(x)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('mostra 10 por vez e mais 10 ao rolar a lista', (tester) async {
    await montar(tester);
    expect(find.byKey(const Key('campo')), findsOneWidget);
    Finder item(int n) =>
        find.byKey(ValueKey('Cliente $n'), skipOffstage: false);
    expect(item(11), findsNothing);
    // Rola até o fim dos 10 primeiros: aparecem mais 10, e só 10.
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Cliente 11')), findsOneWidget);
    expect(item(21), findsNothing);
    // A página de trás não rolou.
    expect(find.text('cabeçalho da página'), findsOneWidget);
  });

  testWidgets('itens baixos: botão "Mostrar mais 10"', (tester) async {
    await montar(tester, altura: 30);
    expect(find.text('Mostrando 10 de 35'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lista-mostrar-mais')));
    await tester.pumpAndSettle();
    expect(find.text('Mostrando 20 de 35'), findsOneWidget);
  });

  testWidgets('filtra a cada letra e volta aos 10 primeiros', (tester) async {
    await montar(tester);
    await tester.enterText(find.byKey(const Key('campo')), 'cliente 3');
    await tester.pump();
    expect(find.byKey(const ValueKey('Cliente 3')), findsOneWidget);
    expect(find.byKey(const ValueKey('Cliente 30')), findsOneWidget);
    expect(find.byKey(const ValueKey('Cliente 1')), findsNothing);
    expect(find.byKey(const Key('lista-mostrar-mais')), findsNothing);

    await tester.enterText(find.byKey(const Key('campo')), 'cliente 3x');
    await tester.pump();
    expect(find.byKey(const Key('lista-nada-na-busca')), findsOneWidget);
  });

  testWidgets('com poucos itens não mostra o campo', (tester) async {
    await montar(tester, quantos: 4);
    expect(find.byKey(const Key('campo')), findsNothing);
    expect(find.byKey(const Key('lista-mostrar-mais')), findsNothing);
  });

  group('ListaInternaComBusca', () {
    Future<ScrollController> montarInterna(
      WidgetTester tester,
      int quantos,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final pagina = ScrollController();
      addTearDown(pagina.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              controller: pagina,
              children: [
                const SizedBox(height: 100, child: Text('cliente')),
                ListaInternaComBusca<String>(
                  chaveCampo: const Key('campo-interno'),
                  chaveLista: const Key('lista-interna'),
                  itens: [for (var i = 1; i <= quantos; i++) 'Processo $i'],
                  textos: (x) => [x],
                  dica: 'Buscar processo',
                  construir: (_, x) =>
                      SizedBox(height: 60, child: Text(x, key: ValueKey(x))),
                ),
                const SizedBox(height: 1500, child: Text('resto da página')),
              ],
            ),
          ),
        ),
      );
      return pagina;
    }

    Finder item(int n) =>
        find.byKey(ValueKey('Processo $n'), skipOffstage: false);

    testWidgets('com poucos itens mostra todos, sem campo', (tester) async {
      await montarInterna(tester, 8);
      expect(find.byKey(const Key('campo-interno')), findsNothing);
      expect(item(8), findsOneWidget);
    });

    testWidgets('com muitos: 10 por vez, rolagem própria e busca', (
      tester,
    ) async {
      final pagina = await montarInterna(tester, 40);
      expect(find.byKey(const Key('campo-interno')), findsOneWidget);
      expect(item(10), findsOneWidget);
      expect(item(11), findsNothing);

      // Rolar dentro da caixa não rola a página.
      await tester.drag(
        find.byKey(const Key('lista-interna')),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(pagina.offset, 0);
      expect(item(11), findsOneWidget);

      // A busca filtra a cada letra.
      await tester.enterText(find.byKey(const Key('campo-interno')), '3');
      await tester.pumpAndSettle();
      expect(item(3), findsOneWidget);
      expect(item(30), findsOneWidget);
      expect(item(2), findsNothing);
      await tester.enterText(find.byKey(const Key('campo-interno')), 'xyz');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('lista-nada-na-busca')), findsOneWidget);
      // Com busca ativa e nada achado, o campo continua lá.
      expect(find.byKey(const Key('campo-interno')), findsOneWidget);
    });
  });
}
