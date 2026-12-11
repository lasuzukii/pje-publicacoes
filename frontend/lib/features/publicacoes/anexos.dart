import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

/// Arquivo escolhido para anexar.
typedef ArquivoEscolhido = ({String nome, Uint8List bytes, String tipo});

/// Abre o seletor de arquivos (trocado nos testes).
Future<ArquivoEscolhido?> Function() escolherArquivoParaAnexar =
    _escolherArquivo;

const _tiposAnexo = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'heic': 'image/heic',
  'gif': 'image/gif',
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'odt': 'application/vnd.oasis.opendocument.text',
  'txt': 'text/plain',
};

String tipoDoArquivo(String nome) {
  final i = nome.lastIndexOf('.');
  return _tiposAnexo[i < 0 ? '' : nome.substring(i + 1).toLowerCase()] ??
      'application/octet-stream';
}

Future<ArquivoEscolhido?> _escolherArquivo() async {
  final f = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Fotos',
        extensions: ['jpg', 'jpeg', 'png', 'webp', 'heic', 'gif'],
      ),
      XTypeGroup(
        label: 'Documentos',
        extensions: ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'odt', 'txt'],
      ),
    ],
  );
  if (f == null) return null;
  return (
    nome: f.name,
    bytes: await f.readAsBytes(),
    tipo: tipoDoArquivo(f.name),
  );
}
