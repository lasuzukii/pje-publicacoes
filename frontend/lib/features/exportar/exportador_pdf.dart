import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/dossie_processo.dart';
import '../../data/models/publicacao.dart';
import '../sessao/sessao_controller.dart';
import '../../shared/widgets/estados.dart';
import 'baixar_arquivo.dart';
import 'baixar_arquivo_io.dart'
    if (dart.library.js_interop) 'baixar_arquivo_web.dart'
    as downloads;
import 'pdf_publicacoes.dart';
import 'rasterizar_pdf.dart';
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

/// Guarda o arquivo no aparelho sem abrir a aba de compartilhar.
typedef BaixarArquivo = Future<ArquivoBaixado?> Function(
  List<int> bytes,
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
    BaixarArquivo? baixarArquivo,
    bool? podeCompartilhar,
    Future<void> Function(Uint8List bytes, String nome)? imprimir,
  }) : _imprimir =
           imprimir ??
           ((bytes, nome) =>
               Printing.layoutPdf(onLayout: (_) async => bytes, name: nome)),
       _salvar = salvar ?? plataforma.salvarPdf,
       _baixar = baixar ?? salvar,
       _salvarArquivo = salvarArquivo ?? arquivos.salvarArquivo,
       _baixarArquivo =
           baixarArquivo ??
           (salvarArquivo == null
               ? downloads.baixarArquivo
               : (bytes, nome, tipo) async {
                   final onde = await salvarArquivo(
                     Uint8List.fromList(bytes),
                     nome,
                     tipo,
                   );
                   return onde == null ? null : ArquivoBaixado(onde);
                 }),
       podeCompartilhar =
           podeCompartilhar ?? plataforma.podeCompartilharArquivo;

  /// Abre a janela de impressão (trocada nos testes).
  final Future<void> Function(Uint8List bytes, String nome) _imprimir;

  /// Só nos testes: troca o "Baixar PDF".
  final SalvarArquivo? _baixar;
  final BaixarArquivo _baixarArquivo;

  /// No celular o PDF pode ir direto para outro app (WhatsApp, e-mail...).
  final bool podeCompartilhar;

  final SalvarArquivo _salvar;
  final SalvarArquivoTipo _salvarArquivo;

  /// Entrega um arquivo qualquer (anexo aberto pela anotação).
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

  /// Baixa direto para o aparelho (pasta Downloads no celular), sem a aba
  /// de compartilhar, e oferece "Abrir". [aviso] recebe onde ficou.
  Future<String?> baixar(
    BuildContext context,
    List<int> bytes,
    String nome, {
    String tipo = 'application/octet-stream',
    String Function(String onde)? aviso,
  }) async {
    final r = await _baixarArquivo(bytes, nome, tipo);
    if (!context.mounted) return r?.onde;
    if (r == null) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      return null;
    }
    final abrir = r.abrir;
    mostrarAviso(
      context,
      aviso?.call(r.onde) ?? 'Baixado em ${r.onde}',
      rotuloAcao: abrir == null ? null : 'Abrir',
      acao: abrir == null ? null : () => abrir(),
    );
    return r.onde;
  }

  /// ZIP só com os documentos originais (PDF oficial do Diário), cada um
  /// nomeado com o título e o número do processo
  /// ([nomeArquivoOriginal]). O ZIP leva a data e o horário ([nomeZip]). Original que não der para baixar fica de fora
  /// e é avisado. [subtitulo] e [baixarAnexo] ficam por compatibilidade.
  Future<void> zip(
    BuildContext context, {
    required String titulo,
    String subtitulo = '',
    required List<Publicacao> publicacoes,
    BaixarAnexo? baixarAnexo,
    BaixarOriginal? baixarOriginal,
  }) async {
    if (baixarOriginal == null) {
      mostrarAviso(
        context,
        'Os documentos originais precisam do servidor, chefe.',
        erro: true,
      );
      return;
    }
    mostrarAviso(context, 'Baixando os documentos originais, chefe...');
    var originaisFora = 0;
    try {
      final zip = Archive();
      final base = nomeZip(DateTime.now());
      final usados = <String>{};
      for (final p in publicacoes) {
        try {
          final bytes = await baixarOriginal(p);
          zip.addFile(
            ArchiveFile.bytes(
              '$base/${nomeUnico(nomeArquivoOriginal(p), usados)}',
              bytes,
            ),
          );
        } catch (_) {
          originaisFora++;
        }
      }
      if (!context.mounted) return;
      if (zip.isEmpty) {
        mostrarAviso(
          context,
          publicacoes.length == 1
              ? 'O PJe não entregou o documento original desta publicação.'
              : 'O PJe não entregou nenhum dos documentos originais.',
          erro: true,
        );
        return;
      }
      final bytes = ZipEncoder().encodeBytes(zip);
      await baixar(
        context,
        bytes,
        '$base.zip',
        tipo: 'application/zip',
        aviso: (onde) => textoZipPronto(onde, 0, originaisFora),
      );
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
      if (!context.mounted) return;
      if (baixar && _baixar == null) {
        await this.baixar(
          context,
          bytes,
          nome,
          tipo: 'application/pdf',
          aviso: (onde) => 'PDF baixado em $onde',
        );
        return;
      }
      final onde = await (baixar ? _baixar! : _salvar)(bytes, nome);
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

  /// Páginas do documento original como imagens; vazio quando não há
  /// original (o PDF usa o texto da publicação no lugar).
  static Future<List<Uint8List>> paginasDoOriginal(
    Publicacao p,
    BaixarOriginal? baixarOriginal,
  ) async {
    if (baixarOriginal == null) return const [];
    try {
      final pdf = await baixarOriginal(p);
      return await rasterizarPdf(pdf).toList();
    } catch (_) {
      return const [];
    }
  }

  /// PDF da publicação com anotação, anexos (baixados por [baixarAnexo]) e o
  /// documento original ([baixarOriginal]).
  /// [baixar]: guarda no aparelho em vez de compartilhar.
  Future<void> publicacao(
    BuildContext context,
    Publicacao p, {
    BaixarAnexo? baixarAnexo,
    BaixarOriginal? baixarOriginal,
    bool baixar = false,
    ExtrasProcesso extras = const ExtrasProcesso(),
  }) {
    final escala = _escala(context);
    return _entregar(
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
        return pdf.publicacao(
          p,
          anexos: anexos,
          original: await paginasDoOriginal(p, baixarOriginal),
          extras: extras,
          escala: escala,
        );
      },
      PdfPublicacoes.nomeArquivoPublicacao(p),
      baixar: baixar,
    );
  }

  /// "Imprimir": gera o PDF da publicação e abre a impressão do navegador.
  Future<void> imprimir(
    BuildContext context,
    Publicacao p, {
    BaixarAnexo? baixarAnexo,
    BaixarOriginal? baixarOriginal,
    ExtrasProcesso extras = const ExtrasProcesso(),
  }) async {
    final escala = _escala(context);
    mostrarAviso(context, 'Preparando para imprimir...');
    try {
      final pdf = await PdfPublicacoes.carregar();
      final anexos = <(Anexo, Uint8List)>[];
      if (baixarAnexo != null) {
        for (final a in p.anexos.where((a) => a.imagem)) {
          try {
            anexos.add((a, await baixarAnexo(p, a)));
          } catch (_) {}
        }
      }
      final bytes = Uint8List.fromList(
        await pdf.publicacao(
          p,
          anexos: anexos,
          original: await paginasDoOriginal(p, baixarOriginal),
          extras: extras,
          escala: escala,
        ),
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      await _imprimir(bytes, PdfPublicacoes.nomeArquivoPublicacao(p));
    } catch (_) {
      if (context.mounted) {
        mostrarAviso(context, 'Não consegui abrir a impressão.', erro: true);
      }
    }
  }

  Future<void> lista(
    BuildContext context, {
    required String titulo,
    String subtitulo = '',
    required List<Publicacao> publicacoes,
    BaixarOriginal? baixarOriginal,
  }) {
    final escala = _escala(context);
    return _entregar(context, (pdf) async {
      final originais = <int, List<Uint8List>>{};
      for (final p in publicacoes) {
        final paginas = await paginasDoOriginal(p, baixarOriginal);
        if (paginas.isNotEmpty) originais[p.id] = paginas;
      }
      return pdf.lista(
        titulo: titulo,
        subtitulo: subtitulo,
        publicacoes: publicacoes,
        originais: originais,
        escala: escala,
      );
    }, PdfPublicacoes.nomeArquivo(titulo));
  }

  /// Tamanho da letra do Perfil (1 = normal), para o PDF sair no mesmo
  /// tamanho do app. Sem sessão (testes), 1.
  static double _escala(BuildContext context) {
    try {
      return context.read<SessaoController>().tamanhoLetra.clamp(0.9, 1.4);
    } catch (_) {
      return 1;
    }
  }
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

/// Nome do documento original: título e número do processo, ex.
/// "Intimação - Despacho - 0001234-56.2026.8.26.0100.pdf". Sem os
/// caracteres que o Windows não aceita.
String nomeArquivoOriginal(Publicacao p) {
  final titulo = p.titulo.isEmpty ? 'Publicação' : p.titulo;
  final processo = p.processo.isNotEmpty ? p.processo : 'id ${p.id}';
  final nome = '$titulo - $processo'
      .replaceAll(' · ', ' - ')
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '-')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final curto = nome.length > 150 ? nome.substring(0, 150).trim() : nome;
  return '$curto.pdf';
}

/// [nome] ou "nome (2).pdf", "nome (3).pdf"... se já foi usado no ZIP.
String nomeUnico(String nome, Set<String> usados) {
  var n = 1;
  var candidato = nome;
  final ponto = nome.lastIndexOf('.');
  final base = ponto < 0 ? nome : nome.substring(0, ponto);
  final ext = ponto < 0 ? '' : nome.substring(ponto);
  while (!usados.add(candidato.toLowerCase())) {
    n++;
    candidato = '$base ($n)$ext';
  }
  return candidato;
}

/// Nome do ZIP (sem ".zip"): data e horário em que foi gerado, ex.
/// "11-12-2026 20h13" (sem ":" e "/", que o Windows não aceita).
String nomeZip(DateTime quando) {
  String d(int n) => n.toString().padLeft(2, '0');
  return '${d(quando.day)}-${d(quando.month)}-${quando.year} '
      '${d(quando.hour)}h${d(quando.minute)}';
}
