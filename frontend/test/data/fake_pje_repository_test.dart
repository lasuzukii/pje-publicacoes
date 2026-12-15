import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/erros.dart';
import 'package:pje_publicacoes/core/formatos.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';

void main() {
  setUpAll(iniciarFormatos);
  final hoje = DateTime(2026, 12, 10);

  test(
    'resumo de hoje: 3 publicações, 2 novas; atualizar traz mais 2',
    () async {
      final r = FakePjeRepository(hoje: hoje);
      var resumo = await r.resumo(1);
      expect(resumo.total, 3);
      expect(resumo.novas, 2);
      final s = await r.sincronizar(1, dias: 7);
      expect(s.novas, 2);
      resumo = await r.resumo(1);
      expect(resumo.total, 5);
      expect((await r.sincronizar(1)).novas, 0);
    },
  );

  test('histórico ordenado por data e paginado', () async {
    final r = FakePjeRepository(hoje: hoje);
    final p1 = await r.listarPublicacoes(
      1,
      const FiltroPublicacoes(),
      itensPorPagina: 10,
    );
    expect(p1.itens, hasLength(10));
    expect(p1.temMais, isTrue);
    for (var i = 1; i < p1.itens.length; i++) {
      expect(
        p1.itens[i - 1].dataDisponibilizacao.isBefore(
          p1.itens[i].dataDisponibilizacao,
        ),
        isFalse,
      );
    }
  });

  test(
    'busca por texto ignora acento e nº do processo aceita pontuação',
    () async {
      final r = FakePjeRepository(hoje: hoje);
      final tutela = await r.listarPublicacoes(
        1,
        const FiltroPublicacoes(q: 'TUTELA DE URGENCIA'),
      );
      expect(tutela.itens, isNotEmpty);
      expect(
        tutela.itens.every((p) => p.texto.contains('tutela de urgência')),
        isTrue,
      );

      final alvo = tutela.itens.first;
      final porNumero = await r.listarPublicacoes(
        1,
        FiltroPublicacoes(q: alvo.numeroProcessoMascara),
      );
      expect(porNumero.itens.map((p) => p.id), contains(alvo.id));
    },
  );

  test('busca ao vivo valida filtros como o servidor', () async {
    final r = FakePjeRepository(hoje: hoje);
    expect(
      () =>
          r.buscarNoPje(FiltroBusca(inicio: DateTime(2026, 10, 1), fim: hoje)),
      throwsA(
        isA<ApiException>().having(
          (e) => e.codigo,
          'codigo',
          'parametros_invalidos',
        ),
      ),
    );
    final outros = await r.buscarNoPje(
      const FiltroBusca(nome: 'carlos pereira'),
      perfilId: 1,
    );
    expect(outros.itens, isNotEmpty);
    expect(outros.itens.every((p) => !p.salva), isTrue);
    final salva = await r.salvarPublicacao(1, outros.itens.first.id);
    expect(salva.salva, isTrue);
  });

  test('simularErro', () async {
    final r = FakePjeRepository(
      hoje: hoje,
      simularErro: (op) =>
          op == 'resumo' ? const ApiException('pje_limite', 'espera') : null,
    );
    expect(() => r.resumo(1), throwsA(isA<ApiException>()));
    expect(await r.listarPerfis(), hasLength(1));
  });
}
