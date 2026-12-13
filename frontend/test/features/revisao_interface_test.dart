import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/voz.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';
import 'package:pje_publicacoes/data/models/respostas.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/publicacoes/publicacao_detalhe_page.dart';
import 'package:pje_publicacoes/features/resumo/resumo_page.dart';
import 'package:pje_publicacoes/shared/lista_paginada.dart';

import '../helpers.dart';

/// Pontos da revisão de interface de 11/12/2026.
void main() {
  setUpAll(prepararFormatos);
  tearDown(() => Voz.tratamento = Tratamento.doutor);

  group('modelos', () {
    test('OAB com a UF no mesmo campo', () {
      expect(separarOab('123456/SP'), ('123456', 'SP'));
      expect(separarOab(' 123456 sp '), ('123456', 'SP'));
      expect(separarOab('123456-rj'), ('123456', 'RJ'));
      expect(separarOab('123456'), ('123456', ''));
      expect(separarOab('123456/XX'), ('123456', ''));
      expect(separarOab('abc'), ('', ''));
      expect(separarOab(''), ('', ''));
    });

    test(
      'perfil lê salvas e tratamento; entrada só manda tratamento se tiver',
      () {
        final p = Perfil.fromJson({
          'id': 1,
          'nome': 'Maria',
          'salvas': 3,
          'tratamento': 'doutora',
        });
        expect(p.salvas, 3);
        expect(p.tratamento, Tratamento.doutora);
        expect(
          Perfil.fromJson({'id': 1, 'nome': 'Paulo'}).tratamento,
          Tratamento.doutor,
        );
        expect(
          const PerfilEntrada(nome: 'Maria').toJson(),
          isNot(contains('tratamento')),
        );
        expect(
          const PerfilEntrada(
            nome: 'Maria',
            tratamento: Tratamento.doutora,
          ).toJson()['tratamento'],
          'doutora',
        );
      },
    );

    test('falas seguem o tratamento', () {
      Voz.tratamento = Tratamento.doutora;
      expect(Voz.saudacao('Maria'), 'Olá, doutora Maria.');
      expect(
        Voz.tratar('Um instante, doutor. Certo, patrão.'),
        'Um instante, doutora. Certo, patroa.',
      );
      Voz.tratamento = Tratamento.doutor;
      expect(Voz.saudacao('Paulo'), 'Olá, doutor Paulo.');
      expect(Voz.tratar('Certo, patrão.'), 'Certo, patrão.');
    });

    test('primeiro dia: Hoje conta o que o cadastro trouxe', () {
      final hoje = DateTime(2026, 12, 11);
      final perfil = Perfil(id: 1, nome: 'Maria', criadoEm: hoje, total: 5);
      expect(achadasNoCadastro(perfil, Resumo(perfilId: 1, data: hoje)), 5);
      expect(
        achadasNoCadastro(
          perfil,
          Resumo(perfilId: 1, data: DateTime(2026, 12, 12)),
        ),
        0,
      );
      expect(
        Voz.resumo(total: 0, novas: 0, comDestaque: 0, achadasNoCadastro: 5),
        'Achei 5 publicações nos últimos 30 dias. Veja em Buscar.',
      );
    });

    test(
      'lista troca o cartão quando a publicação muda em outra aba',
      () async {
        final p = Publicacao(
          id: 7,
          dataDisponibilizacao: DateTime(2026, 12, 11),
        );
        final lista = ListaPaginada((_) async => Pagina(itens: [p], total: 1));
        final mudancas = StreamController<Publicacao>.broadcast();
        lista.acompanhar(mudancas.stream);
        await lista.carregar();
        mudancas.add(p.copyWith(lida: true));
        await Future<void>.delayed(Duration.zero);
        expect(lista.itens.single.lida, isTrue);
        lista.dispose();
        await mudancas.close();
      },
    );
  });

  group('no app', () {
    testWidgets('ler em Hoje atualiza a aba Buscar sem recarregar', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      await montarApp(tester, repo: repo);
      await tocarVisivel(tester, find.byKey(const Key('marca-nova')).first);
      final id = tester
          .widget<PublicacaoDetalhePage>(find.byType(PublicacaoDetalhePage))
          .publicacao
          .id;
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      final listagens = repo.chamadas['listarPublicacoes'];
      await irPara(tester, 'Buscar');
      expect(cartoes(tester).firstWhere((p) => p.id == id).lida, isTrue);
      expect(repo.chamadas['listarPublicacoes'], listagens);
    });

    testWidgets('perfil com doutora muda a saudação', (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Configurações');
      await tester.tap(find.byTooltip('Editar advogado'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Doutora'));
      await tester.pumpAndSettle();
      await tocarNoFormulario(tester, find.byKey(const Key('perfil-salvar')));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await irPara(tester, 'Últimas 24h');
      expect(find.textContaining('Olá, doutora'), findsOneWidget);
    });

    testWidgets('perfil separa encontradas de salvas', (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Configurações');
      expect(find.byKey(const Key('perfil-encontradas')), findsOneWidget);
      expect(find.text('Salvas: 0'), findsOneWidget);
    });

    testWidgets('e-mail diário só liga com e-mail preenchido', (tester) async {
      await montarApp(tester, repo: FakePjeRepository(comPerfil: false));
      final chave = find.byKey(const Key('perfil-receber-email'));
      expect(tester.widget<SwitchListTile>(chave).value, isFalse);
      expect(tester.widget<SwitchListTile>(chave).onChanged, isNull);
      await tester.enterText(
        find.byKey(const Key('perfil-email')),
        'maria@exemplo.com',
      );
      await tester.pump();
      expect(tester.widget<SwitchListTile>(chave).value, isTrue);
    });

    testWidgets('folha Salvar salva mesmo fechando sem Concluir', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      await montarApp(tester, repo: repo);
      await irPara(tester, 'Buscar');
      await tester.tap(find.byTooltip('Salvar').first);
      await tester.pumpAndSettle();
      // Fecha tocando fora da folha.
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Salva (alterar pastas)'), findsWidgets);
      await irPara(tester, 'Configurações');
      expect(find.text('Salvas: 1'), findsOneWidget);
    });

    testWidgets('computador: botões com nome e sem Atualizar (atualiza sozinho)', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      await montarApp(tester, repo: repo, tamanho: computador);
      expect(find.byKey(const Key('selecionar')), findsOneWidget);
      expect(find.byKey(const Key('resumo-atualizar-topo')), findsNothing);
      await irPara(tester, 'Buscar');
      expect(
        find.byKey(const Key('publicacoes-atualizar-topo')),
        findsNothing,
      );
      expect(find.byTooltip('Baixar PDF desta lista'), findsOneWidget);
    });

    testWidgets('computador: publicação aberta sem "?" repetido e destacada', (
      tester,
    ) async {
      await montarApp(tester, tamanho: computador);
      await tester.tap(find.byKey(const Key('marca-nova')).first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ajuda'), findsOneWidget);
      expect(find.byKey(const Key('detalhe-menu')), findsNothing);
      expect(find.byKey(const Key('detalhe-nao-lida')), findsOneWidget);
    });
  });
}
