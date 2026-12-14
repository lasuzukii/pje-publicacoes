import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/acompanhamento.dart';
import '../../data/models/filtros.dart';
import '../../shared/widgets/estados.dart';
import '../sessao/sessao_controller.dart';
import 'lista_filtrada_page.dart';

/// Começa a acompanhar o processo (vai para Salvas > Processos). Devolve o
/// processo, ou nulo se deu erro (o aviso já foi mostrado).
Future<ProcessoAcompanhado?> acompanharProcesso(
  BuildContext context,
  int perfilId,
  String numero,
) async {
  final s = context.read<SessaoController>();
  try {
    final p = await s.repo.acompanharProcesso(perfilId, numero);
    s.salvasAlteradas();
    if (context.mounted) {
      mostrarAviso(
        context,
        p.total > 0
            ? 'Acompanhando, chefe. Achei '
                  '${plural(p.total, 'publicação', 'publicações')} '
                  'desse processo; estão em Salvas > Processos.'
            : 'Acompanhando, chefe. O que sair desse processo vai para '
                  'Salvas > Processos.',
      );
    }
    return p;
  } on ApiException catch (e) {
    if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
    return null;
  }
}

Future<bool> deixarDeAcompanharProcesso(
  BuildContext context,
  int perfilId,
  String numero,
) async {
  final s = context.read<SessaoController>();
  try {
    await s.repo.deixarDeAcompanharProcesso(perfilId, numero);
    s.salvasAlteradas();
    if (context.mounted) {
      mostrarAviso(context, 'Parei de acompanhar o processo.');
    }
    return true;
  } on ApiException catch (e) {
    if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
    return false;
  }
}

/// Começa a acompanhar o cliente (vai para Salvas > Clientes).
Future<ClienteAcompanhado?> acompanharCliente(
  BuildContext context,
  int perfilId,
  String nome,
) async {
  final s = context.read<SessaoController>();
  try {
    final c = await s.repo.acompanharCliente(perfilId, nome);
    s.salvasAlteradas();
    if (context.mounted) {
      final n = c.processos.length;
      mostrarAviso(
        context,
        n > 0
            ? 'Acompanhando ${c.nome}, chefe: '
                  '${plural(n, 'processo', 'processos')} até agora. '
                  'Está em Salvas > Clientes.'
            : 'Acompanhando ${c.nome}, chefe. Está em Salvas > Clientes.',
      );
    }
    return c;
  } on ApiException catch (e) {
    if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
    return null;
  }
}

Future<bool> deixarDeAcompanharCliente(
  BuildContext context,
  int perfilId,
  ClienteAcompanhado c,
) async {
  final s = context.read<SessaoController>();
  try {
    await s.repo.deixarDeAcompanharCliente(perfilId, c.id);
    s.salvasAlteradas();
    if (context.mounted) {
      mostrarAviso(context, 'Parei de acompanhar ${c.nome}.');
    }
    return true;
  } on ApiException catch (e) {
    if (context.mounted) mostrarAviso(context, e.mensagem, erro: true);
    return false;
  }
}

/// Pede um texto (número do processo ou nome do cliente).
Future<String?> pedirTexto(
  BuildContext context, {
  required String titulo,
  required String rotulo,
  String dica = '',
  String inicial = '',
  Key? chave,
  TextInputType? teclado,
}) {
  final c = TextEditingController(text: inicial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: TextField(
        key: chave,
        controller: c,
        autofocus: true,
        keyboardType: teclado,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: rotulo,
          hintText: dica.isEmpty ? null : dica,
        ),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text.trim()),
          child: const Text('Acompanhar'),
        ),
      ],
    ),
  );
}

/// Abre todas as publicações conhecidas do processo.
void abrirProcesso(BuildContext context, int perfilId, ProcessoAcompanhado p) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ListaFiltradaPage(
          titulo: 'Processo ${p.processo}',
          filtro: FiltroPublicacoes(processo: p.numeroProcesso),
          perfilId: perfilId,
        ),
      ),
    );

/// Abre todas as publicações em que o cliente aparece.
void abrirCliente(BuildContext context, int perfilId, ClienteAcompanhado c) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ListaFiltradaPage(
          titulo: c.nome,
          filtro: FiltroPublicacoes(clienteId: c.id, clienteNome: c.nome),
          perfilId: perfilId,
        ),
      ),
    );
