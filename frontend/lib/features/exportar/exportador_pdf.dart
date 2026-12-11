import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/publicacao.dart';
import '../../shared/widgets/estados.dart';
import 'pdf_publicacoes.dart';
import 'salvar_pdf_io.dart' if (dart.library.js_interop) 'salvar_pdf_web.dart'
    as plataforma;

typedef SalvarArquivo = Future<String?> Function(Uint8List bytes, String nome);

/// Gera o PDF e entrega ao usuário. [salvar] pode ser trocado nos testes.
class ExportadorPdf {
  ExportadorPdf({SalvarArquivo? salvar}) : _salvar = salvar ?? plataforma.salvarPdf;

  final SalvarArquivo _salvar;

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

  Future<void> publicacao(BuildContext context, Publicacao p) => _entregar(
      context, (pdf) => pdf.publicacao(p), PdfPublicacoes.nomeArquivoPublicacao(p));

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
