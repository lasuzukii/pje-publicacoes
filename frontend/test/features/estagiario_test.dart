import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/estagiarios.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/shared/widgets/escolha_estagiario.dart';

import '../helpers.dart';

double _luminancia(Color c) =>
    0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);

double _lin(double v) =>
    v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();

void main() {
  setUpAll(prepararFormatos);

  group('modelo', () {
    test('padrão é o Digníssimo Estagiário, penteado, marinho', () {
      final e = Estagiario.daApi();
      expect(e.nome, 'Digníssimo Estagiário');
      expect(e.icone.id, 'penteado');
      expect(e.corPrincipal.id, 'marinho');
      expect(e.seuEstagiario, 'seu Digníssimo Estagiário');
      expect(e.titulo, 'Seu Digníssimo Estagiário');
    });

    test('valores desconhecidos viram o padrão', () {
      final e = Estagiario.daApi(icone: 'xyz', cor: 'rosa');
      expect(e, Estagiario.padrao);
    });

    test('desenhos femininos viram "sua Digníssima Estagiária"', () {
      final e = Estagiario.daApi(icone: 'coque', cor: 'vinho');
      expect(e.nome, 'Digníssima Estagiária');
      expect(e.seuEstagiario, 'sua Digníssima Estagiária');
    });

    test('dez desenhos, cinco de cada, todos com imagem própria', () {
      expect(IconeEstagiario.todos, hasLength(10));
      expect(IconeEstagiario.todos.where((i) => i.feminino), hasLength(5));
      expect(IconeEstagiario.todos.map((i) => i.id).toSet(), hasLength(10));
      for (final i in IconeEstagiario.todos) {
        expect(File(i.arquivo).existsSync(), isTrue, reason: i.arquivo);
      }
    });

    test('perfil ignora o nome antigo da API e envia o nome fixo', () {
      final p = Perfil.fromJson({
        'id': 1,
        'nome': 'Maria',
        'estagiario_nome': 'Ana',
        'estagiario_icone': 'chanel',
        'estagiario_cor': 'oliva',
      });
      expect(
        p.estagiario,
        const Estagiario(
          icone: IconeEstagiario.chanel,
          corPrincipal: CorEstagiario.oliva,
        ),
      );
      final j = p.toJson();
      expect(j['estagiario_nome'], 'Digníssima Estagiária');
      expect(j['estagiario_icone'], 'chanel');
      expect(j['estagiario_cor'], 'oliva');
    });

    test('texto branco sobre todas as cores passa de 4,5:1', () {
      for (final c in CorEstagiario.todas) {
        final contraste = 1.05 / (_luminancia(c.cor) + 0.05);
        expect(contraste, greaterThanOrEqualTo(4.5), reason: c.nome);
      }
    });
  });

  group('escolher o estagiário', () {
    testWidgets(
      'sem campo de nome; salvar muda o desenho e a cor do app',
      (tester) async {
        final repo = FakePjeRepository();
        final sessao = await montarApp(tester, repo: repo);
        await irPara(tester, 'Perfil');
        await tocarVisivel(tester, find.byKey(const Key('perfil-estagiario')));

        expect(find.byKey(const Key('estagiario-nome')), findsNothing);
        expect(find.byType(TextField), findsNothing);
        expect(find.text('Seu Digníssimo Estagiário'), findsWidgets);

        await tocarVisivel(
          tester,
          find.byKey(const Key('estagiario-icone-trancas')),
          pagina: EscolherEstagiarioPage,
        );
        await tocarVisivel(
          tester,
          find.byKey(const Key('estagiario-cor-vinho')),
          pagina: EscolherEstagiarioPage,
        );
        expect(
          find.textContaining('Eu sou a Digníssima Estagiária'),
          findsOneWidget,
        );

        await tocarVisivel(
          tester,
          find.byKey(const Key('estagiario-salvar')),
          pagina: EscolherEstagiarioPage,
        );

        expect(
          sessao.estagiario,
          const Estagiario(
            icone: IconeEstagiario.trancas,
            corPrincipal: CorEstagiario.vinho,
          ),
        );
        final perfis = await repo.listarPerfis();
        expect(perfis.first.estagiario.icone.id, 'trancas');
        final contexto = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(contexto).colorScheme.primary, CorEstagiario.vinho.cor);
        expect(
          find.descendant(
            of: find.byKey(const Key('perfil-cartao-estagiario')),
            matching: find.text('Digníssima Estagiária'),
          ),
          findsOneWidget,
        );
      },
    );
  });

  testWidgets('balões de fala na cor escolhida, com texto branco', (
    tester,
  ) async {
    final sessao = await montarApp(tester);
    await sessao.escolherEstagiario(
      const Estagiario(corPrincipal: CorEstagiario.terracota),
    );
    await tester.pumpAndSettle();
    final baloes = find.byKey(const Key('fala-estagiario'));
    expect(baloes, findsWidgets);
    for (final b in tester.widgetList<Container>(baloes)) {
      expect(
        (b.decoration! as BoxDecoration).color,
        CorEstagiario.terracota.cor,
      );
    }
  });
}
