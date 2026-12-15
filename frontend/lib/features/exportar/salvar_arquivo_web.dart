import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Navegador: compartilha ou baixa o arquivo.
Future<String?> salvarArquivo(Uint8List bytes, String nome, String tipo) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: tipo, name: nome)],
      fileNameOverrides: [nome],
      downloadFallbackEnabled: true,
    ),
  );
  return nome;
}
