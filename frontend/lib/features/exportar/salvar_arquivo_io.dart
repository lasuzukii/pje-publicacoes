import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:share_plus/share_plus.dart';

/// Windows/macOS/Linux: janela "Salvar como". Android/iOS: menu de
/// compartilhar (salvar em Arquivos, enviar por e-mail/WhatsApp...).
/// Devolve onde salvou, ou null se cancelou.
Future<String?> salvarArquivo(Uint8List bytes, String nome, String tipo) async {
  final ponto = nome.lastIndexOf('.');
  final extensao = ponto < 0 ? '' : nome.substring(ponto + 1).toLowerCase();
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    final local = await getSaveLocation(
      suggestedName: nome,
      acceptedTypeGroups: [
        if (extensao.isNotEmpty)
          XTypeGroup(label: extensao.toUpperCase(), extensions: [extensao]),
      ],
    );
    if (local == null) return null;
    var caminho = local.path;
    if (extensao.isNotEmpty && !caminho.toLowerCase().endsWith('.$extensao')) {
      caminho = '$caminho.$extensao';
    }
    await File(caminho).writeAsBytes(bytes);
    return caminho;
  }
  final r = await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: tipo, name: nome)],
      fileNameOverrides: [nome],
    ),
  );
  return r.status == ShareResultStatus.dismissed ? null : nome;
}
