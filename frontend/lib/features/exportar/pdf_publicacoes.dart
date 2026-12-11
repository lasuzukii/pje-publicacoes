import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/constantes.dart';
import '../../core/formatos.dart';
import '../../core/texto.dart';
import '../../data/models/publicacao.dart';

/// Gera os PDFs no próprio aparelho (funciona offline e em todas as
/// plataformas). Fonte embutida para os acentos saírem certos.
class PdfPublicacoes {
  PdfPublicacoes._(this._normal, this._negrito);

  final pw.Font _normal;
  final pw.Font _negrito;

  static PdfPublicacoes? _cache;

  static Future<PdfPublicacoes> carregar() async {
    if (_cache != null) return _cache!;
    final normal = await rootBundle.load('assets/fontes/DejaVuSans.ttf');
    final negrito = await rootBundle.load('assets/fontes/DejaVuSans-Bold.ttf');
    return _cache = PdfPublicacoes._(pw.Font.ttf(normal), pw.Font.ttf(negrito));
  }

  static String nomeArquivoPublicacao(Publicacao p) {
    final n = somenteDigitos(p.numeroProcesso);
    return 'publicacao-${n.isEmpty ? p.id : n}-${dataApi(p.dataDisponibilizacao)}.pdf';
  }

  static String nomeArquivo(String base) {
    final limpo = normalizar(base)
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return '${limpo.isEmpty ? 'publicacoes' : limpo}.pdf';
  }

  pw.ThemeData get _tema => pw.ThemeData.withFont(base: _normal, bold: _negrito);

  pw.Widget _rodape(pw.Context ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 8),
        child: pw.Text(
          '${Constantes.nomeApp} · Fonte: ${Constantes.fonteDados} · gerado em ${dataHora(DateTime.now())} · '
          'página ${ctx.pageNumber} de ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
      );

  pw.Widget _linha(String rotulo, String valor) => valor.isEmpty
      ? pw.SizedBox()
      : pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(
                width: 110,
                child: pw.Text(rotulo,
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700))),
            pw.Expanded(child: pw.Text(valor, style: const pw.TextStyle(fontSize: 10))),
          ]),
        );

  /// Blocos de uma publicação (usado no PDF individual e nas listas).
  List<pw.Widget> _blocos(Publicacao p, {required bool completo}) => [
        pw.Text(
          [dataCurta(p.dataDisponibilizacao), p.tribunal, p.titulo]
              .where((s) => s.isNotEmpty)
              .join(' · '),
          style: pw.TextStyle(fontSize: completo ? 14 : 11, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        _linha('Processo', p.processo),
        _linha('Tribunal', p.tribunal),
        _linha('Órgão', p.orgao),
        _linha('Classe', p.classe),
        _linha('Tipo', p.titulo),
        _linha('Disponibilizada em', dataCurta(p.dataDisponibilizacao)),
        _linha(
            'Partes',
            p.destinatarios
                .map((d) => d.poloDescricao.isEmpty ? d.nome : '${d.nome} (${d.poloDescricao.toLowerCase()})')
                .join('\n')),
        _linha('Advogados',
            p.advogados.map((a) => a.oab.isEmpty ? a.nome : '${a.nome} — ${a.oab}').join('\n')),
        pw.SizedBox(height: 6),
        if (completo) pw.Text('Texto da publicação', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        if (completo) pw.SizedBox(height: 4),
        for (final par in (p.texto.isEmpty ? '(sem texto)' : p.texto).split(RegExp(r'\n+')))
          pw.Paragraph(
              text: par.trim(),
              style: pw.TextStyle(fontSize: 10, lineSpacing: 2),
              margin: const pw.EdgeInsets.only(bottom: 4)),
        if (p.nota.isNotEmpty) ...[
          pw.SizedBox(height: 4),
          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: const pw.BoxDecoration(color: PdfColors.amber50),
            child: pw.Text('Minha anotação: ${p.nota}', style: const pw.TextStyle(fontSize: 10)),
          ),
        ],
        if (p.link.isNotEmpty) ...[
          pw.SizedBox(height: 4),
          pw.UrlLink(
            destination: p.link,
            child: pw.Text(p.link,
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.blue800)),
          ),
        ],
      ];

  Future<List<int>> publicacao(Publicacao p) {
    final doc = pw.Document(theme: _tema, title: p.titulo, author: Constantes.nomeApp);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      footer: _rodape,
      build: (_) => _blocos(p, completo: true),
    ));
    return doc.save();
  }

  /// Lista (resumo do dia, pasta ou resultado filtrado), com o texto inteiro
  /// de cada publicação.
  Future<List<int>> lista({
    required String titulo,
    String subtitulo = '',
    required List<Publicacao> publicacoes,
  }) {
    final doc = pw.Document(theme: _tema, title: titulo, author: Constantes.nomeApp);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      footer: _rodape,
      build: (_) => [
        pw.Text(titulo, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        if (subtitulo.isNotEmpty)
          pw.Text(subtitulo, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
        pw.Text(plural(publicacoes.length, 'publicação', 'publicações'),
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
        pw.Divider(),
        if (publicacoes.isEmpty) pw.Text('Nenhuma publicação.'),
        for (final p in publicacoes) ...[
          ..._blocos(p, completo: false),
          pw.Divider(color: PdfColors.grey400),
        ],
      ],
    ));
    return doc.save();
  }
}
