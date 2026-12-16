import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pje_publicacoes/core/config_store.dart';
import 'package:pje_publicacoes/core/prazo_para.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/sessao/sessao_controller.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pje_publicacoes/features/publicacoes/prazo_para_painel.dart';
import 'package:pje_publicacoes/shared/widgets/publicacao_card.dart';

import '../helpers.dart';

/// "Para quem é o prazo": cartão e detalhe da publicação.
void main() {
  setUpAll(prepararFormatos);
  maisDeTres();

  testWidgets('cartão sem prazo nem audiência não mostra "Para quem"', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final sessao = SessaoController(
      config: ConfigStore(await SharedPreferences.getInstance()),
      criarRepositorio: (_, _) => FakePjeRepository(),
      criarDemo: FakePjeRepository.new,
    );
    final p = Publicacao(
      id: 1,
      dataDisponibilizacao: DateTime(2026, 12, 14),
      texto: 'Junte-se a petição aos autos. Intime-se.',
      destinatarios: const [Destinatario(nome: 'João da Silva', polo: 'A')],
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<SessaoController>.value(
        value: sessao,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PublicacaoCard(publicacao: p, aoTocar: () {}),
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('cartao-prazo-para')), findsNothing);
    expect(find.textContaining('Para:'), findsNothing);
  });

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
      findsNothing,
    );
  });
}

/// Mais de 3 partes: mostra 3 e o resto abre ao tocar.
PrazoPara _cinco() => PrazoPara(
  partes: [
    for (final n in ['Ana', 'Bia', 'Caio', 'Davi', 'Eva'])
      ParteIntimada(nome: n, polo: 'P', papel: 'Réu'),
  ],
);

Future<void> _montar(WidgetTester tester, Widget filho) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: filho)),
  ),
);

void maisDeTres() {
  testWidgets('cartão: 3 partes e "+2"; tocar mostra todas', (tester) async {
    await _montar(tester, ParaQuemCartao(_cinco()));
    expect(find.text('Para: Ana (réu), Bia (réu), Caio (réu)'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cartao-prazo-para-mais')));
    await tester.pump();
    expect(
      find.text(
        'Para: Ana (réu), Bia (réu), Caio (réu), Davi (réu), Eva (réu)',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('ver menos'));
    await tester.pump();
    expect(find.text('+2'), findsOneWidget);
  });

  testWidgets('detalhe: 3 partes e "Ver todas"', (tester) async {
    await _montar(tester, PrazoParaPainel(_cinco()));
    expect(find.text('Caio'), findsOneWidget);
    expect(find.text('Davi'), findsNothing);
    await tester.tap(find.text('Ver todas (+2)'));
    await tester.pump();
    expect(find.text('Davi'), findsOneWidget);
    expect(find.text('Eva'), findsOneWidget);
    expect(find.text('Ver menos'), findsOneWidget);
  });

  testWidgets('até 3 partes: sem botão de expandir', (tester) async {
    await _montar(
      tester,
      const ParaQuemCartao(
        PrazoPara(
          partes: [ParteIntimada(nome: 'Ana', polo: 'A', papel: 'Autor')],
        ),
      ),
    );
    expect(find.text('Para: Ana (autor)'), findsOneWidget);
    expect(find.byKey(const Key('cartao-prazo-para-mais')), findsNothing);
  });

  testWidgets('sem saber de quem é: diz isso e mostra as intimadas ao tocar', (
    tester,
  ) async {
    const info = PrazoPara(
      origem: OrigemPara.indefinido,
      partes: [
        ParteIntimada(nome: 'Ana', polo: 'A', papel: 'Autor'),
        ParteIntimada(nome: 'Banco X', polo: 'P', papel: 'Réu'),
      ],
    );
    await _montar(tester, const ParaQuemCartao(info));
    expect(
      find.text('Para: o texto não diz qual parte deve agir'),
      findsOneWidget,
    );
    await tester.tap(find.text('ver as 2 intimadas'));
    await tester.pump();
    expect(find.text('Intimadas: Ana (autor), Banco X (réu)'), findsOneWidget);

    await _montar(tester, const PrazoParaPainel(info));
    expect(find.text('Não dá para saber pelo texto'), findsOneWidget);
    expect(find.text('Banco X'), findsOneWidget);
  });

  testWidgets('detalhe mostra o trecho do texto que diz quem age', (
    tester,
  ) async {
    await _montar(
      tester,
      const PrazoParaPainel(
        PrazoPara(
          origem: OrigemPara.texto,
          trecho: 'Manifeste-se a ré em 5 dias',
          partes: [ParteIntimada(nome: 'Banco X', polo: 'P', papel: 'Réu')],
        ),
      ),
    );
    expect(
      find.text('Pelo texto: “Manifeste-se a ré em 5 dias”.'),
      findsOneWidget,
    );
  });
}
