import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'baixar_arquivo.dart';

/// Navegador: baixa direto (sem a aba de compartilhar do celular).
Future<ArquivoBaixado?> baixarArquivo(
  List<int> bytes,
  String nome,
  String tipo,
) async {
  final dados = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  final blob = web.Blob(
    [dados.toJS].toJS,
    web.BlobPropertyBag(type: tipo),
  );
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = nome
    ..style.display = 'none';
  web.document.body?.append(a);
  a.click();
  a.remove();
  Future<void>.delayed(
    const Duration(minutes: 1),
    () => web.URL.revokeObjectURL(url),
  );
  return ArquivoBaixado('Downloads/$nome');
}
