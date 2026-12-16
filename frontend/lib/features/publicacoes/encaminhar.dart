import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constantes.dart';
import '../../data/models/publicacao.dart';
import '../../shared/widgets/estados.dart';
import '../../core/raios.dart';

/// O que vai quando a pessoa compartilha o link: só o título, o processo e
/// o link (sem o corpo do texto).
String textoDoLink(Publicacao p) => [
  p.titulo.isEmpty ? 'Publicação' : p.titulo,
  [p.tribunal, p.processo].where((s) => s.isNotEmpty).join(' · '),
  if (p.link.isNotEmpty) p.link,
].where((s) => s.isNotEmpty).join('\n');

/// Botão "Exportar": compartilhar o PDF (com anotação e anexos), baixar o
/// PDF no aparelho, baixar o documento original (PDF oficial, quando há
/// [baixarOriginal]) ou compartilhar o link (título e link).
/// [gerarPdf] recebe `baixar: true` para guardar em vez de compartilhar.
/// Sem [podeCompartilharPdf] (computador, navegador) só aparece Baixar.
Future<void> abrirExportar(
  BuildContext context,
  Publicacao p, {
  required Future<void> Function({bool baixar}) gerarPdf,
  bool podeCompartilharPdf = true,
  Future<void> Function()? baixarOriginal,
  Future<void> Function()? imprimir,
}) async {
  final escolha = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Exportar',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
            ),
            if (podeCompartilharPdf)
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
              key: const Key('exportar-baixar-pdf'),
              leading: const Icon(Icons.download_outlined),
              title: const Text('Baixar PDF'),
              subtitle: const Text('Guarda o PDF completo neste aparelho'),
              onTap: () => Navigator.pop(ctx, 'baixar'),
            ),
            if (imprimir != null)
              ListTile(
                key: const Key('exportar-imprimir'),
                leading: const Icon(Icons.print_outlined),
                title: const Text('Imprimir'),
                subtitle: const Text('Abre a impressão com a publicação'),
                onTap: () => Navigator.pop(ctx, 'imprimir'),
              ),
            if (baixarOriginal != null)
              ListTile(
                key: const Key('exportar-original'),
                leading: const Icon(Icons.verified_outlined),
                title: const Text('Baixar documento original'),
                subtitle: const Text(
                  'PDF oficial da comunicação, como saiu no Diário',
                ),
                onTap: () => Navigator.pop(ctx, 'original'),
              ),
            ListTile(
              key: const Key('compartilhar-link'),
              leading: const Icon(Icons.link),
              title: const Text('Compartilhar link'),
              subtitle: Text(
                p.link.isEmpty
                    ? 'WhatsApp, e-mail ou copiar (sem link)'
                    : 'WhatsApp, e-mail ou copiar',
              ),
              onTap: () => Navigator.pop(ctx, 'link'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (escolha == null || !context.mounted) return;
  if (escolha == 'imprimir') {
    await imprimir?.call();
    return;
  }
  if (escolha == 'original') {
    await baixarOriginal?.call();
    return;
  }
  if (escolha == 'pdf' || escolha == 'baixar') {
    await gerarPdf(baixar: escolha == 'baixar');
    return;
  }
  await compartilharTexto(
    context,
    textoDoLink(p),
    assunto: p.titulo.isEmpty ? Constantes.nomeApp : p.titulo,
  );
}

/// Endereço que abre o WhatsApp (app ou site) com [texto] pronto para
/// enviar. Funciona sem o app instalado: abre o WhatsApp Web.
Uri linkWhatsApp(String texto) =>
    Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}');

/// Endereço `mailto:` com assunto e corpo (espaço vira %20, não "+").
Uri linkEmail(String texto, {required String assunto}) => Uri.parse(
  'mailto:?subject=${Uri.encodeComponent(assunto)}'
  '&body=${Uri.encodeComponent(texto)}',
);

/// "Compartilhar link": WhatsApp, e-mail ou copiar o texto com um toque,
/// sem a aba de compartilhar do sistema (que exige o app instalado).
Future<void> compartilharTexto(
  BuildContext context,
  String texto, {
  required String assunto,
  String avisoCopia = 'Copiei o título e o link, chefe.',
  String titulo = 'Compartilhar link',
}) async {
  final escolha = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(titulo, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            Container(
              key: const Key('compartilhar-previa'),
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.all(12),
              constraints: const BoxConstraints(maxHeight: 140),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                borderRadius: Raios.bMedio,
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  texto,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ),
            ),
            ListTile(
              key: const Key('compartilhar-copiar'),
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Copiar texto'),
              subtitle: const Text('Para colar onde quiser'),
              onTap: () => Navigator.pop(ctx, 'copiar'),
            ),
            ListTile(
              key: const Key('compartilhar-whatsapp'),
              leading: const Icon(Icons.chat_outlined),
              title: const Text('WhatsApp'),
              subtitle: const Text(
                'Abre o WhatsApp ou o WhatsApp Web com o texto pronto',
              ),
              onTap: () => Navigator.pop(ctx, 'whatsapp'),
            ),
            ListTile(
              key: const Key('compartilhar-email'),
              leading: const Icon(Icons.mail_outline),
              title: const Text('E-mail'),
              subtitle: const Text('Abre um e-mail novo com o texto'),
              onTap: () => Navigator.pop(ctx, 'email'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (escolha == null || !context.mounted) return;
  if (escolha == 'copiar') {
    await copiarTexto(context, texto, aviso: avisoCopia);
    return;
  }
  final uri = escolha == 'whatsapp'
      ? linkWhatsApp(texto)
      : linkEmail(texto, assunto: assunto);
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) {
    await copiarTexto(
      context,
      texto,
      aviso: escolha == 'whatsapp'
          ? 'Não consegui abrir o WhatsApp. Copiei o texto, chefe.'
          : 'Não achei um app de e-mail. Copiei o texto, chefe.',
    );
  }
}

/// Copia [texto]; sem permissão (alguns navegadores), mostra para copiar à
/// mão.
Future<void> copiarTexto(
  BuildContext context,
  String texto, {
  String aviso = 'Copiado, chefe.',
}) async {
  try {
    await Clipboard.setData(ClipboardData(text: texto));
    if (context.mounted) mostrarAviso(context, aviso);
  } catch (_) {
    if (context.mounted) await mostrarTextoParaCopiar(context, texto);
  }
}

/// Caixa com o texto selecionável, para quando a cópia automática falha.
Future<void> mostrarTextoParaCopiar(BuildContext context, String texto) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('copiar-manual'),
        title: const Text('Copie o texto'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: SelectableText(texto, key: const Key('copiar-manual-texto')),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
