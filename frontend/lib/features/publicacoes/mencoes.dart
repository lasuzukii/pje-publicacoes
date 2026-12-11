import 'package:material_ui/material_ui.dart';

import '../../core/texto.dart';
import '../../data/models/conta.dart';

/// Ids dos [colegas] mencionados no [texto] como "@Nome Completo" ou só
/// "@Nome" (quando nenhum outro colega tem o mesmo primeiro nome), sem
/// diferenciar maiúsculas e acentos. Cada um recebe uma notificação.
List<String> mencoesNoTexto(String texto, List<Membro> colegas) {
  final t = normalizar(texto);
  String primeiro(Membro m) => normalizar(m.nome.trim()).split(' ').first;
  final contagem = <String, int>{};
  for (final m in colegas) {
    contagem[primeiro(m)] = (contagem[primeiro(m)] ?? 0) + 1;
  }
  bool cita(String nome) =>
      RegExp('@${RegExp.escape(nome)}(?![a-z0-9])').hasMatch(t);
  return [
    for (final m in colegas)
      if (m.nome.trim().isNotEmpty &&
          (cita(normalizar(m.nome.trim())) ||
              (contagem[primeiro(m)] == 1 && cita(primeiro(m)))))
        m.id,
  ];
}

/// O "@algo" que está sendo digitado antes do cursor (sem quebrar linha), ou
/// null. Devolve (início do @, texto depois do @).
(int, String)? mencaoEmDigitacao(TextEditingValue v) {
  final cursor = v.selection.baseOffset;
  if (cursor < 0 || cursor > v.text.length) return null;
  final antes = v.text.substring(0, cursor);
  final arroba = antes.lastIndexOf('@');
  if (arroba < 0) return null;
  if (arroba > 0 && !RegExp(r'\s').hasMatch(antes[arroba - 1])) return null;
  final consulta = antes.substring(arroba + 1);
  // espaço no fim encerra a menção (o nome já foi escolhido ou digitado)
  if (consulta.contains('\n') ||
      consulta.length > 40 ||
      RegExp(r'\s$').hasMatch(consulta)) {
    return null;
  }
  return (arroba, consulta);
}

/// Troca o "@algo" em digitação por "@Nome " do colega escolhido.
TextEditingValue inserirMencao(TextEditingValue v, Membro m) {
  final atual = mencaoEmDigitacao(v);
  final cursor = v.selection.baseOffset < 0
      ? v.text.length
      : v.selection.baseOffset;
  final inicio = atual?.$1 ?? cursor;
  final trecho = '@${m.nome.trim()} ';
  final texto = v.text.replaceRange(inicio, cursor, trecho);
  return TextEditingValue(
    text: texto,
    selection: TextSelection.collapsed(offset: inicio + trecho.length),
  );
}

/// Abaixo do campo da anotação: ao digitar "@", mostra os colegas do
/// escritório para mencionar; o botão "@ Mencionar" começa uma menção.
class SugestoesMencao extends StatelessWidget {
  const SugestoesMencao({
    super.key,
    required this.controle,
    required this.colegas,
    this.habilitado = true,
  });

  final TextEditingController controle;
  final List<Membro> colegas;
  final bool habilitado;

  void _comecar() {
    final v = controle.value;
    final cursor = v.selection.baseOffset < 0
        ? v.text.length
        : v.selection.baseOffset;
    final antes = v.text.substring(0, cursor);
    final espaco = antes.isEmpty || RegExp(r'\s$').hasMatch(antes) ? '' : ' ';
    controle.value = TextEditingValue(
      text: v.text.replaceRange(cursor, cursor, '$espaco@'),
      selection: TextSelection.collapsed(offset: cursor + espaco.length + 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (colegas.isEmpty) return const SizedBox.shrink();
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controle,
      builder: (context, v, _) {
        final atual = habilitado ? mencaoEmDigitacao(v) : null;
        final consulta = normalizar(atual?.$2 ?? '');
        final opcoes = atual == null
            ? const <Membro>[]
            : [
                for (final m in colegas)
                  if (consulta.isEmpty ||
                      normalizar(m.nome)
                          .split(RegExp(r'\s+'))
                          .any((p) => p.startsWith(consulta)) ||
                      normalizar(m.nome).startsWith(consulta))
                    m,
              ];
        return Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (atual == null)
              ActionChip(
                key: const Key('mencionar'),
                avatar: const Icon(Icons.alternate_email, size: 18),
                label: const Text('Mencionar colega'),
                onPressed: habilitado ? _comecar : null,
              )
            else if (opcoes.isEmpty)
              Text(
                'Nenhum colega com esse nome.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              for (final m in opcoes)
                ActionChip(
                  key: ValueKey('mencao-${m.id}'),
                  avatar: const Icon(Icons.person_outline, size: 18),
                  label: Text(m.nome),
                  onPressed: () =>
                      controle.value = inserirMencao(controle.value, m),
                ),
          ],
        );
      },
    );
  }
}

/// Texto da anotação com as menções "@Nome" em destaque.
TextSpan textoComMencoes(
  String texto,
  List<Membro> pessoas,
  TextStyle? estilo,
  TextStyle destaque,
) {
  final nomes = [
    for (final m in pessoas)
      if (m.nome.trim().isNotEmpty) m.nome.trim(),
  ]..sort((a, b) => b.length.compareTo(a.length));
  if (nomes.isEmpty || !texto.contains('@')) {
    return TextSpan(text: texto, style: estilo);
  }
  final padrao = RegExp(
    '@(${nomes.map(RegExp.escape).join('|')})',
    caseSensitive: false,
  );
  final partes = <TextSpan>[];
  var i = 0;
  for (final m in padrao.allMatches(texto)) {
    if (m.start > i) partes.add(TextSpan(text: texto.substring(i, m.start)));
    partes.add(TextSpan(text: m.group(0), style: destaque));
    i = m.end;
  }
  if (i < texto.length) partes.add(TextSpan(text: texto.substring(i)));
  return TextSpan(style: estilo, children: partes);
}
