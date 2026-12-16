import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Key;
import 'package:pje_publicacoes/core/dossie_processo.dart';
import 'package:pje_publicacoes/data/models/acompanhamento.dart';
import 'package:pje_publicacoes/data/models/processo_datajud.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';
import 'package:pje_publicacoes/features/exportar/exportador_pdf.dart';
import 'package:pje_publicacoes/features/exportar/pdf_publicacoes.dart';
import 'package:pje_publicacoes/features/exportar/rasterizar_pdf.dart';

import '../data/modelos_test.dart' show publicacaoJson;
import '../helpers.dart';

void main() {
  setUpAll(prepararFormatos);
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PDF da publicação com acentos e fonte embutida', () async {
    final p = Publicacao.fromJson({
      ...publicacaoJson,
      'texto': 'Ação de indenização. Intimação para manifestação em 15 dias.\nSegundo parágrafo.',
      'nota': 'Prazo até sexta — ligar à cliente',
    });
    final pdf = await PdfPublicacoes.carregar();
    final bytes = await pdf.publicacao(p);
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(bytes.length, greaterThan(10000), reason: 'fonte embutida');
    final nome = PdfPublicacoes.nomeArquivoPublicacao(p);
    expect(nome, endsWith(' - 09-12-2026.pdf'));
    expect(nome, contains('0001234-56.2026.8.26.0100'));
  });

  test('PDF com ficha, DataJud, situação, cliente e letra grande', () async {
    final p = Publicacao.fromJson({
      ...publicacaoJson,
      'texto': 'Intimação para manifestação em 15 dias.',
    });
    final pdf = await PdfPublicacoes.carregar();
    final extras = ExtrasProcesso(
      situacao: const SituacaoProcesso(
        numeroProcesso: '00012345620268260100',
        status: 'Ativo',
      ),
      clientes: const ['Maria da Silva'],
      datajud: ProcessoDatajud(
        numeroProcesso: '00012345620268260100',
        situacao: 'ok',
        dataAjuizamento: DateTime(2026, 3, 2),
        assuntos: const ['Indenização'],
        movimentos: [
          MovimentoDatajud(
            descricao: 'Conclusão',
            dataHora: DateTime(2026, 12, 1),
          ),
        ],
      ),
    );
    final normal = await pdf.publicacao(p, extras: extras);
    final grande = await pdf.publicacao(p, extras: extras, escala: 1.3);
    expect(latin1.decode(normal.sublist(0, 5)), '%PDF-');
    expect(latin1.decode(grande.sublist(0, 5)), '%PDF-');
  });

  test('PDF de lista e nome de arquivo legível', () async {
    final p = Publicacao.fromJson(publicacaoJson);
    final pdf = await PdfPublicacoes.carregar();
    final bytes = await pdf.lista(
      titulo: 'Resumo de 10/12/2026',
      publicacoes: [p, p],
    );
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(
      PdfPublicacoes.nomeArquivo('Resumo de 10/12/2026'),
      'Resumo de 10-12-2026.pdf',
    );
    expect(
      PdfPublicacoes.nomeArquivo('Prazos urgentes · João'),
      'Prazos urgentes - João.pdf',
    );
  });

  test('PDF resumo: dados e depois o documento original de cada uma', () async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
    );
    final antes = rasterizarPdf;
    rasterizarPdf = (_) => Stream.fromIterable([png, png]);
    addTearDown(() => rasterizarPdf = antes);
    final p = Publicacao.fromJson(publicacaoJson);
    final outra = Publicacao.fromJson({...publicacaoJson, 'id': 99});
    // Sem original (erro ao baixar): fica vazio e o PDF usa o texto.
    final paginas = await ExportadorPdf.paginasDoOriginal(
      p,
      (_) async => Uint8List.fromList(utf8.encode('%PDF-1.4')),
    );
    expect(paginas, hasLength(2));
    expect(
      await ExportadorPdf.paginasDoOriginal(
        p,
        (_) => Future.error(Exception('sem original')),
      ),
      isEmpty,
    );
    expect(await ExportadorPdf.paginasDoOriginal(p, null), isEmpty);
    final pdf = await PdfPublicacoes.carregar();
    final comOriginal = latin1.decode(
      await pdf.lista(
        titulo: 'Resumo',
        publicacoes: [p, outra],
        originais: {p.id: paginas},
      ),
    );
    final semOriginal = latin1.decode(
      await pdf.lista(titulo: 'Resumo', publicacoes: [p, outra]),
    );
    expect(comOriginal, contains('/Subtype/Image'));
    expect(semOriginal, isNot(contains('/Subtype/Image')));
  });

  testWidgets('baixar PDF no detalhe, no resumo e na lista', (tester) async {
    final pdfs = <(String, int)>[];
    await montarApp(tester, pdfsGerados: pdfs);

    // Resumo do dia.
    await tester.tap(find.byTooltip('Mais opções'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Baixar PDF do resumo'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
    expect(pdfs.last.$1, startsWith('Resumo de '));

    // Detalhe.
    await tester.tap(find.byKey(const Key('marca-nova')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detalhe-compartilhar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('compartilhar-pdf')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
    expect(pdfs.last.$1, endsWith('.pdf'));
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();

    // Lista filtrada.
    await irPara(tester, 'Publicações');
    await tester.tap(find.byTooltip('Baixar PDF desta lista'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 800)),
    );
    await tester.pumpAndSettle();
    expect(pdfs.last.$1, 'Publicações de Maria Souza.pdf');
    expect(pdfs, hasLength(3));
  });
}
