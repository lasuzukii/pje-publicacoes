import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Key;
import 'package:pje_publicacoes/data/models/publicacao.dart';
import 'package:pje_publicacoes/features/exportar/pdf_publicacoes.dart';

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
    expect(
      PdfPublicacoes.nomeArquivoPublicacao(p),
      'publicacao-00012345620268260100-2026-12-09.pdf',
    );
  });

  test('PDF de lista e nome de arquivo sem acentos', () async {
    final p = Publicacao.fromJson(publicacaoJson);
    final pdf = await PdfPublicacoes.carregar();
    final bytes = await pdf.lista(
      titulo: 'Resumo de 10/12/2026',
      publicacoes: [p, p],
    );
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(
      PdfPublicacoes.nomeArquivo('Resumo de 10/12/2026'),
      'resumo-de-10-12-2026.pdf',
    );
    expect(
      PdfPublicacoes.nomeArquivo('Prazos urgentes · João'),
      'prazos-urgentes-joao.pdf',
    );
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
    expect(pdfs.last.$1, startsWith('resumo-de-'));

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
    expect(pdfs.last.$1, startsWith('publicacao-'));
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();

    // Lista filtrada.
    await irPara(tester, 'Buscar');
    await tester.tap(find.byTooltip('Baixar PDF desta lista'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 800)),
    );
    await tester.pumpAndSettle();
    expect(pdfs.last.$1, 'publicacoes-de-maria-souza.pdf');
    expect(pdfs, hasLength(3));
  });
}
