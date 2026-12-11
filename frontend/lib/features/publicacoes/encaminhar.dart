import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constantes.dart';
import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../core/texto.dart';
import '../../data/models/publicacao.dart';
import '../../shared/widgets/estados.dart';
import '../sessao/sessao_controller.dart';

/// Texto curto para mandar a alguém (WhatsApp, e-mail do próprio usuário).
/// [limite] corta o texto da publicação (links muito longos não abrem).
String textoParaEncaminhar(Publicacao p, {int limite = 1200}) {
  final partes = [
    for (final d in p.destinatarios) nomeProprio(d.nome),
  ].join(', ');
  final prazo = prazoDe(p);
  var corpo = p.texto.trim();
  if (corpo.length > limite) corpo = '${corpo.substring(0, limite).trimRight()}...';
  return [
    p.titulo.isEmpty ? 'Publicação' : p.titulo,
    if (partes.isNotEmpty) partes,
    [p.tribunal, p.processo].where((s) => s.isNotEmpty).join(' · '),
    'Disponibilizada em ${dataCurta(p.dataDisponibilizacao)}',
    if (prazo != null)
      '${prazo.rotulo}${prazo.estimada ? ' (vence por volta de ${dataCurta(prazo.data)})' : ''} · confira no texto',
    '',
    corpo,
    if (p.link.isNotEmpty) ...['', 'Ver no site: ${p.link}'],
    '',
    'Enviado pelo ${Constantes.nomeApp}',
  ].join('\n');
}

/// Folha "Encaminhar": e-mail pelo app, e-mail do aparelho, WhatsApp e outros.
Future<void> abrirEncaminhar(BuildContext context, Publicacao p,
    {required bool temPerfil}) async {
  final escolha = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('Para onde mando, chefe?'),
        ),
        if (temPerfil)
          ListTile(
            key: const Key('encaminhar-email-app'),
            leading: const Icon(Icons.forward_to_inbox_outlined),
            title: const Text('Por e-mail, pelo estagiário'),
            subtitle: const Text('Vai com o texto completo, a anotação e os anexos'),
            onTap: () => Navigator.pop(ctx, 'app'),
          ),
        ListTile(
          key: const Key('encaminhar-email-meu'),
          leading: const Icon(Icons.mail_outline),
          title: const Text('Pelo meu app de e-mail'),
          onTap: () => Navigator.pop(ctx, 'mailto'),
        ),
        ListTile(
          key: const Key('encaminhar-whatsapp'),
          leading: const Icon(Icons.chat_outlined),
          title: const Text('WhatsApp'),
          onTap: () => Navigator.pop(ctx, 'whatsapp'),
        ),
        ListTile(
          key: const Key('encaminhar-outros'),
          leading: const Icon(Icons.share_outlined),
          title: const Text('Outros apps'),
          onTap: () => Navigator.pop(ctx, 'outros'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (escolha == null || !context.mounted) return;
  switch (escolha) {
    case 'app':
      await _enviarPeloApp(context, p);
    case 'mailto':
      final assunto = Uri.encodeComponent(
          'Publicação ${p.processo.isEmpty ? '' : '· ${p.processo}'}'.trim());
      final corpo = Uri.encodeComponent(textoParaEncaminhar(p, limite: 1500));
      await _abrir(context, Uri.parse('mailto:?subject=$assunto&body=$corpo'),
          'Não achei um app de e-mail neste aparelho, chefe.');
    case 'whatsapp':
      final texto = Uri.encodeComponent(textoParaEncaminhar(p));
      await _abrir(context, Uri.parse('https://wa.me/?text=$texto'),
          'Não consegui abrir o WhatsApp, chefe.');
    case 'outros':
      await SharePlus.instance.share(ShareParams(
          text: textoParaEncaminhar(p, limite: 4000),
          subject: p.titulo.isEmpty ? 'Publicação' : p.titulo));
  }
}

Future<void> _abrir(BuildContext context, Uri uri, String erro) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) mostrarAviso(context, erro, erro: true);
}

Future<void> _enviarPeloApp(BuildContext context, Publicacao p) async {
  final sessao = context.read<SessaoController>();
  final para = TextEditingController();
  final mensagem = TextEditingController();
  var anexos = p.anexos.isNotEmpty;
  String? erro;
  var enviando = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Encaminhar por e-mail'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              key: const Key('encaminhar-para'),
              controller: para,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: 'Para (e-mail)', errorText: erro),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('encaminhar-mensagem'),
              controller: mensagem,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                  labelText: 'Recado (opcional)',
                  hintText: 'Ex.: Dá uma olhada no prazo, por favor.'),
            ),
            if (p.anexos.isNotEmpty)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: anexos,
                onChanged: (v) => setState(() => anexos = v ?? false),
                title: Text('Mandar os anexos (${p.anexos.length})'),
              ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: enviando ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          FilledButton(
            key: const Key('encaminhar-enviar'),
            onPressed: enviando
                ? null
                : () async {
                    final email = para.text.trim();
                    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                      setState(() => erro = 'Confira o e-mail, chefe.');
                      return;
                    }
                    setState(() {
                      enviando = true;
                      erro = null;
                    });
                    try {
                      await sessao.repo.encaminharPorEmail(sessao.perfil.id, p.id,
                          para: email,
                          mensagem: mensagem.text.trim(),
                          incluirAnexos: anexos);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (context.mounted) {
                        mostrarAviso(context, 'Encaminhei para $email, chefe.');
                      }
                    } on ApiException catch (e) {
                      setState(() {
                        enviando = false;
                        erro = e.mensagem;
                      });
                    }
                  },
            child: Text(enviando ? 'Enviando...' : 'Enviar'),
          ),
        ],
      ),
    ),
  );
}
