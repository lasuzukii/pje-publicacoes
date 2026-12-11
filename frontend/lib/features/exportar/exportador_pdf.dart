import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/publicacao.dart';
import '../../shared/widgets/estados.dart';
import 'pdf_publicacoes.dart';
import 'salvar_arquivo_io.dart'
    if (dart.library.js_interop) 'salvar_arquivo_web.dart'
    as arquivos;
import 'salvar_pdf_io.dart'
    if (dart.library.js_interop) 'salvar_pdf_web.dart'
    as plataforma;

typedef SalvarArquivo = Future<String?> Function(Uint8List bytes, String nome);
typedef SalvarArquivoTipo = Future<String?> Function(
  Uint8List bytes,
  String nome,
  String tipo,
);

/// Baixa os bytes de um anexo (para pôr no ZIP).
typedef BaixarAnexo = Future<Uint8List> Function(Publicacao p, Anexo a);

/// Baixa o documento original (PDF oficial) da publicação.
typedef BaixarOriginal = Future<Uint8List> Function(Publicacao p);

/// Gera o PDF e entrega ao usuário. [salvar] pode ser trocado nos testes.
class ExportadorPdf {
  ExportadorPdf({
    SalvarArquivo? salvar,
    SalvarArquivo? baixar,
    SalvarArquivoTipo? salvarArquivo,
    bool? podeCompartilhar,
  }) : _salvar = salvar ?? plataforma.salvarPdf,
       _baixar = baixar ?? salvar ?? plataforma.baixarPdf,
       _salvarArquivo = salvarArquivo ?? arquivos.salvarArquivo,
       podeCompartilhar =
           podeCompartilhar ?? plataforma.podeCompartilharArquivo;

  final SalvarArquivo _baixar;

  /// No celular o PDF pode ir direto para outro app (WhatsApp, e-mail...).
  final bool podeCompartilhar;

  final SalvarArquivo _salvar;
  final SalvarArquivoTipo _salvarArquivo;

  /// Entrega um arquivo qualquer (anexo baixado, ZIP).
  Future<String?> arquivo(
    BuildContext context,
    Uint8List bytes,
    String nome, {
    String tipo = 'application/octet-stream',
  }) async {
    final onde = await _salvarArquivo(bytes, nome, tipo);
    if (context.mounted && onde != null) mostrarAviso(context, 'Pronto: $onde');
    return onde;
  }

  /// ZIP com a lista em PDF, um PDF por publicação (com anotação), o
  /// documento original de cada uma (pasta `originais/`) e os anexos.
  /// Original ou anexo que não der para baixar fica de fora e é avisado.
  Future<void> zip(
    BuildContext context, {
    required String titulo,
    String subtitulo = '',
    required List<Publicacao> publicacoes,
    required BaixarAnexo baixarAnexo,
    BaixarOriginal? baixarOriginal,
  }) async {
    mostrarAviso(context, 'Preparando o ZIP, patrão...');
    var anexosFora = 0;
    var originaisFora = 0;
    try {
      final pdf = await PdfPublicacoes.carregar();
      final zip = Archive();
      final base = PdfPublicacoes.nomeArquivo(titulo).replaceAll('.pdf', '');
      zip.addFile(
        ArchiveFile.bytes(
          '$base/00-lista.pdf',
          await pdf.lista(
            titulo: titulo,
            subtitulo: subtitulo,
            publicacoes: publicacoes,
          ),
        ),
      );
      for (final p in publicacoes) {
        final nomePdf = PdfPublicacoes.nomeArquivoPublicacao(p);
        zip.addFile(
          ArchiveFile.bytes('$base/$nomePdf', await pdf.publicacao(p)),
        );
        final pasta = nomePdf.replaceAll('.pdf', '');
        if (baixarOriginal != null) {
          try {
            final bytes = await baixarOriginal(p);
            zip.addFile(ArchiveFile.bytes('$base/originais/$nomePdf', bytes));
          } catch (_) {
            originaisFora++;
          }
        }
        for (final a in p.anexos) {
          try {
            final bytes = await baixarAnexo(p, a);
            zip.addFile(
              ArchiveFile.bytes('$base/anexos/$pasta/${a.id}-${a.nome}', bytes),
            );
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
        mostrarAviso(context, textoZipPronto(onde, anexosFora, originaisFora));
      }
    } catch (_) {
      if (context.mounted) {
        mostrarAviso(context, 'Não foi possível gerar o ZIP.', erro: true);
      }
    }
  }

  static ExportadorPdf de(BuildContext context) =>
      context.read<ExportadorPdf>();

  Future<void> _entregar(
    BuildContext context,
    Future<List<int>> Function(PdfPublicacoes) gerar,
    String nome, {
    bool baixar = false,
  }) async {
    mostrarAviso(context, 'Gerando o PDF...');
    try {
      final pdf = await PdfPublicacoes.carregar();
      final bytes = Uint8List.fromList(await gerar(pdf));
      final onde = await (baixar ? _baixar : _salvar)(bytes, nome);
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
  /// [baixar]: guarda no aparelho em vez de compartilhar.
  Future<void> publicacao(
    BuildContext context,
    Publicacao p, {
    BaixarAnexo? baixarAnexo,
    bool baixar = false,
  }) => _entregar(
    context,
    (pdf) async {
      final anexos = <(Anexo, Uint8List)>[];
      if (baixarAnexo != null) {
        for (final a in p.anexos.where((a) => a.imagem)) {
          try {
            anexos.add((a, await baixarAnexo(p, a)));
          } catch (_) {}
        }
      }
      return pdf.publicacao(p, anexos: anexos);
    },
    PdfPublicacoes.nomeArquivoPublicacao(p),
    baixar: baixar,
  );

  Future<void> lista(
    BuildContext context, {
    required String titulo,
    String subtitulo = '',
    required List<Publicacao> publicacoes,
  }) => _entregar(
    context,
    (pdf) => pdf.lista(
      titulo: titulo,
      subtitulo: subtitulo,
      publicacoes: publicacoes,
    ),
    PdfPublicacoes.nomeArquivo(titulo),
  );
}

/// Aviso de ZIP pronto, explicando o que ficou de fora.
String textoZipPronto(String onde, int anexosFora, int originaisFora) {
  final fora = [
    if (originaisFora == 1) '1 original não está disponível no PJe',
    if (originaisFora > 1)
      '$originaisFora originais não estão disponíveis no PJe',
    if (anexosFora == 1) '1 anexo ficou de fora (precisa de internet)',
    if (anexosFora > 1)
      '$anexosFora anexos ficaram de fora (precisa de internet)',
  ];
  return fora.isEmpty
      ? 'ZIP pronto: $onde'
      : 'ZIP pronto: $onde. ${fora.join('; ')}.';
}
