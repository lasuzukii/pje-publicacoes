import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constantes.dart';
import '../../data/models/publicacao.dart';
import '../../shared/widgets/estados.dart';

/// O que vai quando a pessoa compartilha o link: só o título, o processo e
/// o link (sem o corpo do texto).
String textoDoLink(Publicacao p) => [
  p.titulo.isEmpty ? 'Publicação' : p.titulo,
  [p.tribunal, p.processo].where((s) => s.isNotEmpty).join(' · '),
  if (p.link.isNotEmpty) p.link,
].where((s) => s.isNotEmpty).join('\n');

/// Botão de carta: escolha entre compartilhar o PDF (com anotação e anexos)
/// ou o link (título e link).
Future<void> abrirCompartilhar(
  BuildContext context,
  Publicacao p, {
  required Future<void> Function() gerarPdf,
}) async {
  final escolha = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const Key('compartilhar-pdf'),
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Compartilhar PDF'),
            subtitle: const Text(
              'Publicação completa, com sua anotação e os anexos',
            ),
            onTap: () => Navigator.pop(ctx, 'pdf'),
          ),
          ListTile(
            key: const Key('compartilhar-link'),
            leading: const Icon(Icons.link),
            title: const Text('Compartilhar link'),
            subtitle: Text(
              p.link.isEmpty
                  ? 'Título e processo (esta publicação não tem link)'
                  : 'Só o título e o link',
            ),
            onTap: () => Navigator.pop(ctx, 'link'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (escolha == null || !context.mounted) return;
  if (escolha == 'pdf') {
    await gerarPdf();
    return;
  }
  await compartilharTexto(
    context,
    textoDoLink(p),
    assunto: p.titulo.isEmpty ? Constantes.nomeApp : p.titulo,
  );
}

/// Abre o compartilhar do sistema com [texto]. Sem esse menu (alguns
/// computadores), copia para a área de transferência e avisa.
Future<void> compartilharTexto(
  BuildContext context,
  String texto, {
  required String assunto,
  String avisoCopia = 'Copiei o título e o link, chefe.',
}) async {
  try {
    final r = await SharePlus.instance.share(
      ShareParams(text: texto, subject: assunto),
    );
    if (r.status != ShareResultStatus.unavailable) return;
  } catch (_) {}
  await Clipboard.setData(ClipboardData(text: texto));
  if (context.mounted) mostrarAviso(context, avisoCopia);
}
