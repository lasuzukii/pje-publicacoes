import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:printing/printing.dart';

/// Windows/macOS/Linux: janela "Salvar como". Android/iOS: menu de
/// compartilhar (salvar em Arquivos, enviar por e-mail/WhatsApp...).
/// Devolve onde salvou, ou null se cancelou.
Future<String?> salvarPdf(Uint8List bytes, String nome) async {
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    final local = await getSaveLocation(
      suggestedName: nome,
      acceptedTypeGroups: const [
        XTypeGroup(label: 'PDF', extensions: ['pdf']),
      ],
    );
    if (local == null) return null;
    var caminho = local.path;
    if (!caminho.toLowerCase().endsWith('.pdf')) caminho = '$caminho.pdf';
    await File(caminho).writeAsBytes(bytes);
    return caminho;
  }
  final ok = await Printing.sharePdf(bytes: bytes, filename: nome);
  return ok ? nome : null;
}

/// "Baixar PDF": no computador, janela "Salvar como"; no celular, a tela do
/// sistema que salva o PDF no aparelho (Salvar como PDF).
Future<String?> baixarPdf(Uint8List bytes, String nome) async {
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    return salvarPdf(bytes, nome);
  }
  final ok = await Printing.layoutPdf(onLayout: (_) async => bytes, name: nome);
  return ok ? nome : null;
}

/// Só no celular dá para mandar o arquivo direto para outro app.
bool get podeCompartilharArquivo => Platform.isAndroid || Platform.isIOS;
