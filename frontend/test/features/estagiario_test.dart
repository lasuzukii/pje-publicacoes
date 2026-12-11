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
    test('padrão é Pedro, penteado, marinho', () {
      final e = Estagiario.daApi();
      expect(e.nome, 'Pedro');
      expect(e.icone.id, 'penteado');
      expect(e.corPrincipal.id, 'marinho');
      expect(e.seuEstagiario, 'seu estagiário');
    });

    test('valores desconhecidos viram o padrão; nome vazio vira Pedro', () {
      final e = Estagiario.daApi(nome: '   ', icone: 'xyz', cor: 'rosa');
      expect(e, Estagiario.padrao);
    });

    test('nome sem espaços nas pontas e no máximo 30 caracteres', () {
      expect(Estagiario.limparNome('  Ana   Clara '), 'Ana Clara');
      expect(Estagiario.limparNome('a' * 40).length, 30);
    });

    test('desenhos femininos mudam para "sua estagiária"', () {
      final e = Estagiario.daApi(nome: 'Ana', icone: 'coque', cor: 'vinho');
      expect(e.seuEstagiario, 'sua estagiária');
    });

    test('perfil lê e escreve os campos da API', () {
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
          nome: 'Ana',
          icone: IconeEstagiario.chanel,
          corPrincipal: CorEstagiario.oliva,
        ),
      );
      final j = p.toJson();
      expect(j['estagiario_nome'], 'Ana');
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

  group('montar o estagiário', () {
    testWidgets(
      'nome em branco mostra Pedro em cinza; salvar muda a cor do app',
      (tester) async {
        final repo = FakePjeRepository();
        final sessao = await montarApp(tester, repo: repo);
        await irPara(tester, 'Perfil');
        await tocarVisivel(tester, find.byKey(const Key('perfil-estagiario')));

        final campo = tester.widget<TextField>(
          find.byKey(const Key('estagiario-nome')),
        );
        expect(campo.decoration?.hintText, 'Ex.: Pedro');
        expect(campo.controller?.text, '');

        await tester.enterText(find.byKey(const Key('estagiario-nome')), 'Ana');
        await tester.pump();
        await tocarVisivel(
          tester,
          find.byKey(const Key('estagiario-icone-coque')),
          pagina: EscolherEstagiarioPage,
        );
        await tocarVisivel(
          tester,
          find.byKey(const Key('estagiario-cor-vinho')),
          pagina: EscolherEstagiarioPage,
        );
        expect(find.textContaining('Eu sou a Ana'), findsOneWidget);

        await tocarVisivel(
          tester,
          find.byKey(const Key('estagiario-salvar')),
          pagina: EscolherEstagiarioPage,
        );

        expect(
          sessao.estagiario,
          const Estagiario(
            nome: 'Ana',
            icone: IconeEstagiario.coque,
            corPrincipal: CorEstagiario.vinho,
          ),
        );
        final perfis = await repo.listarPerfis();
        expect(perfis.first.estagiario.nome, 'Ana');
        final contexto = tester.element(find.byType(Scaffold).first);
        expect(Theme.of(contexto).colorScheme.primary, CorEstagiario.vinho.cor);
        expect(
          find.descendant(
            of: find.byKey(const Key('perfil-cartao-estagiario')),
            matching: find.text('Ana'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('apagar o nome volta para Pedro', (tester) async {
      final repo = FakePjeRepository();
      final sessao = await montarApp(tester, repo: repo);
      await sessao.escolherEstagiario(const Estagiario(nome: 'Ana'));
      await tester.pumpAndSettle();
      await irPara(tester, 'Perfil');
      await tocarVisivel(tester, find.byKey(const Key('perfil-estagiario')));
      await tester.enterText(find.byKey(const Key('estagiario-nome')), '');
      await tester.pump();
      await tocarVisivel(
        tester,
        find.byKey(const Key('estagiario-salvar')),
        pagina: EscolherEstagiarioPage,
      );
      expect(sessao.estagiario.nome, 'Pedro');
    });
  });
}
