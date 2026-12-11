import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Navegador: baixa o arquivo.
Future<String?> salvarPdf(Uint8List bytes, String nome) async {
  await Printing.sharePdf(bytes: bytes, filename: nome);
  return nome;
}

bool get podeCompartilharArquivo => false;
