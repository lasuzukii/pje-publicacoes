import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../data/models/perfil.dart';
import '../../features/sessao/sessao_controller.dart';
import 'estados.dart';

/// Foto do advogado monitorado (ou a balança, se ele não tem foto).
class FotoAdvogado extends StatelessWidget {
  const FotoAdvogado(this.perfil, {super.key, this.raio = 20});
  final Perfil perfil;
  final double raio;

  @override
  Widget build(BuildContext context) {
    final imagem = imagemDaFoto(perfil.foto);
    return CircleAvatar(
      radius: raio,
      foregroundImage: imagem,
      onForegroundImageError: imagem == null ? null : (_, _) {},
      child: Icon(Icons.balance, size: raio),
    );
  }
}

/// "data:image/...;base64,..." vira imagem da memória; https, da internet.
ImageProvider? imagemDaFoto(String? foto) {
  if (foto == null || foto.isEmpty) return null;
  if (foto.startsWith('data:image/')) {
    final i = foto.indexOf('base64,');
    if (i < 0) return null;
    try {
      return MemoryImage(base64Decode(foto.substring(i + 7)));
    } on FormatException {
      return null;
    }
  }
  return foto.startsWith('https://') ? NetworkImage(foto) : null;
}

/// Abre o seletor de imagem (trocado nos testes).
Future<Uint8List?> Function() escolherImagemDaFoto = () async {
  final f = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(label: 'Fotos', extensions: ['jpg', 'jpeg', 'png', 'webp']),
    ],
  );
  return f?.readAsBytes();
};

/// Reduz a foto para 256 px (o servidor aceita até ~400 KB) e devolve o
/// data: URL em PNG.
Future<String?> fotoReduzida(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 256);
    final quadro = await codec.getNextFrame();
    final png = await quadro.image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) return null;
    return 'data:image/png;base64,${base64Encode(png.buffer.asUint8List())}';
  } catch (_) {
    return null;
  }
}

/// "Enviar foto", "Usar a foto da minha conta Google" ou "Tirar a foto".
Future<void> escolherFotoDoAdvogado(BuildContext context, Perfil p) async {
  final sessao = context.read<SessaoController>();
  final google = sessao.conta?.eu.fotoUrl;
  final escolha = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Foto de ${p.nome}',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
          ),
          ListTile(
            key: const Key('foto-enviar'),
            leading: const Icon(Icons.upload_outlined),
            title: const Text('Enviar uma foto'),
            subtitle: const Text('JPG, PNG ou WEBP do seu aparelho'),
            onTap: () => Navigator.pop(ctx, 'enviar'),
          ),
          if (google != null && google.startsWith('https://'))
            ListTile(
              key: const Key('foto-google'),
              leading: CircleAvatar(
                radius: 14,
                foregroundImage: NetworkImage(google),
                onForegroundImageError: (_, _) {},
              ),
              title: const Text('Usar a foto da minha conta Google'),
              onTap: () => Navigator.pop(ctx, 'google'),
            ),
          if (p.foto != null)
            ListTile(
              key: const Key('foto-tirar'),
              leading: const Icon(Icons.hide_image_outlined),
              title: const Text('Tirar a foto'),
              onTap: () => Navigator.pop(ctx, 'tirar'),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (escolha == null || !context.mounted) return;
  String? foto;
  switch (escolha) {
    case 'enviar':
      final bytes = await escolherImagemDaFoto();
      if (bytes == null) return;
      foto = await fotoReduzida(bytes);
      if (foto == null) {
        if (context.mounted) {
          mostrarAviso(context, 'Não consegui abrir essa imagem.', erro: true);
        }
        return;
      }
    case 'google':
      foto = google;
    case 'tirar':
      foto = null;
  }
  try {
    await sessao.mudarFotoDoPerfil(p, foto);
    if (context.mounted) {
      mostrarAviso(context, foto == null ? 'Foto tirada.' : 'Foto salva.');
    }
  } on ApiException catch (e) {
    if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
  }
}
