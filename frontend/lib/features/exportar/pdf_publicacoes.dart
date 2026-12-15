import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/constantes.dart';
import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../core/texto_formatado.dart';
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
    final normal = await rootBundle.load('assets/fontes/Nunito-Regular.ttf');
    final negrito = await rootBundle.load('assets/fontes/Nunito-Bold.ttf');
    return _cache = PdfPublicacoes._(pw.Font.ttf(normal), pw.Font.ttf(negrito));
  }

  /// Nome legível: "Intimação - 0001234-56.2026.8.26.0100 - 11-12-2026.pdf".
  static String nomeArquivoPublicacao(Publicacao p) {
    final titulo = p.titulo.isEmpty ? 'Publicação' : p.titulo;
    final processo = p.processo.isNotEmpty ? p.processo : 'id ${p.id}';
    final d = p.dataDisponibilizacao;
    final data =
        '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
    return _limpo('$titulo - $processo - $data', 'Publicação');
  }

  /// "Publicações de Maria Souza.pdf" (sem os caracteres que o Windows
  /// não aceita).
  static String nomeArquivo(String base) => _limpo(base, 'Publicações');

  static String _limpo(String nome, String padrao) {
    var t = nome
        .replaceAll(' · ', ' - ')
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.isEmpty) t = padrao;
    if (t.length > 150) t = t.substring(0, 150).trim();
    return '$t.pdf';
  }

  pw.ThemeData get _tema => pw.ThemeData.withFont(
    base: _normal,
    bold: _negrito,
    // Sem Nunito itálica no app: o itálico sai na fonte normal, sem erro.
    italic: _normal,
    boldItalic: _negrito,
  );

  pw.Widget _rodape(pw.Context ctx) => pw.Container(
    alignment: pw.Alignment.centerRight,
    margin: const pw.EdgeInsets.only(top: 8),
    child: pw.Text(
      'Feito com o app ${Constantes.nomeApp} · '
      'página ${ctx.pageNumber} de ${ctx.pagesCount}',
      style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
    ),
  );

  pw.Widget _linha(String rotulo, String valor) =>
      valor.isEmpty ? pw.SizedBox() : _linhas(rotulo, [valor]).first;

  /// Uma linha por valor (rótulo só na primeira). Cada linha é um widget
  /// separado para a lista poder continuar na página seguinte: processos com
  /// centenas de partes não cabiam numa página e o PDF não saía.
  List<pw.Widget> _linhas(String rotulo, List<String> valores) => [
    for (var i = 0; i < valores.length; i++)
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 110,
              child: pw.Text(
                i == 0 ? rotulo : '',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey700,
                ),
              ),
            ),
            pw.Expanded(
              child: pw.Text(
                valores[i],
                style: const pw.TextStyle(fontSize: 10),
              ),
            ),
          ],
        ),
      ),
  ];

  /// Quadro de prazo ou audiência, como no app.
  List<pw.Widget> _quadroPrazo(Publicacao p) {
    final d = encontrarDestaque(p.texto);
    if (d == null) return const [];
    final pr = prazoDe(p);
    return [
      pw.SizedBox(height: 6),
      pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          color: PdfColors.orange50,
          border: pw.Border.all(color: PdfColors.orange300, width: .5),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              d.rotulo,
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.deepOrange900,
              ),
            ),
            if (pr != null && !pr.audiencia && pr.editada)
              pw.Text(
                'Prazo definido no app: ${dataCurta(pr.data)}.',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.deepOrange900,
                ),
              ),
            if (pr != null && !pr.audiencia && pr.confirmado)
              pw.Row(
                children: [
                  pw.Container(
                    width: 7,
                    height: 7,
                    decoration: const pw.BoxDecoration(
                      color: PdfColor.fromInt(0xFF1E9E4A),
                      shape: pw.BoxShape.circle,
                    ),
                  ),
                  pw.SizedBox(width: 4),
                  pw.Text(
                    'Prazo confirmado',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: const PdfColor.fromInt(0xFF1E9E4A),
                    ),
                  ),
                ],
              ),
            if (pr != null && pr.estimada && !pr.confirmado)
              pw.Text(
                'Vence por volta de ${dataCurta(pr.data)}'
                '${pr.regra.isEmpty ? '' : ' (${pr.regra})'}.',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.deepOrange900,
                ),
              ),
            pw.Text(
              'Encontrei isto no texto. Confira antes de contar o prazo.',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
          ],
        ),
      ),
    ];
  }

  /// Texto com a formatação do original (a mesma do app).
  List<pw.Widget> _texto(Publicacao p) {
    final blocos = p.texto.isEmpty && p.textoHtml.isEmpty
        ? [
            const Bloco([Trecho('(sem texto)')]),
          ]
        : blocosDaPublicacao(p.textoHtml, p.texto);
    const tamanho = 10.0;
    return [
      for (final b in blocos)
        if (b.vazio && b.marcador == null)
          pw.SizedBox(height: 6)
        else
          pw.Padding(
            padding: pw.EdgeInsets.only(
              left: b.margem * tamanho,
              bottom: b.titulo ? 4 : 6,
            ),
            child: pw.RichText(
              // span: o parágrafo continua na página seguinte.
              overflow: pw.TextOverflow.span,
              textAlign: switch (b.alinhamento) {
                Alinhamento.centro => pw.TextAlign.center,
                Alinhamento.direita => pw.TextAlign.right,
                Alinhamento.justificado => pw.TextAlign.justify,
                Alinhamento.esquerda => pw.TextAlign.left,
              },
              text: pw.TextSpan(
                style: pw.TextStyle(
                  fontSize: tamanho,
                  lineSpacing: 2,
                  fontWeight: b.titulo ? pw.FontWeight.bold : null,
                ),
                children: [
                  if (b.marcador != null) pw.TextSpan(text: '${b.marcador}  '),
                  if (b.recuo > 0)
                    pw.TextSpan(text: '\u00a0' * (b.recuo * 3).round()),
                  for (final t in b.trechos)
                    pw.TextSpan(
                      text: t.texto,
                      style: pw.TextStyle(
                        fontWeight: t.negrito ? pw.FontWeight.bold : null,
                        fontStyle: t.italico ? pw.FontStyle.italic : null,
                        decoration: t.sublinhado
                            ? pw.TextDecoration.underline
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
    ];
  }

  /// Blocos de uma publicação (usado no PDF individual e nas listas).
  /// Dados da publicação e, depois, o documento original ([original]: uma
  /// imagem por página). Sem original, entra o texto da publicação.
  List<pw.Widget> _blocos(
    Publicacao p, {
    required bool completo,
    List<Uint8List> original = const [],
  }) => [
    pw.Text(
      [
        dataCurta(p.dataDisponibilizacao),
        p.tribunal,
        p.titulo,
      ].where((s) => s.isNotEmpty).join(' · '),
      style: pw.TextStyle(
        fontSize: completo ? 14 : 11,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
    pw.SizedBox(height: 4),
    // Prazo e processo no topo, como no app.
    _linha('Processo', p.processo),
    ..._quadroPrazo(p),
    pw.SizedBox(height: 4),
    _linha('Tribunal', p.tribunal),
    _linha('Órgão', p.orgao),
    _linha('Classe', p.classe),
    _linha('Tipo', p.titulo),
    _linha('Disponibilizada em', dataCurta(p.dataDisponibilizacao)),
    // Uma caixa por anotação (mais antiga primeiro), com autor e data.
    for (final a in p.anotacoes.reversed)
      if (a.texto.isNotEmpty) ...[
        pw.SizedBox(height: 4),
        pw.Container(
          padding: const pw.EdgeInsets.all(6),
          decoration: const pw.BoxDecoration(color: PdfColors.amber50),
          child: pw.Text(
            '${_rotuloAnotacao(a)}: ${a.texto}',
            style: const pw.TextStyle(fontSize: 10),
          ),
        ),
      ],
    if (p.link.isNotEmpty) ...[
      pw.SizedBox(height: 4),
      pw.UrlLink(
        destination: p.link,
        child: pw.Text(
          p.link,
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.blue800),
        ),
      ),
    ],
    pw.SizedBox(height: 6),
    ..._linhas('Polo ativo', [
      for (final d in p.destinatarios)
        if (d.polo == 'A') nomeProprio(d.nome),
    ]),
    ..._linhas('Polo passivo', [
      for (final d in p.destinatarios)
        if (d.polo == 'P') nomeProprio(d.nome),
    ]),
    ..._linhas('Outras partes', [
      for (final d in p.destinatarios)
        if (d.polo != 'A' && d.polo != 'P') nomeProprio(d.nome),
    ]),
    ..._linhas('Advogados', [
      for (final a in p.advogados)
        a.oab.isEmpty
            ? nomeProprio(a.nome)
            : '${nomeProprio(a.nome)} — ${a.oab}',
    ]),
    pw.SizedBox(height: 10),
    pw.Text(
      original.isEmpty ? 'Texto da publicação' : 'Documento original',
      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
    ),
    pw.SizedBox(height: 4),
    if (original.isEmpty)
      ..._texto(p)
    else
      for (final pagina in original) ..._paginaOriginal(pagina),
  ];

  /// Uma página do original, do tamanho que couber na folha.
  List<pw.Widget> _paginaOriginal(Uint8List png) {
    try {
      return [
        pw.Container(
          alignment: pw.Alignment.center,
          margin: const pw.EdgeInsets.only(bottom: 6),
          constraints: const pw.BoxConstraints(maxHeight: 700),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: .5),
          ),
          child: pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.contain),
        ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// PDF de uma publicação com a anotação e os anexos: fotos entram como
  /// imagem; documentos aparecem pelo nome (vão junto no ZIP da pasta).
  Future<List<int>> publicacao(
    Publicacao p, {
    List<(Anexo, Uint8List)> anexos = const [],
    List<Uint8List> original = const [],
  }) {
    final doc = pw.Document(
      theme: _tema,
      title: p.titulo,
      author: Constantes.nomeApp,
    );
    final baixados = {for (final (a, b) in anexos) a.id: b};
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        footer: _rodape,
        build: (_) => [
          ..._blocos(p, completo: true, original: original),
          if (p.anexos.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'Anexos',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            for (final a in p.anexos) ..._anexo(a, baixados[a.id]),
          ],
        ],
      ),
    );
    return doc.save();
  }

  List<pw.Widget> _anexo(Anexo a, Uint8List? bytes) {
    final legenda = pw.Text(
      '${a.nome} (${a.tamanhoLegivel})',
      style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
    );
    if (a.imagem && bytes != null) {
      try {
        return [
          pw.Container(
            margin: const pw.EdgeInsets.only(top: 6, bottom: 2),
            constraints: const pw.BoxConstraints(maxHeight: 420),
            child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain),
          ),
          legenda,
        ];
      } catch (_) {}
    }
    return [
      pw.Bullet(
        text: bytes == null && a.imagem
            ? '${a.nome} (${a.tamanhoLegivel}) — não consegui baixar a imagem'
            : '${a.nome} (${a.tamanhoLegivel})',
        style: const pw.TextStyle(fontSize: 10),
      ),
    ];
  }

  /// Lista (resumo do dia, pasta ou resultado filtrado): os dados de cada
  /// publicação seguidos do documento original ([originais], por id; sem
  /// ele, o texto), uma depois da outra, separadas por uma barra.
  Future<List<int>> lista({
    required String titulo,
    String subtitulo = '',
    required List<Publicacao> publicacoes,
    Map<int, List<Uint8List>> originais = const {},
  }) {
    final doc = pw.Document(
      theme: _tema,
      title: titulo,
      author: Constantes.nomeApp,
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        footer: _rodape,
        build: (_) => [
          pw.Text(
            titulo,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          if (subtitulo.isNotEmpty)
            pw.Text(
              subtitulo,
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800),
            ),
          pw.Text(
            plural(publicacoes.length, 'publicação', 'publicações'),
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800),
          ),
          pw.Divider(),
          if (publicacoes.isEmpty) pw.Text('Nenhuma publicação.'),
          for (final (i, p) in publicacoes.indexed) ...[
            if (i > 0) pw.Divider(thickness: 2, color: PdfColors.grey600),
            ..._blocos(
              p,
              completo: false,
              original: originais[p.id] ?? const [],
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static String _rotuloAnotacao(Anotacao a) {
    final partes = [
      if (a.autor case final autor? when autor.nome.isNotEmpty) autor.nome,
      if (a.criadoEm case final d?) dataHora(d.toLocal()),
    ];
    return partes.isEmpty ? 'Anotação' : 'Anotação (${partes.join(', ')})';
  }
}
