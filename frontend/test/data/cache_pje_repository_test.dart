import 'package:flutter_test/flutter_test.dart';

import 'package:pje_publicacoes/core/armazenamento_local.dart';
import 'package:pje_publicacoes/core/erros.dart';
import 'package:pje_publicacoes/core/formatos.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/repositories/cache_pje_repository.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';

import '../helpers.dart';

const semRede = ApiException(CodigosErro.semConexao, MensagensErro.semConexao);

void main() {
  setUpAll(iniciarFormatos);
  final hoje = DateTime(2026, 12, 10);

  late FakePjeRepository servidor;
  late ArmazenamentoMemoria disco;
  late bool offline;
  late CachePjeRepository cache;

  setUp(() {
    offline = false;
    servidor = FakePjeRepository(
      hoje: hoje,
      simularErro: (_) => offline ? semRede : null,
    );
    disco = ArmazenamentoMemoria();
    cache = CachePjeRepository(
      servidor,
      disco,
      espaco: 'http://srv',
      agora: () => hoje,
    );
  });

  test('sem rede usa perfis, resumo e publicações guardados', () async {
    await cache.listarPerfis();
    final resumo = await cache.resumo(1);
    await cache.preCarregar(1);
    expect(cache.offline, isFalse);
    expect(cache.salvoEm, hoje);

    offline = true;
    final perfis = await cache.listarPerfis();
    expect(cache.offline, isTrue);
    expect(perfis.single.nome, 'Maria Souza');
    expect((await cache.resumo(1)).total, resumo.total);

    // Busca local com as mesmas regras (sem acento, todas as palavras).
    final tutela = await cache.listarPublicacoes(
      1,
      const FiltroPublicacoes(q: 'TUTELA URGENCIA'),
    );
    expect(tutela.itens, isNotEmpty);
    expect(
      tutela.itens.every((p) => p.texto.contains('tutela de urgência')),
      isTrue,
    );
  });

  test(
    'dados sobrevivem a reabrir o app (novo repositório, mesmo disco)',
    () async {
      await cache.listarPerfis();
      await cache.preCarregar(1);
      offline = true;
      final reaberto = CachePjeRepository(
        servidor,
        disco,
        espaco: 'http://srv',
        agora: () => hoje,
      );
      expect((await reaberto.listarPerfis()).single.id, 1);
      expect(
        (await reaberto.listarPublicacoes(1, const FiltroPublicacoes())).itens,
        isNotEmpty,
      );
      expect(reaberto.salvoEm, hoje);
    },
  );

  test('outro servidor não enxerga o cache', () async {
    await cache.listarPerfis();
    offline = true;
    final outro = CachePjeRepository(servidor, disco, espaco: 'http://outro');
    await expectLater(outro.listarPerfis(), throwsA(isA<ApiException>()));
  });

  test(
    'lida, salva e nota offline vão para a fila e são enviadas na volta',
    () async {
      await servidor.criarPasta(1, 'Cliente Silva');
      await cache.preCarregar(1);
      final alvo = (await cache.listarPublicacoes(
        1,
        const FiltroPublicacoes(somenteNaoLidas: true),
      )).itens.first;
      final pastas = await cache.listarPastas(1);

      offline = true;
      final lida = await cache.atualizarPublicacao(
        1,
        alvo.id,
        lida: true,
        nota: 'ligar pro cliente',
      );
      expect(lida.lida, isTrue);
      final salva = await cache.definirPastas(1, alvo.id, [pastas.first.id]);
      expect(salva.favorita, isTrue);
      expect(
        cache.pendentes,
        1,
        reason: 'alterações da mesma publicação se juntam',
      );
      // No servidor ainda não mudou.
      offline = false;
      servidor.simularErro = (_) => semRede;
      offline = true;

      offline = false;
      servidor.simularErro = null;
      expect(await cache.tentarReconectar(), isTrue);
      expect(cache.pendentes, 0);
      final noServidor = await servidor.obterPublicacao(1, alvo.id);
      expect(noServidor.lida, isTrue);
      expect(noServidor.nota, 'ligar pro cliente');
      expect(noServidor.pastas, [pastas.first.id]);
      expect(noServidor.favorita, isTrue);
    },
  );

  test(
    'busca ao vivo, sincronizar e criar pasta precisam de internet',
    () async {
      offline = true;
      for (final f in [
        () => cache.buscarNoPje(const FiltroBusca(nome: 'x')),
        () => cache.sincronizar(1),
        () => cache.criarPasta(1, 'Nova'),
      ]) {
        await expectLater(
          f(),
          throwsA(
            isA<ApiException>().having(
              (e) => e.codigo,
              'codigo',
              CodigosErro.semInternet,
            ),
          ),
        );
      }
    },
  );

  test('guarda só 90 dias, mais as salvas de qualquer data', () async {
    await salvarExemplos(servidor);
    await cache.preCarregar(1);
    final todas = (await cache.listarPublicacoes(
      1,
      const FiltroPublicacoes(),
      itensPorPagina: 100,
    )).itens;
    final salvasAntigas = todas
        .where(
          (p) =>
              p.favorita &&
              p.dataDisponibilizacao.isBefore(
                hoje.subtract(const Duration(days: 20)),
              ),
        )
        .toList();
    expect(salvasAntigas, isNotEmpty);

    // 70 dias depois: o que tem mais de 90 dias sai, menos as salvas.
    final depois = hoje.add(const Duration(days: 70));
    final futuro = CachePjeRepository(
      servidor,
      disco,
      espaco: 'http://srv',
      agora: () => depois,
    );
    await futuro.atualizarPublicacao(
      1,
      todas.first.id,
      lida: true,
    ); // força regravar
    offline = true;
    final restantes = (await futuro.listarPublicacoes(
      1,
      const FiltroPublicacoes(),
      itensPorPagina: 100,
    )).itens;
    final limite = soData(depois).subtract(const Duration(days: 89));
    expect(
      restantes.every(
        (p) => p.favorita || !p.dataDisponibilizacao.isBefore(limite),
      ),
      isTrue,
    );
    for (final s in salvasAntigas) {
      expect(restantes.map((p) => p.id), contains(s.id));
    }
    expect(restantes.length, lessThan(todas.length));
  });
}
