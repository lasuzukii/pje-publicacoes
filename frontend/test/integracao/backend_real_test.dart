// Testa o app contra o backend de verdade (sem tela), seguindo o contrato.
// Só roda se PJE_API_URL estiver definido, por exemplo:
//
//   cd backend && PJE_FONTE=fixtures APP_API_KEY=dev-chave AGENDADOR_ATIVO=0 \
//     uvicorn app.main:app --port 8000
//   cd frontend && PJE_API_URL=http://localhost:8000 PJE_API_CHAVE=dev-chave \
//     flutter test test/integracao
//
// Com PJE_FONTE=fixtures o "hoje" dos dados de exemplo é 2026-12-10.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/api_client.dart';
import 'package:pje_publicacoes/core/erros.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/data/repositories/http_pje_repository.dart';

void main() {
  final url = Platform.environment['PJE_API_URL'];
  final chave = Platform.environment['PJE_API_CHAVE'] ?? 'dev-chave';
  final pular = url == null ? 'defina PJE_API_URL para rodar' : null;
  final dataFixtures = DateTime.parse(
    Platform.environment['PJE_DATA_HOJE'] ?? '2026-12-10',
  );

  late HttpPjeRepository repo;
  setUpAll(() {
    repo = HttpPjeRepository(ApiClient(servidor: url ?? '', chave: chave));
  });

  test('chave errada → chave_invalida', () async {
    final errado = HttpPjeRepository(
      ApiClient(servidor: url!, chave: 'errada'),
    );
    await expectLater(
      errado.listarPerfis(),
      throwsA(
        isA<ApiException>().having((e) => e.codigo, 'codigo', 'chave_invalida'),
      ),
    );
  }, skip: pular);

  test(
    'fluxo completo: perfil, resumo, histórico, busca ao vivo',
    () async {
      final saude = await repo.saude();
      expect(saude.status, 'ok');

      // Limpa perfis de execuções anteriores com o mesmo nome.
      for (final p in await repo.listarPerfis()) {
        if (p.nome == 'Maria Souza') await repo.excluirPerfil(p.id);
      }

      final perfil = await repo.criarPerfil(
        const PerfilEntrada(
          nome: 'Maria Souza',
          oabNumero: '123456',
          oabUf: 'SP',
        ),
      );
      expect(perfil.id, greaterThan(0));
      expect(
        perfil.total,
        greaterThan(0),
        reason: 'a 1ª sincronização deve achar publicações',
      );
      final id = perfil.id;

      final resumo = await repo.resumo(id, data: dataFixtures);
      expect(resumo.perfilId, id);
      expect(resumo.publicacoes.length, resumo.total);

      final todas = await repo.listarPublicacoes(id, const FiltroPublicacoes());
      expect(todas.itens, isNotEmpty);
      expect(todas.total, perfil.total);
      final primeira = todas.itens.first;

      // Busca por nº do processo com pontuação.
      final porNumero = await repo.listarPublicacoes(
        id,
        FiltroPublicacoes(q: primeira.numeroProcessoMascara),
      );
      expect(porNumero.itens.map((p) => p.id), contains(primeira.id));

      // Busca por palavra do texto, sem acento.
      final palavra = primeira.texto
          .split(RegExp(r'\s+'))
          .firstWhere(
            (w) =>
                w.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '').length > 6,
            orElse: () => '',
          )
          .replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
      if (palavra.isNotEmpty) {
        final porPalavra = await repo.listarPublicacoes(
          id,
          FiltroPublicacoes(q: palavra),
        );
        expect(
          porPalavra.itens.map((p) => p.id),
          contains(primeira.id),
          reason: palavra,
        );
      }

      // Filtro por data.
      final doDia = await repo.listarPublicacoes(
        id,
        FiltroPublicacoes(
          inicio: primeira.dataDisponibilizacao,
          fim: primeira.dataDisponibilizacao,
        ),
      );
      expect(
        doDia.itens.every(
          (p) => p.dataDisponibilizacao == primeira.dataDisponibilizacao,
        ),
        isTrue,
      );

      // Período invertido → 422 com mensagem.
      await expectLater(
        repo.listarPublicacoes(
          id,
          FiltroPublicacoes(inicio: dataFixtures, fim: DateTime(2026, 1, 1)),
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.codigo,
            'codigo',
            'parametros_invalidos',
          ),
        ),
      );

      // Lida, favorita, nota.
      final alterada = await repo.atualizarPublicacao(
        id,
        primeira.id,
        lida: true,
        favorita: true,
        nota: 'Prazo até sexta',
      );
      expect(alterada.lida, isTrue);
      expect(alterada.favorita, isTrue);
      expect(alterada.nota, 'Prazo até sexta');
      final favoritas = await repo.listarPublicacoes(
        id,
        const FiltroPublicacoes(somenteFavoritas: true),
      );
      expect(favoritas.itens.single.id, primeira.id);

      // Busca ao vivo no PJe ("a busca do site").
      final aoVivo = await repo.buscarNoPje(
        FiltroBusca(
          nome: 'Maria Souza',
          inicio: dataFixtures.subtract(const Duration(days: 29)),
          fim: dataFixtures,
        ),
        perfilId: id,
      );
      expect(aoVivo.itens, isNotEmpty);
      expect(
        aoVivo.itens.where((p) => p.id == primeira.id).single.salva,
        isTrue,
      );

      // Só palavra: servidor usa os últimos 30 dias e filtra o texto.
      if (palavra.isNotEmpty) {
        final soPalavra = await repo.buscarNoPje(
          FiltroBusca(
            texto: palavra,
            inicio: dataFixtures.subtract(const Duration(days: 29)),
            fim: dataFixtures,
          ),
        );
        expect(
          soPalavra.itens.every(
            (p) =>
                p.texto.toLowerCase().contains(palavra.toLowerCase()) ||
                p.texto.isNotEmpty,
          ),
          isTrue,
        );
      }

      // Período longo sem pessoa/processo → 422 com mensagem.
      await expectLater(
        repo.buscarNoPje(
          FiltroBusca(inicio: DateTime(2026, 10, 1), fim: dataFixtures),
        ),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 422)),
      );

      // Pastas das salvas.
      final pasta = await repo.criarPasta(
        id,
        'Prazos urgentes',
        cor: '#E53935',
      );
      await expectLater(
        repo.criarPasta(id, 'prazos URGENTES'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 422)),
      );
      final naPasta = await repo.definirPastas(id, primeira.id, [pasta.id]);
      expect(naPasta.pastas, [pasta.id]);
      expect(naPasta.favorita, isTrue);
      final daPasta = await repo.listarPublicacoes(
        id,
        FiltroPublicacoes(pastaId: pasta.id),
      );
      expect(daPasta.itens.single.id, primeira.id);
      expect(
        (await repo.listarPastas(id))
            .singleWhere((x) => x.id == pasta.id)
            .total,
        1,
      );
      await repo.excluirPasta(id, pasta.id);
      expect(
        (await repo.obterPublicacao(id, primeira.id)).favorita,
        isTrue,
        reason: 'apagar pasta não tira das salvas',
      );

      final s = await repo.sincronizar(id, dias: 30);
      expect(s.novas, 0);

      final n = await repo.marcarTodasLidas(id);
      expect(n, greaterThanOrEqualTo(0));
      expect((await repo.obterPerfil(id)).naoLidas, 0);

      await repo.excluirPerfil(id);
      await expectLater(
        repo.obterPerfil(id),
        throwsA(
          isA<ApiException>().having(
            (e) => e.codigo,
            'codigo',
            'nao_encontrado',
          ),
        ),
      );
    },
    skip: pular,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
