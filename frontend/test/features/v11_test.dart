import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/categorias.dart';
import 'package:pje_publicacoes/core/prazos.dart';
import 'package:pje_publicacoes/core/voz.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:flutter/services.dart';
import 'package:pje_publicacoes/features/exportar/exportador_pdf.dart';
import 'package:pje_publicacoes/features/publicacoes/encaminhar.dart';
import 'package:pje_publicacoes/features/publicacoes/publicacao_detalhe_page.dart';
import 'package:pje_publicacoes/features/resumo/resumo_page.dart';
import 'package:pje_publicacoes/shared/widgets/publicacao_card.dart';

import '../helpers.dart';

Publicacao _pub(int id, DateTime data, String texto) =>
    Publicacao(id: id, dataDisponibilizacao: data, texto: texto);

void main() {
  setUpAll(prepararFormatos);

  group('prazo estimado', () {
    test('15 dias são úteis por padrão e pulam o recesso', () {
      // Disponibilizada qui 10/12/2026 → publicada sex 11 → conta de seg 14.
      final p = estimarPrazo(
        'Intime-se para manifestação no prazo de 15 dias.',
        DateTime(2026, 12, 10),
      )!;
      expect(p.tipo, 'prazo');
      expect(p.estimada, isTrue);
      expect(p.data, DateTime(2027, 2, 3));
    });

    test('5 dias úteis pulam o fim de semana', () {
      final p = estimarPrazo(
        'no prazo de 5 (cinco) dias úteis',
        DateTime(2026, 12, 10),
      )!;
      expect(p.data, DateTime(2026, 12, 18)); // seg 14 .. sex 18
    });

    test('audiência usa a data do texto e não é estimada', () {
      final p = estimarPrazo(
        'Designo audiência para 20/01/2027 às 14h.',
        DateTime(2026, 12, 10),
      )!;
      expect(p.audiencia, isTrue);
      expect(p.estimada, isFalse);
      expect(p.data, DateTime(2027, 1, 20));
    });

    test('ordenar por prazo deixa só os futuros, do mais próximo', () {
      final hoje = DateTime(2026, 12, 20);
      final lista = [
        _pub(1, DateTime(2026, 12, 1), 'prazo de 5 dias'), // já venceu
        _pub(2, DateTime(2026, 12, 18), 'prazo de 15 dias'),
        _pub(3, DateTime(2026, 12, 18), 'audiência em 22/12/2026'),
        _pub(4, DateTime(2026, 12, 19), 'sem prazo nenhum'),
      ];
      final r = ordenarLista(lista, OrdemPublicacoes.prazo, hoje: hoje);
      expect([for (final p in r) p.id], [3, 2]);
      expect(
        [for (final p in ordenarLista(lista, OrdemPublicacoes.dataAsc)) p.id],
        [1, 2, 3, 4],
      );
      expect(
        [for (final p in ordenarLista(lista, OrdemPublicacoes.dataDesc)) p.id],
        [4, 3, 2, 1],
      );
    });
  });

  group('no app', () {
    testWidgets('tocar na foto do estagiário mostra a foto grande e o nome', (
      tester,
    ) async {
      await montarApp(tester);
      expect(find.byType(ResumoPage), findsOneWidget);
      await tester.tap(find.byKey(const Key('foto-estagiario')).first);
      await tester.pumpAndSettle();
      final grande = find.byKey(const Key('foto-estagiario-grande'));
      expect(grande, findsOneWidget);
      expect(
        find.descendant(
          of: grande,
          matching: find.text('Digníssimo Estagiário'),
        ),
        findsOneWidget,
      );
      // a edição fica só no Perfil, aba Personalização
      expect(find.byKey(const Key('estagiario-salvar')), findsNothing);
    });

    testWidgets('anexar, abrir e tirar um documento da anotação', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      final arquivos = <(String, List<int>)>[];
      escolherArquivoParaAnexar = () async => (
        nome: 'procuracao.pdf',
        bytes: Uint8List.fromList(List.filled(2048, 7)),
        tipo: 'application/pdf',
      );
      await montarApp(tester, repo: repo, arquivosGerados: arquivos);
      await tocarVisivel(tester, find.byKey(const Key('marca-nova')).first);
      // Anexo vai numa anotação nova, pela aba de anotações.
      await tester.tap(find.byKey(const Key('detalhe-anotacoes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('anotacao-anexar-nova')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('anotacao-salvar')));
      await tester.pumpAndSettle();
      expect(find.text('procuracao.pdf'), findsOneWidget);
      expect(find.text('2 KB'), findsOneWidget);
      expect(repo.chamadas['anexar'], 1);

      await tocarVisivel(tester, find.text('procuracao.pdf'));
      expect(arquivos.single.$1, 'procuracao.pdf');
      expect(arquivos.single.$2.length, 2048);

      await tocarVisivel(tester, find.byTooltip('Tirar anexo'));
      await tester.tap(find.byKey(const Key('anexo-confirmar-excluir')));
      await tester.pumpAndSettle();
      expect(find.text('procuracao.pdf'), findsNothing);
      expect(repo.chamadas['excluirAnexo'], 1);
    });

    testWidgets('compartilhar link: WhatsApp, e-mail e copiar com 1 toque', (
      tester,
    ) async {
      final copiado = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiado.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      await montarApp(tester);
      await tocarVisivel(tester, find.byKey(const Key('marca-nova')).first);
      await tester.tap(find.byKey(const Key('detalhe-compartilhar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('compartilhar-pdf')), findsOneWidget);
      await tester.tap(find.byKey(const Key('compartilhar-link')));
      await tester.pumpAndSettle();
      // Opções próprias, sem a aba de compartilhar do sistema.
      expect(find.byKey(const Key('compartilhar-whatsapp')), findsOneWidget);
      expect(find.byKey(const Key('compartilhar-email')), findsOneWidget);
      await tester.tap(find.byKey(const Key('compartilhar-copiar')));
      await tester.pumpAndSettle();
      expect(copiado, hasLength(1));
      expect(copiado.single, contains('https://'));
      expect(find.textContaining('Copiei o título e o link'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('links do WhatsApp e do e-mail levam o texto', () {
      final w = linkWhatsApp('Intimação\nhttps://x.br/a?b=1');
      expect(w.host, 'wa.me');
      expect(w.queryParameters['text'], 'Intimação\nhttps://x.br/a?b=1');
      final e = linkEmail('linha 1\nlinha 2', assunto: 'Assunto aqui');
      expect(e.scheme, 'mailto');
      expect(e.toString(), contains('subject=Assunto%20aqui'));
      expect(e.toString(), contains('body=linha%201%0Alinha%202'));
    });

    test('texto do link não leva o corpo da publicação', () {
      final p = Publicacao(
        id: 1,
        dataDisponibilizacao: DateTime(2026, 12, 10),
        tipoComunicacao: 'Intimação',
        tribunal: 'TJSP',
        numeroProcessoMascara: '0001234-56.2026.8.26.0100',
        link: 'https://comunica.pje.jus.br/x',
        texto: 'Corpo enorme da publicação',
      );
      final t = textoDoLink(p);
      expect(t, contains('Intimação'));
      expect(t, contains('https://comunica.pje.jus.br/x'));
      expect(t, isNot(contains('Corpo enorme')));
    });

    testWidgets('horário do e-mail diário no perfil', (tester) async {
      final repo = FakePjeRepository();
      final sessao = await montarApp(tester, repo: repo);
      await irPara(tester, 'Configurações');
      expect(find.textContaining('todo dia às 07:00'), findsOneWidget);
      await tester.tap(find.byTooltip('Editar advogado'));
      await tester.pumpAndSettle();
      expect(find.text('Horário do e-mail: 07:00'), findsOneWidget);
      expect(sessao.perfil.resumoHora, '07:00');
      // O estagiário tem tela própria: não aparece ao editar o perfil.
      expect(find.text('Seu estagiário'), findsNothing);
    });

    testWidgets('baixar ZIP de uma pasta com PDFs e anexos', (tester) async {
      final repo = FakePjeRepository();
      final arquivos = <(String, List<int>)>[];
      final pasta = await repo.criarPasta(1, 'Cliente Silva');
      final sessao = await montarApp(
        tester,
        repo: repo,
        arquivosGerados: arquivos,
      );
      final todas = await repo.listarPublicacoes(
        sessao.perfil.id,
        const FiltroPublicacoes(),
      );
      for (final p in todas.itens.take(6)) {
        await repo.definirPastas(sessao.perfil.id, p.id, [pasta.id]);
      }
      final pag = await repo.listarPublicacoes(
        sessao.perfil.id,
        FiltroPublicacoes(pastaId: pasta.id),
      );
      await repo.anexar(
        sessao.perfil.id,
        pag.itens.first.id,
        nome: 'foto.jpg',
        bytes: [1, 2, 3],
        tipo: 'image/jpeg',
      );

      await irPara(tester, 'Salvas');
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey('pasta-${pasta.id}')),
          matching: find.byTooltip('Opções da pasta'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Baixar ZIP'));
        for (var i = 0; i < 100 && arquivos.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(arquivos, hasLength(1));
      expect(arquivos.single.$1, endsWith('.zip'));
      expect(
        arquivos.single.$1,
        matches(RegExp(r'^\d\d-\d\d-\d{4} \d\dh\d\d\.zip$')),
      );
      final zip = ZipDecoder().decodeBytes(arquivos.single.$2);
      final nomes = [for (final f in zip.files) f.name];
      // Só os documentos originais (os indisponíveis ficam de fora), cada um
      // com o título e o número do processo.
      final comOriginal = pag.itens.where((p) => p.id % 5 != 0).toList();
      expect(nomes, hasLength(comOriginal.length));
      expect(nomes.where((n) => n.contains('lista')), isEmpty);
      expect(nomes.where((n) => n.endsWith('foto.jpg')), isEmpty);
      for (final p in comOriginal) {
        expect(nomes.any((n) => n.contains(p.processo)), isTrue);
      }
      expect(nomes.every((n) => n.endsWith('.pdf')), isTrue);
    });

    test('nome do original: título e processo, sem caractere proibido', () {
      final p = Publicacao(
        id: 1,
        dataDisponibilizacao: DateTime(2026, 12, 10),
        tipoComunicacao: 'Intimação',
        tipoDocumento: 'Despacho/Decisão',
        numeroProcessoMascara: '0001234-56.2026.8.26.0100',
      );
      expect(
        nomeArquivoOriginal(p),
        'Intimação - Despacho-Decisão - 0001234-56.2026.8.26.0100.pdf',
      );
      expect(nomeZip(DateTime(2026, 12, 11, 20, 3)), '11-12-2026 20h03');
      final usados = <String>{};
      expect(nomeUnico('a.pdf', usados), 'a.pdf');
      expect(nomeUnico('a.pdf', usados), 'a (2).pdf');
    });

    testWidgets('ordenar publicações por prazo e por data', (tester) async {
      await montarApp(tester);
      await irPara(tester, 'Publicações');
      await tester.tap(find.byKey(const Key('botao-ordenar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ordem-prazo')));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Prazo'), findsOneWidget);
      // Na lista aparece a data, não os dias.
      expect(find.textContaining(RegExp(r'Prazo: \d+ dia')), findsNothing);

      await tester.tap(find.byKey(const Key('botao-ordenar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ordem-data_asc')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Antigas'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('selecionar várias no Hoje: pasta, ZIP e compartilhar', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      final arquivos = <(String, List<int>)>[];
      final sessao = await montarApp(
        tester,
        repo: repo,
        arquivosGerados: arquivos,
      );
      // Segurar o dedo num cartão entra no modo de seleção.
      await tester.longPress(find.byType(PublicacaoCard).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('barra-selecao')), findsOneWidget);
      expect(find.text('1 selecionada'), findsOneWidget);
      await tester.tap(find.byKey(const Key('selecao-todas')));
      await tester.pumpAndSettle();
      expect(find.text('3 selecionadas'), findsOneWidget);

      // Pôr todas numa pasta pronta.
      final citacao = await repo.criarPasta(sessao.perfil.id, 'Citação');
      await tester.tap(find.byKey(const Key('lote-pasta')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('lote-pasta-${citacao.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lote-pasta-confirmar')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('3 publicações guardadas em Citação'),
        findsOneWidget,
      );
      final naPasta = await repo.listarPublicacoes(
        sessao.perfil.id,
        FiltroPublicacoes(pastaId: citacao.id),
      );
      expect(naPasta.total, 3);
      await tester.pump(const Duration(seconds: 5)); // aviso some
      await tester.pumpAndSettle();

      // ZIP só das selecionadas.
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('lote-zip')));
        for (var i = 0; i < 100 && arquivos.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(arquivos.single.$1, endsWith('.zip'));
      final zip = ZipDecoder().decodeBytes(arquivos.single.$2);
      // Só os originais das 3 selecionadas (as que o PJe entregou).
      expect(zip.files, isNotEmpty);
      expect(zip.files.length, lessThanOrEqualTo(3));
      expect(zip.files.every((f) => f.name.endsWith('.pdf')), isTrue);

      await tester.tap(find.byKey(const Key('lote-compartilhar')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Fechar a seleção.
      await tester.tap(find.byTooltip('Cancelar seleção').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('barra-selecao')), findsNothing);
    });

    testWidgets('categoria em todo cartão e filtro por categoria', (
      tester,
    ) async {
      final repo = FakePjeRepository();
      final sessao = await montarApp(tester, repo: repo);
      // Nada vem salvo sozinho nem há pastas prontas.
      expect(await repo.listarPastas(sessao.perfil.id), isEmpty);
      final salvas = await repo.listarPublicacoes(
        sessao.perfil.id,
        const FiltroPublicacoes(somenteFavoritas: true),
      );
      expect(salvas.total, 0);

      await irPara(tester, 'Publicações');
      final antes = cartoes(tester);
      expect(antes, isNotEmpty);
      // Cada cartão tem a etiqueta da sua categoria.
      for (final p in antes) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('pub-${p.id}')),
            matching: find.byKey(Key('categoria-${p.categoria.id}')),
          ),
          findsOneWidget,
        );
      }
      await filtrar(tester, () async {
        await tester.tap(find.byKey(const Key('filtro-categoria-citacao')));
        await tester.pumpAndSettle();
      });
      final depois = cartoes(tester);
      expect(depois, isNotEmpty);
      expect(depois.every((p) => p.categoria == Categoria.citacao), isTrue);
      expect(find.text('Filtrar (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('saudação', () {
    test('saudação sem horário', () {
      expect(Voz.saudacao('MARIA'), 'Olá, doutor Maria.');
    });

    test('ordem por prazo segue a data final, não o número de dias', () {
      final hoje = DateTime(2026, 12, 11);
      final lista = [
        // 30 dias saindo antes pode vencer antes de 5 dias saindo depois.
        _pub(1, DateTime(2026, 12, 10), 'prazo de 5 dias'), // vence ~21/12
        _pub(2, DateTime(2026, 11, 20), 'prazo de 30 dias'), // vence ~23/12
        _pub(3, DateTime(2026, 12, 9), 'prazo de 2 dias'), // vence ~14/12
      ];
      final r = ordenarLista(lista, OrdemPublicacoes.prazo, hoje: hoje);
      expect([for (final p in r) p.id], [3, 1, 2]);
    });
  });
}
