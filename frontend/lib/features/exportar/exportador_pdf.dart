import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/publicacao.dart';
import '../../shared/widgets/estados.dart';
import 'pdf_publicacoes.dart';
import 'salvar_arquivo_io.dart'
    if (dart.library.js_interop) 'salvar_arquivo_web.dart' as arquivos;
import 'salvar_pdf_io.dart' if (dart.library.js_interop) 'salvar_pdf_web.dart'
    as plataforma;

typedef SalvarArquivo = Future<String?> Function(Uint8List bytes, String nome);
typedef SalvarArquivoTipo = Future<String?> Function(
    Uint8List bytes, String nome, String tipo);

/// Baixa os bytes de um anexo (para pôr no ZIP).
typedef BaixarAnexo = Future<Uint8List> Function(Publicacao p, Anexo a);

/// Gera o PDF e entrega ao usuário. [salvar] pode ser trocado nos testes.
class ExportadorPdf {
  ExportadorPdf({SalvarArquivo? salvar, SalvarArquivoTipo? salvarArquivo})
      : _salvar = salvar ?? plataforma.salvarPdf,
        _salvarArquivo = salvarArquivo ?? arquivos.salvarArquivo;

  final SalvarArquivo _salvar;
  final SalvarArquivoTipo _salvarArquivo;

  /// Entrega um arquivo qualquer (anexo baixado, ZIP).
  Future<String?> arquivo(BuildContext context, Uint8List bytes, String nome,
      {String tipo = 'application/octet-stream'}) async {
    final onde = await _salvarArquivo(bytes, nome, tipo);
    if (context.mounted && onde != null) mostrarAviso(context, 'Pronto: $onde');
    return onde;
  }

  /// ZIP com a lista em PDF, um PDF por publicação e os anexos de cada uma.
  /// Anexo que não der para baixar (sem internet) fica de fora e é avisado.
  Future<void> zip(BuildContext context,
      {required String titulo,
      String subtitulo = '',
      required List<Publicacao> publicacoes,
      required BaixarAnexo baixarAnexo}) async {
    mostrarAviso(context, 'Preparando o ZIP, chefe...');
    var anexosFora = 0;
    try {
      final pdf = await PdfPublicacoes.carregar();
      final zip = Archive();
      final base = PdfPublicacoes.nomeArquivo(titulo).replaceAll('.pdf', '');
      zip.addFile(ArchiveFile.bytes('$base/00-lista.pdf',
          await pdf.lista(titulo: titulo, subtitulo: subtitulo, publicacoes: publicacoes)));
      for (final p in publicacoes) {
        final nomePdf = PdfPublicacoes.nomeArquivoPublicacao(p);
        zip.addFile(ArchiveFile.bytes('$base/$nomePdf', await pdf.publicacao(p)));
        final pasta = nomePdf.replaceAll('.pdf', '');
        for (final a in p.anexos) {
          try {
            final bytes = await baixarAnexo(p, a);
            zip.addFile(ArchiveFile.bytes('$base/anexos/$pasta/${a.id}-${a.nome}', bytes));
          } catch (_) {
            anexosFora++;
          }
        }
      }
      final bytes = ZipEncoder().encodeBytes(zip);
      if (!context.mounted) return;
      final onde = await _salvarArquivo(bytes, '$base.zip', 'application/zip');
      if (!context.mounted) return;
      if (onde == null) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
      } else {
        mostrarAviso(
            context,
            anexosFora == 0
                ? 'ZIP pronto: $onde'
                : 'ZIP pronto: $onde. $anexosFora anexo(s) ficaram de fora '
                    '(precisa de internet).');
      }
    } catch (_) {
      if (context.mounted) {
        mostrarAviso(context, 'Não foi possível gerar o ZIP.', erro: true);
      }
    }
  }

  static ExportadorPdf de(BuildContext context) => context.read<ExportadorPdf>();

  Future<void> _entregar(BuildContext context, Future<List<int>> Function(PdfPublicacoes) gerar,
      String nome) async {
    mostrarAviso(context, 'Gerando o PDF...');
    try {
      final pdf = await PdfPublicacoes.carregar();
      final bytes = Uint8List.fromList(await gerar(pdf));
      final onde = await _salvar(bytes, nome);
      if (!context.mounted) return;
      if (onde == null) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
      } else {
        mostrarAviso(context, 'PDF pronto: $onde');
      }
    } catch (_) {
      if (context.mounted) {
        mostrarAviso(context, 'Não foi possível gerar o PDF.', erro: true);
      }
    }
  }

  /// PDF da publicação com anotação e anexos (baixados por [baixarAnexo]).
  Future<void> publicacao(BuildContext context, Publicacao p,
          {BaixarAnexo? baixarAnexo}) =>
      _entregar(context, (pdf) async {
        final anexos = <(Anexo, Uint8List)>[];
        if (baixarAnexo != null) {
          for (final a in p.anexos.where((a) => a.imagem)) {
            try {
              anexos.add((a, await baixarAnexo(p, a)));
            } catch (_) {}
          }
        }
        return pdf.publicacao(p, anexos: anexos);
      }, PdfPublicacoes.nomeArquivoPublicacao(p));

  Future<void> lista(BuildContext context,
          {required String titulo,
          String subtitulo = '',
          required List<Publicacao> publicacoes}) =>
      _entregar(
        context,
        (pdf) => pdf.lista(titulo: titulo, subtitulo: subtitulo, publicacoes: publicacoes),
        PdfPublicacoes.nomeArquivo(titulo),
      );
}
