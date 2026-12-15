import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../data/models/acompanhamento.dart';
import '../../data/models/filtros.dart';
import '../../data/models/perfil.dart';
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

/// Um processo (ou cliente) em Salvas, com todos os advogados mostrados que o
/// acompanham. `item` é o do advogado aberto na sessão, se ele acompanha;
/// senão, o do primeiro.
class AcompanhadoPorAdvogados<T> {
  const AcompanhadoPorAdvogados(this.item, this.porAdvogado);

  final T item;

  /// Cada advogado com o seu registro (no cliente, cada um tem o seu `id`).
  final List<(Perfil, T)> porAdvogado;

  Perfil get dono => porAdvogado.first.$1;
  List<Perfil> get donos => [for (final (p, _) in porAdvogado) p];

  /// O registro deste advogado.
  T de(Perfil p) => porAdvogado.firstWhere((x) => x.$1.id == p.id).$2;

  /// "Maria Souza" ou "Maria Souza e +2".
  String get rotuloDonos => porAdvogado.length == 1
      ? dono.nome
      : '${dono.nome} e +${porAdvogado.length - 1}';
}

List<AcompanhadoPorAdvogados<T>> _agrupar<T>(
  List<(Perfil, T)> itens,
  String Function(T) chave,
  int aberto,
) {
  final grupos = <String, List<(Perfil, T)>>{};
  for (final x in itens) {
    final g = grupos.putIfAbsent(chave(x.$2), () => []);
    if (!g.any((y) => y.$1.id == x.$1.id)) g.add(x);
  }
  final r = <AcompanhadoPorAdvogados<T>>[];
  for (final g in grupos.values) {
    final i = g.indexWhere((x) => x.$1.id == aberto);
    if (i > 0) g.insert(0, g.removeAt(i));
    r.add(AcompanhadoPorAdvogados(g.first.$2, g));
  }
  return r;
}

/// Um item por processo, mais recente primeiro (como o servidor ordena).
List<AcompanhadoPorAdvogados<ProcessoAcompanhado>> agruparProcessos(
  List<(Perfil, ProcessoAcompanhado)> itens, {
  required int aberto,
}) {
  final r = _agrupar(itens, (x) => x.numeroProcesso, aberto);
  if ({for (final (p, _) in itens) p.id}.length > 1) {
    final sem = DateTime(0);
    r.sort(
      (a, b) => (b.item.ultimaData ?? sem).compareTo(a.item.ultimaData ?? sem),
    );
  }
  return r;
}

/// Um item por cliente (mesmo nome, sem acento nem maiúsculas), em ordem
/// alfabética. O cartão junta os processos que cada advogado achou.
List<AcompanhadoPorAdvogados<ClienteAcompanhado>> agruparClientes(
  List<(Perfil, ClienteAcompanhado)> itens, {
  required int aberto,
}) {
  final r = [
    for (final g in _agrupar(
      itens,
      (x) => ClienteAcompanhado.normalizarNome(x.nome),
      aberto,
    ))
      AcompanhadoPorAdvogados(_juntarProcessos(g), g.porAdvogado),
  ];
  if ({for (final (p, _) in itens) p.id}.length > 1) {
    r.sort(
      (a, b) =>
          ClienteAcompanhado.normalizarNome(a.item.nome)
              .compareTo(ClienteAcompanhado.normalizarNome(b.item.nome)),
    );
  }
  return r;
}

ClienteAcompanhado _juntarProcessos(
  AcompanhadoPorAdvogados<ClienteAcompanhado> g,
) {
  final c = g.item;
  if (g.porAdvogado.length < 2) return c;
  final numeros = {for (final x in c.processos) x.numeroProcesso};
  final mais = [
    for (final (_, outro) in g.porAdvogado.skip(1))
      for (final x in outro.processos)
        if (numeros.add(x.numeroProcesso)) x,
  ];
  if (mais.isEmpty) return c;
  return ClienteAcompanhado(
    id: c.id,
    nome: c.nome,
    processos: [...c.processos, ...mais],
    total: [for (final (_, x) in g.porAdvogado) x.total]
        .reduce((a, b) => a > b ? a : b),
    ultimaData: c.ultimaData,
    criadoEm: c.criadoEm,
  );
}
