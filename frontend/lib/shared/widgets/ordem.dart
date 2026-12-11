import 'package:material_ui/material_ui.dart';

import '../../data/models/filtros.dart';

/// Chip "Ordenar": mais recentes, mais antigas ou prazo mais próximo.
class BotaoOrdem extends StatelessWidget {
  const BotaoOrdem({super.key, required this.ordem, required this.aoMudar});
  final OrdemPublicacoes ordem;
  final ValueChanged<OrdemPublicacoes> aoMudar;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<OrdemPublicacoes>(
      key: const Key('ordem'),
      tooltip: 'Ordenar',
      initialValue: ordem,
      onSelected: aoMudar,
      itemBuilder: (_) => [
        for (final o in OrdemPublicacoes.values)
          CheckedPopupMenuItem(
            key: Key('ordem-${o.api}'),
            value: o,
            checked: o == ordem,
            child: Text(o.rotulo),
          ),
      ],
      child: IgnorePointer(
        child: InputChip(
          avatar: const Icon(Icons.sort, size: 18),
          label: Text(ordem.rotulo),
          selected: ordem != OrdemPublicacoes.dataDesc,
          onPressed: () {},
        ),
      ),
    );
  }
}

/// Explica a ordem por prazo (aparece acima da lista).
const textoOrdemPrazo =
    'Só as que têm prazo ou audiência ainda por vir, da mais próxima para a '
    'mais distante. Prazo em dias é aproximado (sem feriados): confira no texto.';
