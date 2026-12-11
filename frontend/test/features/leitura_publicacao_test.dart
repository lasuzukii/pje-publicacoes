import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/core/ajudas.dart';
import 'package:pje_publicacoes/core/texto.dart';
import 'package:pje_publicacoes/core/texto_formatado.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';
import 'package:pje_publicacoes/features/exportar/pdf_publicacoes.dart';
import 'package:pje_publicacoes/features/perfil/perfil_page.dart';
import 'package:pje_publicacoes/features/publicacoes/publicacao_detalhe_page.dart';

import '../data/modelos_test.dart' show publicacaoJson;
import '../helpers.dart';

/// Leitura da publicação (texto formatado, PDF, partes) e aparência.
void main() {
  setUpAll(prepararFormatos);
  TestWidgetsFlutterBinding.ensureInitialized();

  group('texto', () {
    test('acento minúsculo em palavra maiúscula é corrigido', () {
      expect(
        corrigirCaixa('AçãO TRABALHISTA - RITO ORDINáRIO'),
        'AÇÃO TRABALHISTA - RITO ORDINÁRIO',
      );
      expect(corrigirCaixa('Ação é útil, Ordinário'), 'Ação é útil, Ordinário');
      expect(corrigirCaixa('CONCEIçãO e Él'), 'CONCEIÇÃO e Él');
      expect(
        Publicacao.fromJson({...publicacaoJson, 'classe': 'AçãO'}).classe,
        'AÇÃO',
      );
    });

    test('HTML vira blocos com estilo, alinhamento, recuo e listas', () {
      final b = blocosDoHtml(
        '<p style="text-align:center"><b>DESPACHO</b></p>'
        '<p style="text-indent:2cm; text-align:justify">Vistos. Defiro a '
        '<i>tutela</i>.<br>Intime-se.</p>'
        '<p>&nbsp;</p><p></p>'
        '<ol><li>um</li><li>dois</li></ol>',
      );
      expect(b[0].texto, 'DESPACHO');
      expect(b[0].alinhamento, Alinhamento.centro);
      expect(b[0].titulo, isTrue);
      expect(b[1].texto, 'Vistos. Defiro a tutela.');
      expect(b[1].alinhamento, Alinhamento.justificado);
      expect(b[1].recuo, greaterThan(4));
      expect(b[1].trechos.where((t) => t.italico).single.texto, 'tutela');
      expect(b[2].texto, 'Intime-se.');
      expect(b[3].vazio, isTrue); // um espaçador só
      expect(b[4].marcador, '1.');
      expect(b[5].marcador, '2.');
      expect(b[5].texto, 'dois');
    });

    test('sem HTML, cada linha é um parágrafo', () {
      final b = blocosDaPublicacao('', 'DECISÃO\nPrimeiro.\n\nSegundo.');
      expect(b.map((x) => x.texto), ['DECISÃO', 'Primeiro.', 'Segundo.']);
      expect(b.first.titulo, isTrue);
    });
  });

  test('um só vocativo por "?"', () {
    final vocativo = RegExp(r'\b(doutor|chefe|patrão)\b');
    for (final falas in Ajudas.todas) {
      expect(
        falas
            .map((f) => vocativo.allMatches(f).length)
            .fold(0, (a, b) => a + b),
        1,
        reason: falas.first,
      );
    }
  });

  group('PDF', () {
    test('sai com centenas de partes, texto enorme e símbolos', () async {
      final pdf = await PdfPublicacoes.carregar();
      final p = Publicacao.fromJson({
        ...publicacaoJson,
        'destinatarios': [
          for (var i = 0; i < 300; i++)
            {'nome': 'PARTE $i DA SILVA', 'polo': i.isEven ? 'A' : 'P'},
        ],
        'advogados': [
          for (var i = 0; i < 200; i++)
            {'nome': 'ADVOGADO $i', 'numero_oab': '$i', 'uf_oab': 'SP'},
        ],
        'texto': 'Art. 5º § 2º – “aspas” … 😀 → ½ ${'x' * 3000}',
        'texto_html':
            '<p style="text-indent:2cm;margin-left:20px;text-align:justify">'
            '${'Texto <i>longo</i> — “aspas”. ' * 3000}</p><ul><li>um</li></ul>',
      });
      expect((await pdf.publicacao(p)).length, greaterThan(1000));
      expect(
        (await pdf.lista(titulo: 'x', publicacoes: [p, p])).length,
        greaterThan(1000),
      );
    });
  });

  group('no app', () {
    testWidgets('partes por polo e detalhes ficam no fim, em abas', (
      tester,
    ) async {
      await montarApp(tester);
      await tocarVisivel(tester, find.byKey(const Key('marca-nova')).first);
      expect(find.byKey(const Key('detalhe-texto')), findsOneWidget);
      expect(find.textContaining('polo ativo'), findsNothing);
      final ativo = find.byKey(const Key('secao-polo-A'));
      await tester.scrollUntilVisible(
        ativo,
        200,
        scrollable: find
            .descendant(
              of: find.byType(PublicacaoDetalhePage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('João da Silva'), findsNothing);
      await tester.tap(ativo);
      await tester.pumpAndSettle();
      expect(find.text('João da Silva'), findsOneWidget);
    });

    testWidgets('modo escuro e letra maior no Perfil', (tester) async {
      final sessao = await montarApp(tester);
      await irPara(tester, 'Perfil');
      await tester.scrollUntilVisible(
        find.text('Escuro'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(PerfilPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // Longe da barra de baixo, para o toque não cair nela.
      await tester.drag(
        find
            .descendant(
              of: find.byType(PerfilPage),
              matching: find.byType(Scrollable),
            )
            .first,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Escuro'));
      await tester.pumpAndSettle();
      expect(sessao.modoTema, ThemeMode.dark);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await tester.ensureVisible(find.text('Maior'));
      await tester.tap(find.text('Maior'));
      await tester.pumpAndSettle();
      expect(sessao.tamanhoLetra, 1.3);
    });

    testWidgets('computador: divisória entre lista e publicação arrasta', (
      tester,
    ) async {
      await montarApp(tester, tamanho: computador);
      final divisao = find.byKey(const Key('divisao-lista-detalhe'));
      final antes = tester.getCenter(divisao).dx;
      await tester.drag(divisao, const Offset(150, 0));
      await tester.pumpAndSettle();
      expect(tester.getCenter(divisao).dx, greaterThan(antes + 100));
    });

    testWidgets('computador: barra da tela fica na coluna da lista', (
      tester,
    ) async {
      await montarApp(tester, tamanho: computador);
      final divisao = tester
          .getCenter(find.byKey(const Key('divisao-lista-detalhe')))
          .dx;
      for (final acao in [
        find.byKey(const Key('resumo-atualizar-topo')),
        find.byTooltip('Mais opções'),
      ]) {
        expect(tester.getCenter(acao.first).dx, lessThan(divisao));
      }
      // A publicação aberta fica à direita, com as ações dela.
      await tester.tap(find.byKey(const Key('marca-nova')).first);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byKey(const Key('detalhe-compartilhar'))).dx,
        greaterThan(divisao),
      );
    });

    testWidgets('Exportar baixa o documento original', (tester) async {
      final arquivos = <(String, List<int>)>[];
      await montarApp(tester, arquivosGerados: arquivos);
      await tocarVisivel(tester, find.byKey(const Key('marca-nova')).first);
      await tester.tap(find.byKey(const Key('detalhe-compartilhar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('exportar-original')));
      await tester.pumpAndSettle();
      expect(arquivos, hasLength(1));
      expect(arquivos.single.$1, startsWith('original-'));
      expect(arquivos.single.$1, endsWith('.pdf'));
    });
  });
}
